#!/usr/bin/env bash
# worktree.sh — git worktrees isoladas para trabalho paralelo (humano ou agente).
#
# Uso:
#   worktree.sh status                         mostra se o diretório atual já é uma worktree isolada
#   worktree.sh create <nome> [opções]         cria a worktree e imprime o caminho absoluto (stdout)
#       --branch <branch>   nome da branch (padrão: <nome> se tiver "/", senão feat/<nome>)
#       --base <ref>        ponto de partida (padrão: origin/HEAD, origin/main, origin/master, HEAD)
#       --dir <dir>         diretório pai relativo à raiz (padrão: $WORKTREE_DIR, .worktrees ou worktrees)
#       --fetch             roda "git fetch origin" antes de resolver a base
#   worktree.sh list                           lista worktrees com estado (limpa/suja, commits sem push)
#   worktree.sh remove <nome|caminho> [--force] [--delete-branch]
#   worktree.sh prune                          remove registros de worktrees apagadas à mão
#   worktree.sh hook-create                    hook WorktreeCreate do Claude Code (JSON no stdin)
#   worktree.sh hook-remove                    hook WorktreeRemove do Claude Code (JSON no stdin)
#
# Mensagens vão para stderr; stdout só recebe o caminho da worktree (create/hook-create).
# Arquivos listados em .worktreeinclude (sintaxe .gitignore) e não rastreados são copiados
# da checkout principal para a worktree nova (.env, configs locais).

set -euo pipefail

say() { printf '%s\n' "$*" >&2; }
die() { say "erro: $*"; exit "${2:-1}"; }

git rev-parse --git-dir >/dev/null 2>&1 || die "não é um repositório git: $PWD"

# Raiz da checkout principal (não da worktree atual)
main_root() {
    local common
    common=$(cd "$(git rev-parse --git-common-dir)" && pwd -P)
    if [[ "$(git -C "$common" rev-parse --is-bare-repository 2>/dev/null)" == true ]]; then
        printf '%s\n' "$common"
    else
        dirname "$common"
    fi
}

json_field() { # json_field <campo>  (lê JSON do stdin)
    if command -v jq >/dev/null 2>&1; then
        jq -r --arg k "$1" '.[$k] // empty'
    else
        python3 -I -c 'import json,sys; v=json.load(sys.stdin).get(sys.argv[1]); print("" if v is None else v)' "$1"
    fi
}

default_base() {
    local ref c
    if ref=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) && [[ -n $ref ]]; then
        printf '%s\n' "$ref"; return
    fi
    for c in main master; do
        git show-ref --verify --quiet "refs/remotes/origin/$c" && { printf 'origin/%s\n' "$c"; return; }
    done
    printf 'HEAD\n'
}

# Garante que o diretório de worktrees não apareça como não rastreado.
# Usa .git/info/exclude (local, sem commit) quando o .gitignore não cobre.
ensure_ignored() {
    local root="$1" rel="$2" exclude
    git -C "$root" check-ignore -q "$rel/probe" 2>/dev/null && return 0
    exclude=$(cd "$root" && cd "$(git rev-parse --git-common-dir)" && pwd -P)/info/exclude
    mkdir -p "$(dirname "$exclude")"
    printf '/%s/\n' "$rel" >>"$exclude"
    say "adicionado /$rel/ a $exclude (ignore local, sem commit)"
}

copy_includes() {
    local root="$1" dest="$2" skip="$3" list n
    [[ -f "$root/.worktreeinclude" ]] || { say "sem .worktreeinclude: nada copiado"; return 0; }
    list=$(git -C "$root" ls-files --others --ignored --exclude-from="$root/.worktreeinclude" |
        grep -v -e "^$skip/" -e '^\.claude/worktrees/' || true)
    [[ -n $list ]] || { say ".worktreeinclude não casou nenhum arquivo"; return 0; }
    n=$(printf '%s\n' "$list" | wc -l | tr -d ' ')
    git -C "$root" ls-files -z --others --ignored --exclude-from="$root/.worktreeinclude" |
        grep -zv -e "^$skip/" -e '^\.claude/worktrees/' |
        tar -C "$root" --null -T - -cf - | tar -C "$dest" -xf -
    say "copiados $n arquivo(s) de .worktreeinclude"
}

