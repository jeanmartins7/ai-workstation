#!/usr/bin/env bash
# ==============================================================================
# ccgs-new — cria um projeto de jogo a partir do Claude Code Game Studios.
#
#   ccgs-new <diretório>            # usa a release espelhada pelo aiws
#   ccgs-new <diretório> --tag vX   # outra tag existente no espelho
#   ccgs-new --list                 # tags disponíveis no espelho
#
# O template é por projeto (agentes, skills, hooks e settings.json em .claude/
# do próprio projeto); nada vai para ~/.claude. O clone parte do espelho local
# (~/.local/share/aiws/ccgs, mantido por 'aiws install|update ccgs') e o remoto
# do GitHub fica como 'upstream', para você adicionar o seu próprio 'origin'.
# Depois: cd <diretório> && claude, e rode /start.
# ==============================================================================
set -euo pipefail

MIRROR="${XDG_DATA_HOME:-$HOME/.local/share}/aiws/ccgs"
UPSTREAM="https://github.com/Donchitos/Claude-Code-Game-Studios.git"

msg() { printf 'ccgs-new: %s\n' "$*" >&2; }
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//' >&2; }

[[ -d "$MIRROR/.git" ]] || { msg "espelho ausente em $MIRROR — rode 'aiws install ccgs'"; exit 1; }

DEST="" TAG=""
while (($#)); do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --list) git -C "$MIRROR" tag --sort=-v:refname; exit 0 ;;
        --tag) TAG="${2:?--tag exige um valor}"; shift ;;
        -*) msg "opção desconhecida: $1"; usage; exit 2 ;;
        *) [[ -z "$DEST" ]] || { msg "só um diretório por vez"; exit 2; }; DEST="$1" ;;
    esac
    shift
done
[[ -n "$DEST" ]] || { usage; exit 2; }
[[ ! -e "$DEST" ]] || { msg "$DEST já existe"; exit 1; }

TAG="${TAG:-$(git -C "$MIRROR" describe --tags --exact-match 2>/dev/null || git -C "$MIRROR" rev-parse --short HEAD)}"
git -C "$MIRROR" rev-parse -q --verify "$TAG^{commit}" >/dev/null || { msg "tag/commit '$TAG' não existe no espelho (veja --list)"; exit 1; }

# Se algo falhar no meio, não deixa um diretório pela metade
trap 'rm -rf -- "$DEST"; msg "falhou; $DEST removido"' ERR
git clone --quiet --no-checkout "$MIRROR" "$DEST"
git -C "$DEST" checkout --quiet -B main "$TAG"
git -C "$DEST" remote remove origin
git -C "$DEST" remote add upstream "$UPSTREAM"
trap - ERR

msg "projeto criado em $DEST (Claude Code Game Studios $TAG)"
msg "próximos passos: cd $DEST && claude  →  /start"
command -v python3 >/dev/null || msg "aviso: python3 ausente — skills e hooks voltam aos padrões do project.yaml"
command -v jq >/dev/null || msg "aviso: jq ausente — hooks perdem validação"
