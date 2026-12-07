#!/usr/bin/env bash
# Chama a API REST do Proxmox VE (/api2/json) usando o hosts.json da skill.
#
# O segredo do token é resolvido aqui dentro e enviado ao curl pela entrada
# padrão (-H @-): não aparece em argv, no histórico do shell nem na saída.
# Só GET roda sem --write; POST/PUT/DELETE exigem --write explícito.
#
# Uso: pve-api.sh [--host NOME] [--write] MÉTODO /caminho [chave=valor ...]
#   pve-api.sh GET /cluster/resources type=vm
#   pve-api.sh --host lab GET /nodes/pve/qemu/100/status/current
#   pve-api.sh --write POST /nodes/pve/qemu/100/status/shutdown timeout=120
#
# Referências de segredo aceitas em api.secret_ref:
#   env:NOME_DA_VARIAVEL   file:/caminho/do/arquivo   op://cofre/item/campo (1Password CLI)
set -euo pipefail

die() { printf 'pve-api: %s\n' "$*" >&2; exit 2; }
usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; }

CONFIG="${PROXMOX_SKILLS_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/proxmox-skills/hosts.json}"
host="" write=0
while (($#)); do
    case "$1" in
        --host) [[ $# -ge 2 ]] || die "--host exige um nome"; host="$2"; shift 2 ;;
        --write) write=1; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        -*) die "opção desconhecida: $1" ;;
        *) break ;;
    esac
done
[[ $# -ge 2 ]] || { usage >&2; exit 2; }
method=$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]'); path="$2"; shift 2

case "$method" in
    GET) ;;
    POST|PUT|DELETE) ((write)) || die "$method altera o Proxmox: repita com --write depois da confirmação do usuário" ;;
    *) die "método inválido: $method" ;;
esac
[[ "$path" == /* && "$path" != *..* && "$path" != *://* && "$path" != *[[:space:]]* ]] || die "caminho inválido: $path"
for kv in "$@"; do [[ "$kv" == *=* ]] || die "parâmetro sem '=': $kv"; done
[[ -r "$CONFIG" ]] || die "config não encontrada: $CONFIG (rode a skill proxmox-hardening)"
command -v curl >/dev/null || die "curl não encontrado"
command -v python3 >/dev/null || die "python3 não encontrado"

# Lê os campos do host escolhido (separados por NUL)
mapfile -d '' -t f < <(python3 -I - "$CONFIG" "$host" <<'PY'
import json, os, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))
name = sys.argv[2] or cfg.get("default") or ""
hosts = cfg.get("hosts") or {}
if name not in hosts:
    sys.exit(f"host '{name}' não existe em {sys.argv[1]} (hosts: {', '.join(hosts) or 'nenhum'})")
h = hosts[name]; api = h.get("api") or {}
web = h.get("web_url") or f"https://{h['host']}:8006"
vals = [web.rstrip("/"), api.get("token_id") or "", api.get("secret_ref") or "",
        "1" if h.get("verify_tls", True) else "0", os.path.expanduser(h.get("ca_file") or "")]
sys.stdout.write("\0".join(vals) + "\0")
PY
) || exit 2
web_url=${f[0]} token_id=${f[1]} secret_ref=${f[2]} verify=${f[3]} ca_file=${f[4]}
[[ "$web_url" == https://* ]] || die "web_url precisa ser https://"
[[ -n "$token_id" && -n "$secret_ref" ]] || die "api.token_id e api.secret_ref são obrigatórios"

case "$secret_ref" in
    env:*)  v=${secret_ref#env:}; [[ "$v" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "nome de variável inválido"; secret=${!v-} ;;
    file:*) p=${secret_ref#file:}; p=${p/#\~/$HOME}; [[ -r "$p" ]] || die "arquivo de segredo ilegível"; secret=$(<"$p") ;;
    op://*) command -v op >/dev/null || die "1Password CLI (op) não encontrado"; secret=$(op read "$secret_ref") ;;
    *) die "secret_ref deve começar com env:, file: ou op://" ;;
esac
secret=${secret//$'\n'/}; secret=${secret//$'\r'/}
[[ -n "$secret" ]] || die "segredo do token vazio"

tls=()
if [[ "$verify" == 1 ]]; then
    [[ -n "$ca_file" ]] && { [[ -r "$ca_file" ]] || die "ca_file ilegível: $ca_file"; tls=(--cacert "$ca_file"); }
else
    printf 'pve-api: AVISO: verify_tls=false, certificado não verificado\n' >&2
    tls=(-k)
fi

data=()
for kv in "$@"; do data+=(--data-urlencode "$kv"); done
args=(--proto =https --tlsv1.2 -sS --fail-with-body --max-time 60 "${tls[@]}" -H @-)
if [[ "$method" == GET ]]; then
    ((${#data[@]})) && args+=(-G "${data[@]}")
else
    args+=(-X "$method" "${data[@]}")
fi

body=$(printf 'Authorization: PVEAPIToken=%s=%s\n' "$token_id" "$secret" | curl "${args[@]}" "$web_url/api2/json$path") || {
    rc=$?; printf '%s\n' "$body" >&2; exit "$rc"; }
unset secret
printf '%s' "$body" | python3 -I -m json.tool 2>/dev/null || printf '%s\n' "$body"
