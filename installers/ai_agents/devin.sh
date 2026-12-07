#!/usr/bin/env bash
# ==============================================================================
# Instalador controlado do Devin CLI (Cognition)
#
# Em vez de 'curl https://cli.devin.ai/install.sh | bash', este instalador:
#   1. lê o manifesto oficial https://static.devin.ai/cli/current/manifest.json
#   2. baixa o tarball da plataforma (HTTPS, host static.devin.ai)
#   3. confere o SHA-256 publicado no manifesto
#   4. rejeita tarballs com caminhos absolutos ou '..'
#   5. extrai para ~/.local/share/aiws/devin/<versão> e aponta 'current'
#   6. instala assets/devin-wrapper.sh como ~/.local/bin/devin
# Versões anteriores são mantidas (nada é apagado).
#
# Ações: installed | available | install | update
# ==============================================================================

set -uo pipefail

AIWS_ROOT="${AIWS_ROOT:-$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)}"
# shellcheck source=../../lib/common.sh
source "$AIWS_ROOT/lib/common.sh"
# shellcheck source=../../lib/downloads.sh
source "$AIWS_ROOT/lib/downloads.sh"

MANIFEST_URL="https://static.devin.ai/cli/current/manifest.json"
ALLOWED_PREFIX="https://static.devin.ai/cli/"
WRAPPER_MARKER="aiws-devin-wrapper"
BASE_DIR="$(aiws_data_dir)/devin"
CURRENT="$BASE_DIR/current"
WRAPPER_DST="$(aiws_bin_dir)/devin"

target_triple() {
    case "$(uname -s)-$(uname -m)" in
        Linux-x86_64) echo x86_64-unknown-linux ;;
        Linux-aarch64) echo aarch64-unknown-linux ;;
        *) return 1 ;;
    esac
}

# Imprime "versão<TAB>url<TAB>sha256" para a plataforma atual
read_manifest() {
    local target json
    target=$(target_triple) || { log_error "Plataforma não suportada pelo Devin CLI: $(uname -sm)"; return 1; }
    json=$(aiws_fetch "$MANIFEST_URL") || { log_error "Falha ao ler $MANIFEST_URL"; return 1; }
    python3 -c '
import json,sys
d=json.loads(sys.argv[1]); p=d["platforms"].get(sys.argv[2])
if not p: sys.exit(2)
print(d["version"], p["url"], p["sha256"], sep="\t")' "$json" "$target"
}

installed_version() {
    [[ -x "$CURRENT/bin/devin" ]] || return 1
    basename "$(readlink -f "$CURRENT")"
}

install_wrapper() {
    if [[ -e "$WRAPPER_DST" || -L "$WRAPPER_DST" ]]; then
        if grep -qs "$WRAPPER_MARKER" "$WRAPPER_DST"; then
            cmp -s "$AIWS_ROOT/assets/devin-wrapper.sh" "$WRAPPER_DST" && return 0
        else
            log_warn "$WRAPPER_DST já existe e não pertence ao aiws (provavelmente o instalador oficial)."
            log_warn "Ele não será substituído. Use '$CURRENT/bin/devin' ou remova o link manualmente."
            return 0
        fi
    fi
    aiws_run mkdir -p "$(aiws_bin_dir)"
    aiws_run install -m 0755 "$AIWS_ROOT/assets/devin-wrapper.sh" "$WRAPPER_DST"
}

do_install() {
    local line ver url sum tmp archive dest
    line=$(read_manifest) || return 1
    IFS=$'\t' read -r ver url sum <<<"$line"
    [[ "$ver" =~ ^[0-9A-Za-z._-]+$ ]] || { log_error "Versão inválida no manifesto: $ver"; return 1; }
    [[ "$url" == "$ALLOWED_PREFIX"* ]] || { log_error "URL fora do domínio esperado: $url"; return 1; }
    [[ "$sum" =~ ^[0-9a-f]{64}$ ]] || { log_error "SHA-256 inválido no manifesto"; return 1; }
    dest="$BASE_DIR/$ver"
    log_info "Devin CLI $ver ($(target_triple))"
    log_info "Tarball: $url"
    log_info "SHA-256 esperado: $sum"
    if [[ -x "$dest/bin/devin" ]]; then
        log_ok "Versão $ver já extraída em $dest"
    else
        if [[ "$AIWS_DRY_RUN" == 1 ]]; then
            printf '%s[dry-run]%s baixar, conferir SHA-256 e extrair em %s\n' "$C_BLUE" "$C_NC" "$dest"
        else
            aiws_confirm "Baixar e instalar Devin CLI $ver em $dest?" safe || return 2
            tmp=$(mktemp -d)
            trap 'rm -rf "$tmp"' RETURN
            archive="$tmp/devin.tar.gz"
            aiws_download "$url" "$archive" || { log_error "Falha no download"; return 1; }
            aiws_verify_sha256 "$archive" "$sum" || return 1
            aiws_tar_is_safe "$archive" || { log_error "Tarball contém caminhos inseguros"; return 1; }
            mkdir -p "$tmp/x" "$BASE_DIR"
            tar -xzf "$archive" -C "$tmp/x" --no-same-owner || return 1
            [[ -x "$tmp/x/bin/devin" ]] || { log_error "Layout inesperado: bin/devin não encontrado no tarball"; return 1; }
            mv "$tmp/x" "$dest"
            chmod -R go-w "$dest"
        fi
    fi
    aiws_run ln -sfn "$ver" "$CURRENT"
    install_wrapper
    if [[ "$AIWS_DRY_RUN" == 1 ]]; then log_info "(dry-run) Devin CLI $ver seria instalado."
    else log_ok "Devin CLI $ver instalado. Execute 'devin' para autenticar."; fi
}

do_update() {
    local cur line ver
    cur=$(installed_version) || { log_info "Devin CLI não instalado pelo aiws."; return 0; }
    line=$(read_manifest) || return 1
    ver=${line%%$'\t'*}
    if [[ "$cur" == "$ver" ]]; then log_ok "Devin CLI já está na última versão ($cur)"; return 0; fi
    log_info "Atualização disponível: $cur -> $ver (a versão anterior é mantida em $BASE_DIR)"
    do_install
}

case "${1:-}" in
    installed) installed_version ;;
    available) read_manifest 2>/dev/null | cut -f1 ;;
    install) do_install ;;
    update) do_update ;;
    *) echo "uso: $0 installed|available|install|update" >&2; exit 2 ;;
esac
