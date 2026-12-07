#!/usr/bin/env bash
# ==============================================================================
# Integração global do RTK com o Claude Code ('rtk init -g')
#
# Não assume que a interface do 'rtk init' é estável: lê 'rtk init --help' e só
# usa as flags que a versão instalada anuncia. Faz backup de ~/.claude antes.
#
# Ações: installed | available | install | update
# ==============================================================================

set -uo pipefail

AIWS_ROOT="${AIWS_ROOT:-$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)}"
# shellcheck source=../../lib/common.sh
source "$AIWS_ROOT/lib/common.sh"
# shellcheck source=../../lib/downloads.sh
source "$AIWS_ROOT/lib/downloads.sh"

CLAUDE_DIR="$(aiws_real_home)/.claude"

rtk_help() { rtk init --help 2>&1; }
supports() { grep -qE -- "(^|[[:space:],])$1([[:space:],=]|$)" <<<"$(rtk_help)"; }

# Heurística: o hook do RTK registrado no settings.json global
installed() {
    aiws_has rtk || return 1
    grep -qs '"rtk hook' "$CLAUDE_DIR/settings.json" || return 1
    rtk --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1
}

do_install() {
    aiws_has rtk || { log_error "rtk não encontrado no PATH"; return 1; }
    # Garante que é o RTK correto (há um homônimo 'Rust Type Kit')
    rtk gain >/dev/null 2>&1 || { log_error "'rtk gain' falhou — o 'rtk' no PATH não parece ser o rtk-ai/rtk"; return 1; }
    supports --global || { log_error "Esta versão do rtk não anuncia '--global' em 'rtk init --help'; integração não aplicada"; return 1; }

    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        if supports --dry-run; then
            log_info "Prévia oficial do rtk (nenhum arquivo é gravado):"
            rtk init --global --dry-run
        else
            printf '%s[dry-run]%s rtk init --global\n' "$C_BLUE" "$C_NC"
        fi
        return 0
    fi

    local f
    for f in settings.json CLAUDE.md RTK.md; do aiws_backup_path "$CLAUDE_DIR/$f"; done
    local -a args=(--global)
    # Em modo não interativo, não deixa o rtk alterar settings.json sem perguntar
    if [[ "$AIWS_NON_INTERACTIVE" == 1 ]] && supports --no-patch; then args+=(--no-patch); fi
    aiws_run rtk init "${args[@]}"
}

case "${1:-}" in
    installed) installed ;;
    available) aiws_has rtk && rtk --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 ;;
    install) do_install ;;
    update) log_info "A integração acompanha o binário do rtk; atualize 'rtk' e, se o changelog pedir, rode 'aiws install rtk-claude-init' de novo." ;;
    *) echo "uso: $0 installed|available|install|update" >&2; exit 2 ;;
esac
