#!/usr/bin/env bash
# ==============================================================================
# px-start — inicia o Px (https://github.com/genotrance/px) como proxy local e
# imprime as variáveis de proxy para o shell atual.
#
#   eval "$(px-start)"                       # usa px.ini / PX_* já configurados
#   eval "$(px-start --proxy=proxy.corp:8080)"
#   eval "$(px-start --pac=http://wpad/proxy.pac --port=3129)"
#   px-start --status | --stop | --foreground
#
# Opções desconhecidas são repassadas ao 'px'. Credenciais do proxy NÃO são
# aceitas aqui: use o keyring ('px --username=DOMINIO\\usuario --password').
# Mensagens vão para stderr; somente os 'export' vão para stdout.
# ==============================================================================
set -euo pipefail

PORT=3128
FOREGROUND=0
ACTION=start
NO_PROXY_DEFAULT="localhost,127.0.0.1,::1"
declare -a PX_ARGS=()

RUN_DIR="${XDG_RUNTIME_DIR:-/tmp}"
PID_FILE="$RUN_DIR/px-start.pid"
LOG_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/aiws/px.log"

msg() { printf 'px-start: %s\n' "$*" >&2; }

usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2; }

for arg in "$@"; do
    case "$arg" in
        -h|--help) usage; exit 0 ;;
        --stop) ACTION=stop ;;
        --status) ACTION=status ;;
        --foreground) FOREGROUND=1 ;;
        --port=*) PORT="${arg#--port=}"; PX_ARGS+=("$arg") ;;
        --password*) msg "não passe senhas por linha de comando; use o keyring do Px"; exit 2 ;;
        *) PX_ARGS+=("$arg") ;;
    esac
done
[[ "$PORT" =~ ^[0-9]+$ ]] || { msg "porta inválida: $PORT"; exit 2; }

running_pid() {
    local pid
    [[ -r "$PID_FILE" ]] || return 1
    pid=$(<"$PID_FILE")
    [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null && grep -qa 'px' "/proc/$pid/cmdline" 2>/dev/null || return 1
    echo "$pid"
}

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; }

print_env() {
    local url="http://127.0.0.1:$PORT"
    printf 'export http_proxy=%q https_proxy=%q HTTP_PROXY=%q HTTPS_PROXY=%q\n' "$url" "$url" "$url" "$url"
    printf 'export no_proxy=%q NO_PROXY=%q\n' "${no_proxy:-$NO_PROXY_DEFAULT}" "${NO_PROXY:-${no_proxy:-$NO_PROXY_DEFAULT}}"
    msg "proxy ativo em $url (desfaça com: unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY)"
}

case "$ACTION" in
    status)
        if pid=$(running_pid); then msg "rodando (pid $pid, porta $PORT)"; exit 0; fi
        msg "parado"; exit 1 ;;
    stop)
        if pid=$(running_pid); then kill "$pid" && rm -f "$PID_FILE" && msg "parado (pid $pid)"; else msg "não estava rodando"; fi
        exit 0 ;;
esac

command -v px >/dev/null 2>&1 || { msg "px não encontrado. Instale com: aiws install px-proxy (ou pipx install px-proxy)"; exit 127; }

if [[ "$FOREGROUND" == 1 ]]; then
    exec px --log=4 "${PX_ARGS[@]}"
fi

if pid=$(running_pid) && port_open; then
    msg "já rodando (pid $pid)"
    print_env
    exit 0
fi
if port_open; then
    msg "a porta $PORT já está em uso por outro processo; use --port=N"
    exit 1
fi

mkdir -p "$(dirname "$LOG_FILE")"
nohup px "${PX_ARGS[@]}" >>"$LOG_FILE" 2>&1 &
echo $! >"$PID_FILE"

for _ in $(seq 1 50); do
    port_open && { print_env; exit 0; }
    kill -0 "$(<"$PID_FILE")" 2>/dev/null || break
    sleep 0.1
done
msg "o Px não abriu a porta $PORT. Veja $LOG_FILE ou rode 'px-start --foreground'."
exit 1
