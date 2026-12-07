#!/usr/bin/env bash
# ==============================================================================
# claude-mem (thedotmack/claude-mem) → Claude Code
#
# Usa o instalador oficial 'npx claude-mem install' (o pacote npm instalado com
# 'npm i -g' é só a biblioteca e não registra hooks nem o worker). A versão é
# fixada na mesma consultada em 'npm view' para que o plano mostre o que roda.
#
# O instalador registra o marketplace thedotmack e o plugin claude-mem em
# ~/.claude/plugins, adiciona hooks, coloca o launcher em ~/.local/bin/claude-mem
# e instala Bun/uv se faltarem. Telemetria desligada por padrão aqui
# (CLAUDE_MEM_TELEMETRY=off); exporte CLAUDE_MEM_TELEMETRY=on para permitir.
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
MARKER="$CLAUDE_DIR/plugins/marketplaces/thedotmack/.install-version"

installed() {
    [[ -f "$MARKER" ]] || return 1
    grep -oE '"version"[[:space:]]*:[[:space:]]*"[^"]+"' "$MARKER" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+[^"]*' | head -n1
}

available() { npm view claude-mem version 2>/dev/null; }

backup_config() {
    local f
    for f in settings.json plugins/known_marketplaces.json plugins/installed_plugins.json; do
        aiws_backup_path "$CLAUDE_DIR/$f"
    done
    # Sem Bun, o claude-mem roda o instalador do Bun, que acrescenta PATH/completions ao rc do shell
    if ! aiws_has bun && [[ ! -x "$(aiws_real_home)/.bun/bin/bun" ]]; then
        log_warn "Bun ausente: o claude-mem vai instalá-lo em ~/.bun e editar ~/.zshrc/~/.bashrc (BUN_INSTALL e PATH)."
        for f in .zshrc .bashrc; do aiws_backup_path "$(aiws_real_home)/$f"; done
    fi
}

# $1 = subcomando do claude-mem (install | update)
run_claude_mem() {
    local sub="$1" ver
    aiws_has npx || { log_error "npx não encontrado no PATH (Node do usuário)"; return 1; }
    ver=$(available) || ver=""
    [[ -n "$ver" ]] || { log_error "Não foi possível consultar 'npm view claude-mem version'"; return 1; }

    local -a args=("$sub")
    # Sem terminal o instalador aborta se não houver provedor; 'claude' = memória local no plano Anthropic
    if [[ "$sub" == install && ( "$AIWS_NON_INTERACTIVE" == 1 || ! -t 0 ) ]]; then
        args+=(--provider claude)
    fi

    backup_config
    log_info "claude-mem@$ver $sub (telemetria: ${CLAUDE_MEM_TELEMETRY:-off})"
    aiws_run env CLAUDE_MEM_TELEMETRY="${CLAUDE_MEM_TELEMETRY:-off}" \
        npx --yes "claude-mem@$ver" "${args[@]}"
}

case "${1:-}" in
    installed) installed ;;
    available) available ;;
    install) run_claude_mem install ;;
    update) run_claude_mem update ;;
    *) echo "uso: $0 installed|available|install|update" >&2; exit 2 ;;
esac
