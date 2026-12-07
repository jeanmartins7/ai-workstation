#!/usr/bin/env bash
# ==============================================================================
# Frontend/design skills → Claude Code, Codex, OpenCode e Antigravity
#
# Camada 1 ("frontend e interface") da lista de skills de design públicas.
# Cada skill vem de um repositório diferente; este instalador faz um clone raso
# de cada repositório em ~/.cache/aiws/src/frontend-skills/<owner>__<repo> e
# copia o diretório da skill (SKILL.md + arquivos de apoio) para o diretório de
# skills de cada agente encontrado:
#
#   claude       ~/.claude/skills/<skill>
#   codex        ~/.codex/skills/<skill>
#   opencode     ~/.config/opencode/skills/<skill>
#   antigravity  ~/.gemini/config/skills/<skill>
#
# Um agente só recebe as skills se o diretório de configuração dele existir
# (~/.claude, ~/.codex, ~/.config/opencode, ~/.gemini). Variáveis opcionais:
#   AIWS_FRONTEND_SKILLS="frontend-design impeccable color-expert"  subconjunto
#   AIWS_FRONTEND_SKILLS_AGENTS="claude codex"                         agentes
#
# Manifesto (~/.local/state/aiws/frontend-skills.manifest):
#   1ª linha = versão (hash dos commits de origem); demais = "<agente> <skill>".
#
# Ações: installed | available | install | update
# ==============================================================================

set -uo pipefail

AIWS_ROOT="${AIWS_ROOT:-$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)}"
# shellcheck source=../../lib/common.sh
source "$AIWS_ROOT/lib/common.sh"
# shellcheck source=../../lib/downloads.sh
source "$AIWS_ROOT/lib/downloads.sh"
# shellcheck source=../../lib/skillscan.sh
source "$AIWS_ROOT/lib/skillscan.sh"

HOME_DIR="$(aiws_real_home)"
SRC_ROOT="$(aiws_cache_dir)/src/frontend-skills"
MANIFEST="$(aiws_state_dir)/frontend-skills.manifest"

# <skill>|<owner/repo>|<caminho no repo>[|<agentes>]   ("." = raiz do repositório)
# Um caminho com {agent} usa a variante que o upstream publica por agente.
# <agentes> limita a skill a esses agentes. frontend-design vai só para Codex e
# OpenCode: no Claude Code e no Antigravity ela chega como plugin
# (frontend-design-claude, frontend-design-agy), e a cópia duplicaria a skill.
SKILLS=(
    "frontend-design|anthropics/skills|skills/frontend-design|codex opencode"
    "impeccable|pbakaus/impeccable|{agent}/skills/impeccable"
    "taste-skill|Leonxlnx/taste-skill|skills/taste-skill"
    "make-interfaces-feel-better|jakubkrehel/make-interfaces-feel-better|skills/make-interfaces-feel-better"
    "color-expert|meodai/skill.color-expert|."
    "design-tokens-skill|ilikescience/design-tokens-skill|."
    "design-system-governance|Owl-Listener/designer-skills|design-systems/skills/design-system-governance"
    "format-storybook|mikemai2awesome/agent-skills|skills/format-storybook"
    "mobile-app-design|awesome-skills/mobile-app-design|."
)

ALL_AGENTS=(claude codex opencode antigravity)

agent_home() {
    case "$1" in
        claude)      printf '%s' "$HOME_DIR/.claude" ;;
        codex)       printf '%s' "$HOME_DIR/.codex" ;;
        opencode)    printf '%s' "$HOME_DIR/.config/opencode" ;;
        antigravity) printf '%s' "$HOME_DIR/.gemini" ;;
    esac
}

agent_skills_dir() {
    case "$1" in
        claude)      printf '%s' "$HOME_DIR/.claude/skills" ;;
        codex)       printf '%s' "$HOME_DIR/.codex/skills" ;;
        opencode)    printf '%s' "$HOME_DIR/.config/opencode/skills" ;;
        antigravity) printf '%s' "$HOME_DIR/.gemini/config/skills" ;;
    esac
}

# Pasta que o impeccable publica para cada agente
agent_variant() {
    case "$1" in
        claude)      printf '.claude' ;;
        codex)       printf '.agents' ;;
        opencode)    printf '.opencode' ;;
        antigravity) printf '.agent' ;;
    esac
}

selected_agents() {
    local a
    for a in ${AIWS_FRONTEND_SKILLS_AGENTS:-${ALL_AGENTS[*]}}; do
        [[ -n "$(agent_skills_dir "$a")" ]] || { log_warn "Agente desconhecido: $a"; continue; }
        [[ -d "$(agent_home "$a")" ]] && printf '%s\n' "$a"
    done
}

selected_skills() {
    local entry name want
    for entry in "${SKILLS[@]}"; do
        name=${entry%%|*}
        if [[ -n "${AIWS_FRONTEND_SKILLS:-}" ]]; then
            for want in $AIWS_FRONTEND_SKILLS; do
                [[ "$want" == "$name" ]] && { printf '%s\n' "$entry"; break; }
            done
        else
            printf '%s\n' "$entry"
        fi
    done
}

selected_repos() { selected_skills | cut -d'|' -f2 | sort -u; }

repo_dir() { printf '%s/%s' "$SRC_ROOT" "${1//\//__}"; }

