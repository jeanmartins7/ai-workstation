#!/usr/bin/env bash
# ==============================================================================
# ai-memory (akitaonrails/ai-memory) → 'ai-memory setup'
#
# O binário vem do AUR (ai-memory-bin, catálogo: ai-memory). 'setup' cria o
# diretório de dados e o token (~/.local/share/ai-memory, arquivo só do dono),
# grava e inicia a unit de usuário ~/.config/systemd/user/ai-memory.service
# (escuta só em 127.0.0.1:49374) e conecta MCP, hooks e skills nos agentes que
# encontrar. O próprio setup mostra o plano e pergunta quais agentes conectar;
# o aiws nunca passa --yes. Em --dry-run roda 'ai-memory setup --plan', que é
# somente leitura. O token nunca é lido nem impresso por este script.
#
# AIWS_AI_MEMORY_AGENTS="claude-code,codex" limita aos agentes listados (--agent).
#
# Ações: installed | available | install | update
# ==============================================================================

set -uo pipefail

AIWS_ROOT="${AIWS_ROOT:-$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)}"
# shellcheck source=../../lib/common.sh
source "$AIWS_ROOT/lib/common.sh"

HOME_DIR="$(aiws_real_home)"
TOKEN_FILE="$HOME_DIR/.local/share/ai-memory/auth-tokens/default"
USER_UNIT="$HOME_DIR/.config/systemd/user/ai-memory.service"

version() { ai-memory --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1; }

installed() {
    aiws_has ai-memory || return 1
    [[ -f "$TOKEN_FILE" && -f "$USER_UNIT" ]] || return 1
    version
}

agent_args() {
    local -a out=() a
    local IFS=,
    for a in ${AIWS_AI_MEMORY_AGENTS:-}; do
        a="${a//[[:space:]]/}"; [[ -n "$a" ]] && out+=(--agent "$a")
    done
    (( ${#out[@]} )) && printf '%s\n' "${out[@]}"
    return 0
}

do_setup() {
    aiws_has ai-memory || { log_error "ai-memory não encontrado no PATH — rode 'aiws install ai-memory' antes"; return 1; }
    local -a args=()
    mapfile -t args < <(agent_args)

    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        log_info "Plano oficial do ai-memory (nada é alterado):"
        ai-memory setup --plan "${args[@]}"
        return 0
    fi
    if [[ "$AIWS_NON_INTERACTIVE" == 1 || ! -t 0 ]]; then
        log_error "'ai-memory setup' pergunta quais agentes conectar; rode num terminal interativo."
        return 2
    fi
    # Não apaga nada, mas guardamos o settings do Claude Code, que o setup edita
    aiws_backup_path "$HOME_DIR/.claude/settings.json"
    aiws_run ai-memory setup "${args[@]}"
}

case "${1:-}" in
    installed) installed ;;
    available) aiws_has ai-memory && version ;;
    install) do_setup ;;
    update) log_info "O setup é idempotente e acompanha o binário: atualize 'ai-memory' (AUR) e, se o changelog pedir, rode 'aiws install ai-memory-setup' de novo." ;;
    *) echo "uso: $0 installed|available|install|update" >&2; exit 2 ;;
esac
