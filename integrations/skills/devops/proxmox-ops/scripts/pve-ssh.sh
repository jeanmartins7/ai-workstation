#!/usr/bin/env bash
# Roda um comando no host Proxmox por SSH usando o hosts.json da skill.
#
# Sempre com BatchMode (sem senha interativa) e StrictHostKeyChecking=yes:
# a chave do host precisa estar no known_hosts (a skill proxmox-hardening
# registra e confere a impressão digital). Com use_sudo=true, prefixa "sudo -n"
# (exceto com --no-sudo, para comandos que o usuário roda sem root, ex.: journalctl).
#
# Uso: pve-ssh.sh [--host NOME] [--no-sudo] -- 'comando'
#   pve-ssh.sh -- 'pveversion -v'
#   pve-ssh.sh --host lab -- 'zpool status -x'
set -euo pipefail

die() { printf 'pve-ssh: %s\n' "$*" >&2; exit 2; }
usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; }

CONFIG="${PROXMOX_SKILLS_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/proxmox-skills/hosts.json}"
host="" nosudo=0
while (($#)); do
    case "$1" in
        --host) [[ $# -ge 2 ]] || die "--host exige um nome"; host="$2"; shift 2 ;;
        --no-sudo) nosudo=1; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        *) die "use -- antes do comando" ;;
    esac
done
[[ $# -eq 1 && -n "$1" ]] || die "passe o comando remoto como um único argumento depois de --"
cmd="$1"
[[ -r "$CONFIG" ]] || die "config não encontrada: $CONFIG (rode a skill proxmox-hardening)"

mapfile -d '' -t f < <(python3 -I - "$CONFIG" "$host" <<'PY'
import json, os, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))
name = sys.argv[2] or cfg.get("default") or ""
hosts = cfg.get("hosts") or {}
if name not in hosts:
    sys.exit(f"host '{name}' não existe em {sys.argv[1]} (hosts: {', '.join(hosts) or 'nenhum'})")
h = hosts[name]
if not h.get("ssh_user"):
    sys.exit(f"host '{name}' sem ssh_user: SSH desativado para ele")
vals = [h["host"], h["ssh_user"], str(h.get("ssh_port", 22)),
        os.path.expanduser(h.get("ssh_key") or ""), "1" if h.get("use_sudo") else "0"]
sys.stdout.write("\0".join(vals) + "\0")
PY
) || exit 2
addr=${f[0]} user=${f[1]} port=${f[2]} key=${f[3]} sudo=${f[4]}
[[ "$port" =~ ^[0-9]+$ ]] || die "ssh_port inválida"

opts=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=10 -p "$port")
[[ -n "$key" ]] && opts+=(-i "$key" -o IdentitiesOnly=yes)
[[ "$sudo" == 1 && "$nosudo" == 0 ]] && cmd="sudo -n $cmd"
exec ssh "${opts[@]}" "$user@$addr" -- "$cmd"
