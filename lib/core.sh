# shellcheck shell=bash
# ==============================================================================
# aiws — núcleo: variáveis globais, logging, redação de segredos, execução
# controlada (dry-run), políticas de confirmação e de privilégio.
# ==============================================================================

AIWS_VERSION="0.1.0"
: "${AIWS_ROOT:?AIWS_ROOT precisa estar definido}"

AIWS_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/aiws"
AIWS_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/aiws"
AIWS_BIN_DIR="${AIWS_BIN_DIR:-$HOME/.local/bin}"
AIWS_CATALOG_DIR="${AIWS_CATALOG_DIR:-$AIWS_ROOT/catalog}"

# Flags globais (sobrescritas por config/defaults.conf e pela linha de comando)
DRY_RUN="${DRY_RUN:-0}"
ASSUME_YES="${ASSUME_YES:-0}"
STRICT="${STRICT:-0}"
NON_INTERACTIVE="${NON_INTERACTIVE:-0}"
ALLOW_CONFIG="${ALLOW_CONFIG:-0}"
VERBOSE="${VERBOSE:-0}"
LOG_FILE="${LOG_FILE:-}"

# ------------------------------------------------------------------------------
# Cores (desativadas sem TTY ou com NO_COLOR)
# ------------------------------------------------------------------------------
if [[ -t 2 && -z "${NO_COLOR:-}" ]]; then
    C_RED=$'\033[0;31m'; C_GREEN=$'\033[0;32m'; C_YELLOW=$'\033[1;33m'
    C_BLUE=$'\033[0;34m'; C_CYAN=$'\033[0;36m'; C_DIM=$'\033[2m'
    C_BOLD=$'\033[1m'; C_NC=$'\033[0m'
else
    C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_CYAN=""; C_DIM=""; C_BOLD=""; C_NC=""
fi

# ------------------------------------------------------------------------------
# Redação de segredos — aplicada a tudo que vai para o log ou para a tela.
# ------------------------------------------------------------------------------
redact() {
    sed -E \
        -e 's/(sk-(ant-|proj-)?)[A-Za-z0-9_-]{8,}/\1[REDACTED]/g' \
        -e 's/(gh[pousr]_)[A-Za-z0-9]{16,}/\1[REDACTED]/g' \
        -e 's/(github_pat_)[A-Za-z0-9_]{16,}/\1[REDACTED]/g' \
        -e 's/(AKIA|ASIA)[0-9A-Z]{16}/\1[REDACTED]/g' \
        -e 's/(AIza)[0-9A-Za-z_-]{30,}/\1[REDACTED]/g' \
        -e 's/([Bb]earer[[:space:]]+)[A-Za-z0-9._~+\/=-]{8,}/\1[REDACTED]/g' \
        -e 's/((api[_-]?key|token|secret|password|passwd|aws_secret_access_key|aws_session_token)[[:space:]]*[=:][[:space:]]*)[^[:space:]"'"'"']+/\1[REDACTED]/Ig'
}

_log_write() {
    [[ -n "$LOG_FILE" ]] || return 0
    printf '%s [%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$1" "$2" | redact >>"$LOG_FILE" 2>/dev/null || true
}

_log_emit() { # nível cor prefixo mensagem
    local level=$1 color=$2 prefix=$3; shift 3
    local msg="$*"
    printf '%s%s%s %s\n' "$color" "$prefix" "$C_NC" "$msg" | redact >&2
    _log_write "$level" "$msg"
}

log_step()  { _log_emit STEP  "$C_BOLD$C_BLUE" "==>" "$*"; }
log_info()  { _log_emit INFO  "$C_CYAN"   "  -" "$*"; }
log_ok()    { _log_emit OK    "$C_GREEN"  "  ✓" "$*"; }
log_warn()  { _log_emit WARN  "$C_YELLOW" "  !" "$*"; }
log_error() { _log_emit ERROR "$C_RED"    "  ✗" "$*"; }
log_debug() { [[ "$VERBOSE" == 1 ]] && _log_emit DEBUG "$C_DIM" "  ·" "$*"; return 0; }
die()       { log_error "$*"; exit 1; }

init_logging() {
    mkdir -p "$AIWS_STATE_DIR/logs" 2>/dev/null || true
    if [[ -z "$LOG_FILE" ]]; then
        LOG_FILE="$AIWS_STATE_DIR/logs/aiws-$(date '+%Y%m%d-%H%M%S').log"
    fi
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    # Logs podem conter caminhos e versões; restringe leitura ao usuário.
    ( umask 077; : >>"$LOG_FILE" ) 2>/dev/null || LOG_FILE=""
    _log_write INFO "aiws $AIWS_VERSION — args: ${AIWS_ARGS:-}"
}

# ------------------------------------------------------------------------------
# Execução controlada
# ------------------------------------------------------------------------------
_quote_cmd() { local out="" a; for a in "$@"; do out+="$(printf '%q' "$a") "; done; printf '%s' "${out% }"; }

# run <cmd...> — executa respeitando --dry-run. Nunca usa eval.
run() {
    local pretty; pretty=$(_quote_cmd "$@")
    if [[ "$DRY_RUN" == 1 ]]; then
        printf '%s[dry-run]%s %s\n' "$C_DIM" "$C_NC" "$pretty" | redact >&2
        _log_write DRYRUN "$pretty"
        return 0
    fi
    _log_write EXEC "$pretty"
    log_debug "exec: $pretty"
    "$@"
}