# create_worktree <raiz> <dir pai relativo> <nome> <branch> <base>
create_worktree() {
    local root="$1" rel="$2" name="$3" branch="$4" base="$5" path
    git check-ref-format --branch "$branch" >/dev/null 2>&1 || die "nome de branch inválido: $branch"
    path="$root/$rel/${name//\//-}"
    [[ -e $path ]] && die "já existe: $path (use outro nome ou remova a worktree antiga)"
    ensure_ignored "$root" "$rel"
    mkdir -p "$root/$rel"
    if git -C "$root" show-ref --verify --quiet "refs/heads/$branch"; then
        say "usando branch existente $branch"
        git -C "$root" worktree add "$path" "$branch" >&2
    else
        say "criando branch $branch a partir de $base"
        git -C "$root" worktree add -b "$branch" "$path" "$base" >&2
    fi
    copy_includes "$root" "$path" "$rel"
    (cd "$path" && pwd -P)
}

pick_dir() {
    local root="$1"
    if [[ -n ${WORKTREE_DIR:-} ]]; then printf '%s\n' "${WORKTREE_DIR%/}"
    elif [[ -d $root/.worktrees ]]; then printf '.worktrees\n'
    elif [[ -d $root/worktrees ]]; then printf 'worktrees\n'
    else printf '.worktrees\n'; fi
}

cmd_status() {
    local gd gc super
    gd=$(cd "$(git rev-parse --git-dir)" && pwd -P)
    gc=$(cd "$(git rev-parse --git-common-dir)" && pwd -P)
    super=$(git rev-parse --show-superproject-working-tree 2>/dev/null || true)
    printf 'path=%s\nbranch=%s\n' "$(git rev-parse --show-toplevel)" "$(git branch --show-current)"
    if [[ -n $super ]]; then printf 'mode=submodule\n'
    elif [[ $gd != "$gc" ]]; then printf 'mode=linked-worktree\n'
    else printf 'mode=main-checkout\n'; fi
}

cmd_create() {
    local name="" branch="" base="" rel="" fetch=0 root
    while (($#)); do
        case $1 in
            --branch) branch=${2:?--branch exige valor}; shift 2 ;;
            --base) base=${2:?--base exige valor}; shift 2 ;;
            --dir) rel=${2:?--dir exige valor}; shift 2 ;;
            --fetch) fetch=1; shift ;;
            -*) die "opção desconhecida: $1" ;;
            *) [[ -z $name ]] || die "nome duplicado: $1"; name=$1; shift ;;
        esac
    done
    [[ -n $name ]] || die "uso: worktree.sh create <nome> [--branch b] [--base ref] [--dir d] [--fetch]"
    root=$(main_root)
    [[ -n $rel ]] || rel=$(pick_dir "$root")
    rel=${rel#./}; rel=${rel%/}
    [[ $rel != /* && $rel != *..* ]] || die "--dir deve ser relativo à raiz e sem '..': $rel"
    [[ -n $branch ]] || { [[ $name == */* ]] && branch=$name || branch="feat/$name"; }
    ((fetch)) && { git -C "$root" fetch --quiet origin >&2 || say "aviso: fetch falhou, usando refs locais"; }
    [[ -n $base ]] || base=$(cd "$root" && default_base)
    create_worktree "$root" "$rel" "$name" "$branch" "$base"
}

cmd_list() {
    local path="" branch="" line dirty ahead
    while IFS= read -r line; do
        case $line in
            "worktree "*) path=${line#worktree } ;;
            "branch "*) branch=${line#branch refs/heads/} ;;
            detached) branch="(detached)" ;;
            "")
                [[ -n $path ]] || continue
                if [[ -d $path ]]; then
                    dirty=$(git -C "$path" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
                    ahead=0
                    [[ $branch == "(detached)" ]] || ahead=$(git -C "$path" rev-list --count HEAD --not --remotes 2>/dev/null || echo '?')
                    printf '%s\t%s\tsujos=%s\tsem-push=%s\n' "$path" "${branch:-?}" "$dirty" "$ahead"
                else
                    printf '%s\t%s\tAUSENTE (rode: worktree.sh prune)\n' "$path" "${branch:-?}"
                fi
                path="" branch="" ;;
        esac
    done < <(git worktree list --porcelain; echo)
}

