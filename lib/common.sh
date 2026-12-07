#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - utilitários comuns: logging, flags globais, confirmação e execução
# ==============================================================================

# Guarda contra inclusão dupla
[[ -n "${_AIWS_COMMON_LOADED:-}" ]] && return 0
_AIWS_COMMON_LOADED=1

# --- Estado global (preenchido por bin/aiws a partir de defaults.conf + flags) ---
: "${AIWS_DRY_RUN:=0}"
: "${AIWS_YES:=0}"
: "${AIWS_STRICT:=0}"
: "${AIWS_NON_INTERACTIVE:=0}"
: "${AIWS_LOG_FILE:=}"
: "${AIWS_VERBOSE:=0}"

# --- Cores (desligadas quando a saída não é um terminal ou NO_COLOR está setado) ---
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    C_GREEN=$'\033[0;32m'; C_YELLOW=$'\033[1;33m'; C_RED=$'\033[0;31m'
    C_BLUE=$'\033[0;34m'; C_CYAN=$'\033[0;36m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'; C_NC=$'\033[0m'
else
    C_GREEN=''; C_YELLOW=''; C_RED=''; C_BLUE=''; C_CYAN=''; C_BOLD=''; C_DIM=''; C_NC=''
fi

# Remove possíveis segredos antes de gravar em log (tokens, senhas, chaves AWS)
_aiws_redact() {
    sed -E \
        -e 's/(AKIA|ASIA)[A-Z0-9]{16}/\1****************/g' \
        -e 's/((token|secret|password|passwd|api[_-]?key)[=: ]+)[^ ]+/\1<redacted>/Ig' \
        -e 's/(gh[pousr]_)[A-Za-z0-9]{20,}/\1<redacted>/g' \
        -e 's/(sk-[A-Za-z0-9_-]{4})[A-Za-z0-9_-]{16,}/\1<redacted>/g'
}

_aiws_log_to_file() {
    [[ -z "$AIWS_LOG_FILE" ]] && return 0
    printf '%s [%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "$1" "$2" | _aiws_redact >>"$AIWS_LOG_FILE" 2>/dev/null || true
}

log_section() { printf '\n%s### %s ###%s\n' "$C_GREEN$C_BOLD" "$1" "$C_NC"; _aiws_log_to_file SECTION "$1"; }
log_info()    { printf '%s--- %s%s\n' "$C_CYAN" "$1" "$C_NC"; _aiws_log_to_file INFO "$1"; }
log_ok()      { printf '%s==> %s%s\n' "$C_GREEN" "$1" "$C_NC"; _aiws_log_to_file OK "$1"; }
log_warn()    { printf '%s!!! %s%s\n' "$C_YELLOW" "$1" "$C_NC" >&2; _aiws_log_to_file WARN "$1"; }
log_error()   { printf '%sxxx %s%s\n' "$C_RED" "$1" "$C_NC" >&2; _aiws_log_to_file ERROR "$1"; }
log_debug()   { [[ "$AIWS_VERBOSE" == 1 ]] && printf '%s    %s%s\n' "$C_DIM" "$1" "$C_NC" >&2; _aiws_log_to_file DEBUG "$1"; return 0; }
die()         { log_error "$1"; exit "${2:-1}"; }

# Representação legível de um argv (para dry-run e logs)
aiws_quote_cmd() {
    local out='' a
    for a in "$@"; do out+="$(printf '%q' "$a") "; done
    printf '%s' "${out% }"
}

# Executa um comando respeitando --dry-run. Nunca usa eval: recebe argv.
aiws_run() {
    local shown
    shown=$(aiws_quote_cmd "$@")
    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        printf '%s[dry-run]%s %s\n' "$C_BLUE" "$C_NC" "$shown"
        _aiws_log_to_file DRYRUN "$shown"
        return 0
    fi
    _aiws_log_to_file RUN "$shown"
    "$@"
}

# Pergunta sim/não.
#   $1 = mensagem
#   $2 = nível: "safe" (aceita --yes) | "review" (exige humano; --yes não basta)
# Retorna 0 para sim. Em --dry-run sempre retorna 0 (nada será executado de fato).
aiws_confirm() {
    local msg="$1" level="${2:-safe}" reply
    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        log_debug "(dry-run) confirmação presumida: $msg"
        return 0
    fi
    if [[ "$level" == safe && "$AIWS_YES" == 1 ]]; then
        log_debug "--yes: $msg"
        return 0
    fi
    if [[ "$AIWS_NON_INTERACTIVE" == 1 || ! -t 0 ]]; then
        log_warn "Sem terminal interativo para confirmar: $msg (pulado)"
        return 1
    fi
    # Um programa anterior pode ter deixado o TTY em modo raw/sem icrnl: o Enter
    # vira "^M" e o read nunca termina. Restaura a entrada por linha antes de ler.
    stty icrnl -igncr -inlcr icanon echo isig 2>/dev/null || true
    read -r -p "${C_BOLD}?? ${msg} [s/N]: ${C_NC}" reply || return 1
    [[ "$reply" =~ ^[SsYy]$ ]]
}

# Diretórios do usuário real (suporta execução acidental via sudo, como nos scripts antigos)
aiws_real_home() {
    if [[ "$EUID" -eq 0 && -n "${SUDO_USER:-}" ]]; then
        getent passwd "$SUDO_USER" | cut -d: -f6
    else
        printf '%s' "$HOME"
    fi
}

aiws_state_dir() { printf '%s' "${XDG_STATE_HOME:-$(aiws_real_home)/.local/state}/aiws"; }
aiws_cache_dir() { printf '%s' "${XDG_CACHE_HOME:-$(aiws_real_home)/.cache}/aiws"; }
aiws_data_dir()  { printf '%s' "${XDG_DATA_HOME:-$(aiws_real_home)/.local/share}/aiws"; }
aiws_bin_dir()   { printf '%s' "$(aiws_real_home)/.local/bin"; }

aiws_has() { command -v "$1" >/dev/null 2>&1; }