# run_sudo <cmd...> — privilégio somente quando necessário e nunca coletando
# senha pelo próprio script. Em modo não interativo exige credencial em cache.
run_sudo() {
    if [[ $EUID -eq 0 ]]; then run "$@"; return; fi
    if [[ "$DRY_RUN" == 1 ]]; then run sudo "$@"; return 0; fi
    command -v sudo >/dev/null 2>&1 || { log_error "sudo não encontrado; não é possível executar: $(_quote_cmd "$@")"; return 1; }
    if ! is_interactive && ! sudo -n true 2>/dev/null; then
        log_error "Operação privilegiada requer sudo, mas o modo é não interativo e não há credencial em cache."
        log_info  "Execute 'sudo -v' antes, ou rode sem --non-interactive."
        return 1
    fi
    run sudo "$@"
}

require_not_root() {
    if [[ $EUID -eq 0 ]]; then
        die "Não execute o aiws como root. Ele solicita sudo apenas para o gerenciador de pacotes do sistema."
    fi
}

# ------------------------------------------------------------------------------
# Políticas de confirmação
#   confirm         → operações seguras e descritas no plano (--yes aceita)
#   confirm_config  → altera configurações pessoais (exige --configure ou resposta)
#   confirm_review  → revisão humana obrigatória (AUR); --yes NÃO aceita
# ------------------------------------------------------------------------------
is_interactive() { [[ "$NON_INTERACTIVE" != 1 && -t 0 && -t 2 ]]; }

_ask() {
    local prompt=$1 ans
    is_interactive || return 1
    printf '%s?%s %s [s/N]: ' "$C_YELLOW" "$C_NC" "$prompt" >&2
    read -r ans </dev/tty || return 1
    [[ "$ans" =~ ^([sS]|[sS][iI][mM]|[yY]|[yY][eE][sS])$ ]]
}

confirm() {
    [[ "$DRY_RUN" == 1 ]] && return 0
    [[ "$ASSUME_YES" == 1 ]] && return 0
    _ask "$1"
}

confirm_config() {
    [[ "$DRY_RUN" == 1 ]] && return 0
    [[ "$ALLOW_CONFIG" == 1 ]] && return 0
    if ! is_interactive; then
        log_warn "Alteração de configuração pessoal requer --configure (ou modo interativo): $1"
        return 1
    fi
    _ask "$1 (altera configuração pessoal; backup será criado)"
}

confirm_review() {
    [[ "$DRY_RUN" == 1 ]] && return 0
    if ! is_interactive; then
        log_warn "Revisão humana obrigatória; indisponível em modo não interativo: $1"
        return 1
    fi
    _ask "$1"
}

# ------------------------------------------------------------------------------
# Utilidades
# ------------------------------------------------------------------------------
have() { command -v "$1" >/dev/null 2>&1; }

trim() { local s=$1; s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"; printf '%s' "$s"; }

# split_csv "a, b,c" → imprime um item por linha
split_csv() { local IFS=,; local item; for item in $1; do item=$(trim "$item"); [[ -n "$item" ]] && printf '%s\n' "$item"; done; return 0; }

in_csv() { local needle=$1 hay=$2 item; while IFS= read -r item; do [[ "$item" == "$needle" ]] && return 0; done < <(split_csv "$hay"); return 1; }

# Executa uma string de comando do catálogo sem eval (sem pipes/expansões).
run_catalog_cmd() {
    local -a argv
    read -r -a argv <<<"$1"
    ((${#argv[@]})) || return 1
    "${argv[@]}"
}

machine_arch() {
    case "$(uname -m)" in
        x86_64|amd64) echo x86_64 ;;
        aarch64|arm64) echo aarch64 ;;
        *) uname -m ;;
    esac
}

AIWS_TMP_DIRS=()
make_tmpdir() {
    local d
    mkdir -p "$AIWS_CACHE_DIR/tmp"
    d=$(mktemp -d "$AIWS_CACHE_DIR/tmp/aiws.XXXXXX")
    AIWS_TMP_DIRS+=("$d")
    printf '%s' "$d"
}

cleanup_tmp() {
    local d
    for d in "${AIWS_TMP_DIRS[@]:-}"; do
        [[ -n "$d" && "$d" == "$AIWS_CACHE_DIR/tmp/"* && -d "$d" ]] && rm -rf -- "$d"
    done
    return 0
}

load_config() {
    local f
    for f in "$AIWS_ROOT/config/defaults.conf" "${XDG_CONFIG_HOME:-$HOME/.config}/aiws/aiws.conf"; do
        [[ -f "$f" ]] || continue
        _parse_kv_config "$f"
    done
}

# Parser seguro para KEY="valor" (sem source/eval). Só aceita chaves AIWS_*.
_parse_kv_config() {
    local line key val
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
        if [[ "$line" =~ ^[[:space:]]*(AIWS_[A-Z0-9_]+)[[:space:]]*=[[:space:]]*(.*)$ ]]; then
            key=${BASH_REMATCH[1]}; val=$(trim "${BASH_REMATCH[2]}")
            if [[ "$val" =~ ^\"(.*)\"$ || "$val" =~ ^\'(.*)\'$ ]]; then val=${BASH_REMATCH[1]}; fi
            # Variáveis de ambiente já definidas têm precedência sobre o arquivo.
            if [[ -z "${!key+x}" ]]; then printf -v "$key" '%s' "$val"; fi
        else
            log_warn "config: linha ignorada em $1: $line"
        fi
    done <"$1"
}
