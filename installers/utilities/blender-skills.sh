#!/usr/bin/env bash
# ==============================================================================
# Blender Skills (kevinbadi/blender-skills) → ~/.claude/skills
#
# O repositório upstream não é um marketplace de plugins: é uma coleção de
# diretórios <skill>/SKILL.md. Este instalador faz um clone raso em
# ~/.cache/aiws/src/blender-skills e copia cada diretório que tem SKILL.md para
# ~/.claude/skills/<skill>. O commit instalado e a lista de skills ficam em
# ~/.local/state/aiws/blender-skills.manifest.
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

REPO_URL="https://github.com/kevinbadi/blender-skills.git"
SRC_DIR="$(aiws_cache_dir)/src/blender-skills"
SKILLS_DIR="$(aiws_real_home)/.claude/skills"
MANIFEST="$(aiws_state_dir)/blender-skills.manifest"

# Manifesto: 1ª linha = commit; demais = nomes das skills instaladas
installed() {
    [[ -s "$MANIFEST" ]] || return 1
    local name
    while IFS= read -r name; do
        [[ -f "$SKILLS_DIR/$name/SKILL.md" ]] || return 1
    done < <(tail -n +2 "$MANIFEST")
    head -n1 "$MANIFEST"
}

available() {
    aiws_has git || return 1
    git ls-remote "$REPO_URL" HEAD 2>/dev/null | cut -c1-7
}

fetch_source() {
    if [[ -d "$SRC_DIR/.git" ]]; then
        aiws_run git -C "$SRC_DIR" fetch --depth 1 origin HEAD || return 1
        aiws_run git -C "$SRC_DIR" reset --hard FETCH_HEAD || return 1
    else
        aiws_run mkdir -p "$(dirname "$SRC_DIR")" || return 1
        aiws_run git clone --depth 1 "$REPO_URL" "$SRC_DIR" || return 1
    fi
}

do_install() {
    aiws_has git || { log_error "git não encontrado no PATH"; return 1; }
    fetch_source || { log_error "Falha ao obter $REPO_URL"; return 1; }

    if [[ "$AIWS_DRY_RUN" == 1 && ! -d "$SRC_DIR" ]]; then
        printf '%s[dry-run]%s copiar cada <skill>/ com SKILL.md para %s/<skill>\n' "$C_BLUE" "$C_NC" "$SKILLS_DIR"
        return 0
    fi

    local -a names=()
    local d name dst
    for d in "$SRC_DIR"/*/; do
        [[ -f "$d/SKILL.md" ]] || continue
        name=$(basename "$d")
        dst="$SKILLS_DIR/$name"
        if [[ -e "$dst" ]]; then
            if diff -rq "$d" "$dst" >/dev/null 2>&1; then
                log_ok "$dst já está atualizado"; names+=("$name"); continue
            fi
            # Só substitui sem perguntar o que este instalador colocou lá antes
            if ! grep -qxF "$name" <(tail -n +2 "$MANIFEST" 2>/dev/null); then
                log_warn "$dst existe e não foi instalado pelo aiws."
                aiws_confirm "Substituir $dst (um backup será criado antes)?" review || { log_warn "Pulando $name"; continue; }
            fi
        fi
        aiws_skill_scan "$d" "$name"; case $? in 0) ;; 2) continue ;; *) return 1 ;; esac
        if [[ -e "$dst" ]]; then
            aiws_backup_path "$dst"
            aiws_run rm -rf "$dst" || return 1
        fi
        aiws_run mkdir -p "$dst" || return 1
        aiws_run cp -a "$d." "$dst/" || return 1
        names+=("$name")
    done

    (( ${#names[@]} )) || { log_error "Nenhum SKILL.md encontrado em $SRC_DIR"; return 1; }

    if [[ "$AIWS_DRY_RUN" != 1 ]]; then
        mkdir -p "$(dirname "$MANIFEST")"
        { git -C "$SRC_DIR" rev-parse --short=7 HEAD; printf '%s\n' "${names[@]}"; } > "$MANIFEST"
    fi
    log_ok "${#names[@]} skills do Blender em $SKILLS_DIR: ${names[*]}"
    log_info "Requer o addon blender-mcp (uvx blender-mcp), ffmpeg e, para image-to-3d, uma chave da Meshy definida pelo usuário."
}

case "${1:-}" in
    installed) installed ;;
    available) available ;;
    install|update) do_install ;;
    *) echo "uso: $0 installed|available|install|update" >&2; exit 2 ;;
esac
