#!/usr/bin/env bash
# ==============================================================================
# install.sh — instala o aiws a partir de uma GitHub Release, sem root e sem sudo.
#
#   curl -fsSLO https://github.com/jeanmartins7/ai-workstation/releases/latest/download/install.sh
#   less install.sh && bash install.sh                # última versão
#   bash install.sh --version 0.2.0                   # versão específica
#   bash install.sh --no-preflight                    # não roda 'aiws preflight' no fim
#
# O que faz:
#   1. baixa aiws-<versão>.tar.gz e SHA256SUMS da release;
#   2. confere o SHA-256 (aborta se divergir);
#   3. extrai em ${XDG_DATA_HOME:-~/.local/share}/aiws/<versão> e aponta 'current' para ela;
#   4. cria ~/.local/bin/aiws -> .../aiws/current/bin/aiws (não sobrescreve outro aiws).
# Proveniência (opcional): gh attestation verify aiws-<versão>.tar.gz --repo jeanmartins7/ai-workstation
# ==============================================================================
set -euo pipefail

REPO="${AIWS_REPO:-jeanmartins7/ai-workstation}"
VERSION=""
PREFLIGHT=1

msg() { printf 'aiws-install: %s\n' "$*" >&2; }
die() { msg "erro: $*"; exit 1; }
usage() { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//' >&2; }

while (($#)); do
    case "$1" in
        --version) [[ $# -ge 2 ]] || die "--version exige um valor"; VERSION="${2#v}"; shift 2 ;;
        --version=*) VERSION="${1#--version=}"; VERSION="${VERSION#v}"; shift ;;
        --no-preflight) PREFLIGHT=0; shift ;;
        -h | --help) usage; exit 0 ;;
        *) die "opção desconhecida: $1 (veja --help)" ;;
    esac
done

[[ "$EUID" -ne 0 ]] || die "não execute como root; o aiws é instalado por usuário."
for c in curl tar sha256sum; do command -v "$c" >/dev/null 2>&1 || die "comando necessário ausente: $c"; done
[[ "$REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "AIWS_REPO inválido: $REPO"

BASE="https://github.com/$REPO/releases"
if [[ -z "$VERSION" ]]; then
    # /releases/latest redireciona para /releases/tag/vX.Y.Z
    url=$(curl -fsSL --proto '=https' --tlsv1.2 -o /dev/null -w '%{url_effective}' "$BASE/latest") ||
        die "não foi possível consultar a última release de $REPO"
    VERSION="${url##*/}"; VERSION="${VERSION#v}"
fi
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || die "versão inválida: '$VERSION'"

DATA="${XDG_DATA_HOME:-$HOME/.local/share}/aiws"
DEST="$DATA/$VERSION"
BIN_DIR="$HOME/.local/bin"
LINK="$BIN_DIR/aiws"
TARBALL="aiws-$VERSION.tar.gz"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

msg "baixando aiws $VERSION de $BASE"
for f in "$TARBALL" SHA256SUMS; do
    curl -fsSL --proto '=https' --tlsv1.2 -o "$tmp/$f" "$BASE/download/v$VERSION/$f" || die "falha ao baixar $f"
done

msg "conferindo SHA-256"
(cd "$tmp" && grep -E "  $TARBALL\$" SHA256SUMS | sha256sum -c --quiet -) || die "SHA-256 divergente para $TARBALL — abortado"

if [[ -x "$DEST/bin/aiws" ]]; then
    msg "versão $VERSION já extraída em $DEST"
else
    # Extrai ao lado do destino e só então renomeia: uma falha nunca deixa versão pela metade
    mkdir -p "$DATA"
    part=$(mktemp -d "$DATA/.partial.XXXXXX")
    tar -xzf "$tmp/$TARBALL" -C "$part" --strip-components=1 --no-same-owner
    [[ -x "$part/bin/aiws" ]] || die "pacote sem bin/aiws (restos em $part)"
    mv -T "$part" "$DEST"
fi
ln -sfn "$VERSION" "$DATA/current"

mkdir -p "$BIN_DIR"
target="$DATA/current/bin/aiws"
if [[ -L "$LINK" ]]; then
    case "$(readlink "$LINK")" in
        "$target" | "$DATA"/*) ln -sfn "$target" "$LINK" ;;
        *) die "$LINK já aponta para $(readlink "$LINK"); remova-o e rode de novo (não sobrescrevo outro aiws)" ;;
    esac
elif [[ -e "$LINK" ]]; then
    die "$LINK já existe e não é um link; remova-o e rode de novo"
else
    ln -s "$target" "$LINK"
fi
msg "instalado: $LINK -> $target"

[[ ":$PATH:" == *":$BIN_DIR:"* ]] ||
    msg "aviso: $BIN_DIR não está no PATH. Adicione ao shell rc: export PATH=\"\$HOME/.local/bin:\$PATH\""

if ((PREFLIGHT)); then
    "$target" preflight || true
fi

cat >&2 <<EOF

Próximos passos:
  aiws list                               # catálogo e estado atual
  aiws install --profile core --dry-run   # plano do perfil essencial
  aiws doctor                             # diagnóstico
EOF