# Versão = 7 primeiros caracteres do sha1 das linhas "<repo> <commit>" ordenadas
version_from() { sort | sha1sum | cut -c1-7; }

installed() {
    [[ -s "$MANIFEST" ]] || return 1
    local agent name
    while read -r agent name; do
        [[ -f "$(agent_skills_dir "$agent")/$name/SKILL.md" ]] || return 1
    done < <(tail -n +2 "$MANIFEST")
    head -n1 "$MANIFEST"
}

available() {
    aiws_has git || return 1
    local repo sha
    while IFS= read -r repo; do
        sha=$(git ls-remote "https://github.com/$repo.git" HEAD 2>/dev/null | cut -f1)
        [[ -n "$sha" ]] || return 1
        printf '%s %s\n' "$repo" "$sha"
    done < <(selected_repos) | version_from
}

fetch_repo() {
    local repo=$1 dir; dir=$(repo_dir "$repo")
    if [[ -d "$dir/.git" ]]; then
        aiws_run git -C "$dir" fetch --depth 1 origin HEAD || return 1
        aiws_run git -C "$dir" reset --hard FETCH_HEAD || return 1
    else
        aiws_run mkdir -p "$SRC_ROOT" || return 1
        aiws_run git clone --depth 1 "https://github.com/$repo.git" "$dir" || return 1
    fi
}

# Copia src para dst sem .git; pergunta antes de sobrescrever o que não é nosso
copy_skill() {
    local src=$1 dst=$2 agent=$3 name=$4
    if [[ -e "$dst" || -L "$dst" ]]; then
        if diff -rq --exclude=.git "$src" "$dst" >/dev/null 2>&1; then
            log_ok "$dst já está atualizado"; return 0
        fi
        if ! grep -qxF "$agent $name" <(tail -n +2 "$MANIFEST" 2>/dev/null); then
            log_warn "$dst existe e não foi instalado pelo aiws."
            aiws_confirm "Substituir $dst (um backup será criado antes)?" review || { log_warn "Pulando $agent/$name"; return 2; }
        fi
    fi
    # Triagem antes da cópia (0 = ok, 2 = recusada: pula, outro = erro)
    aiws_skill_scan "$src" "$name"; case $? in 0) ;; 2) return 2 ;; *) return 1 ;; esac
    if [[ -e "$dst" || -L "$dst" ]]; then
        aiws_backup_path "$dst"
        aiws_run rm -rf "$dst" || return 1
    fi
    aiws_run mkdir -p "$dst" || return 1
    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        printf '%s[dry-run]%s copiar %s/ para %s/ (sem .git)\n' "$C_BLUE" "$C_NC" "$src" "$dst"
        return 0
    fi
    tar -C "$src" --exclude=.git -cf - . | tar -C "$dst" -xf - || return 1
}

do_install() {
    aiws_has git || { log_error "git não encontrado no PATH"; return 1; }

    local -a agents; mapfile -t agents < <(selected_agents)
    (( ${#agents[@]} )) || { log_error "Nenhum agente encontrado (~/.claude, ~/.codex, ~/.config/opencode, ~/.gemini)"; return 1; }

    local -a entries; mapfile -t entries < <(selected_skills)
    (( ${#entries[@]} )) || { log_error "AIWS_FRONTEND_SKILLS não corresponde a nenhuma skill conhecida"; return 1; }

    local repo
    while IFS= read -r repo; do
        fetch_repo "$repo" || { log_error "Falha ao obter https://github.com/$repo"; return 1; }
    done < <(selected_repos)

    local -a done_lines=()
    local entry name path only agent src dst rc
    for entry in "${entries[@]}"; do
        IFS='|' read -r name repo path only <<<"$entry"
        for agent in "${agents[@]}"; do
            [[ -z "$only" || " $only " == *" $agent "* ]] || continue
            src="$(repo_dir "$repo")/${path//\{agent\}/$(agent_variant "$agent")}"
            src=${src%/.}
            if [[ "$AIWS_DRY_RUN" != 1 && ! -f "$src/SKILL.md" ]]; then
                log_error "SKILL.md ausente em $src (o upstream mudou de estrutura?)"; return 1
            fi
            dst="$(agent_skills_dir "$agent")/$name"
            aiws_run mkdir -p "$(dirname "$dst")" || return 1
            copy_skill "$src" "$dst" "$agent" "$name"; rc=$?
            (( rc == 1 )) && return 1
            (( rc == 0 )) && done_lines+=("$agent $name")
        done
    done

    (( ${#done_lines[@]} )) || { log_error "Nenhuma skill instalada"; return 1; }

    if [[ "$AIWS_DRY_RUN" != 1 ]]; then
        mkdir -p "$(dirname "$MANIFEST")"
        {
            while IFS= read -r repo; do
                printf '%s %s\n' "$repo" "$(git -C "$(repo_dir "$repo")" rev-parse HEAD)"
            done < <(selected_repos) | version_from
            printf '%s\n' "${done_lines[@]}"
        } > "$MANIFEST"
    fi
    log_ok "${#entries[@]} skills de frontend para: ${agents[*]}"
    log_info "Não ative todas de uma vez em cada projeto: comece por frontend-design, color-expert e impeccable."
}

case "${1:-}" in
    installed) installed ;;
    available) available ;;
    install|update) do_install ;;
    *) echo "uso: $0 installed|available|install|update" >&2; exit 2 ;;
esac