resolve_worktree() { # nome ou caminho -> caminho registrado
    local arg="$1" p
    if [[ -d $arg ]]; then (cd "$arg" && git rev-parse --show-toplevel); return; fi
    while IFS= read -r p; do
        p=${p#worktree }
        [[ $(basename "$p") == "${arg//\//-}" ]] && { printf '%s\n' "$p"; return; }
    done < <(git worktree list --porcelain | grep '^worktree ')
    die "worktree não encontrada: $arg"
}

# remove_worktree <caminho> <force 0|1> <delete-branch 0|1>
remove_worktree() {
    local wt="$1" force="$2" delbranch="$3" root branch dirty ahead ignored
    root=$(main_root)
    [[ $(cd "$wt" && pwd -P) != "$root" ]] || die "recusado: $wt é a checkout principal"
    branch=$(git -C "$wt" branch --show-current)
    dirty=$(git -C "$wt" status --porcelain | wc -l | tr -d ' ')
    ahead=0
    [[ -z $branch ]] || ahead=$(git -C "$wt" rev-list --count HEAD --not --remotes 2>/dev/null || echo 0)
    ignored=$(git -C "$wt" ls-files --others --ignored --exclude-standard | wc -l | tr -d ' ')
    if ((!force)) && { ((dirty > 0)) || [[ $ahead != 0 && $delbranch == 1 ]]; }; then
        say "recusado: $wt tem $dirty arquivo(s) alterado(s)/não rastreado(s) e $ahead commit(s) sem push."
        say "commit/push primeiro, ou repita com --force para descartar."
        exit 3
    fi
    ((ignored == 0)) || say "aviso: $ignored arquivo(s) ignorado(s) (.env, builds) serão apagados com a worktree"
    if ((force)); then git -C "$root" worktree remove --force "$wt" >&2
    else git -C "$root" worktree remove "$wt" >&2; fi
    say "removida: $wt"
    if ((delbranch)) && [[ -n $branch ]]; then
        if ((force)); then git -C "$root" branch -D "$branch" >&2
        else git -C "$root" branch -d "$branch" >&2 || say "branch $branch mantida (não mesclada)"; fi
    fi
}

cmd_remove() {
    local target="" force=0 delbranch=0
    while (($#)); do
        case $1 in
            --force) force=1; shift ;;
            --delete-branch) delbranch=1; shift ;;
            -*) die "opção desconhecida: $1" ;;
            *) target=$1; shift ;;
        esac
    done
    [[ -n $target ]] || die "uso: worktree.sh remove <nome|caminho> [--force] [--delete-branch]"
    remove_worktree "$(resolve_worktree "$target")" "$force" "$delbranch"
}

# Hooks do Claude Code: WorktreeCreate recebe {"name","cwd",...} e deve imprimir o caminho.
# Substitui a criação nativa: branch feat/<nome>, base origin/HEAD, cópia de .worktreeinclude.
cmd_hook_create() {
    local input name cwd root
    input=$(cat)
    name=$(printf '%s' "$input" | json_field name)
    cwd=$(printf '%s' "$input" | json_field cwd)
    [[ -n $name ]] || die "hook-create: JSON sem campo name"
    [[ -z $cwd ]] || cd "$cwd"
    root=$(main_root)
    cd "$root"
    create_worktree "$root" "${WORKTREE_DIR:-.claude/worktrees}" "$name" "${WORKTREE_BRANCH_PREFIX:-feat/}$name" "$(default_base)"
}

# WorktreeRemove recebe {"worktree_path",...}. Nunca descarta trabalho: worktree suja fica.
cmd_hook_remove() {
    local wt
    wt=$(json_field worktree_path)
    [[ -n $wt && -d $wt ]] || exit 0
    if [[ -n $(git -C "$wt" status --porcelain 2>/dev/null) ]]; then
        say "worktree mantida em $wt: há alterações não commitadas"
        exit 0
    fi
    git -C "$(cd "$wt" && main_root)" worktree remove "$wt" >&2 && say "removida: $wt"
}

case ${1:-} in
    status) shift; cmd_status "$@" ;;
    create) shift; cmd_create "$@" ;;
    list) shift; cmd_list "$@" ;;
    remove) shift; cmd_remove "$@" ;;
    prune) git worktree prune -v ;;
    hook-create) cmd_hook_create ;;
    hook-remove) cmd_hook_remove ;;
    *) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64 ;;
esac
