#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - downloads HTTPS, checksums e backups de configuração
# ==============================================================================

[[ -n "${_AIWS_DOWNLOADS_LOADED:-}" ]] && return 0
_AIWS_DOWNLOADS_LOADED=1

# Baixa somente via HTTPS (inclusive redirecionamentos) com TLS >= 1.2.
aiws_download() {
    local url="$1" dest="$2"
    [[ "$url" == https://* ]] || { log_error "URL recusada (não HTTPS): $url"; return 1; }
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL --retry 2 --max-time "${AIWS_DOWNLOAD_TIMEOUT:-300}" \
        -o "$dest" "$url"
}

# Lê uma URL para stdout (para manifestos/APIs)
aiws_fetch() {
    local url="$1"
    [[ "$url" == https://* ]] || { log_error "URL recusada (não HTTPS): $url"; return 1; }
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL --max-time 30 "$url"
}

aiws_sha256() { sha256sum "$1" | cut -d' ' -f1; }

# Verifica sha256. $2 vazio = falha (não aceitamos "sem checksum" silenciosamente).
aiws_verify_sha256() {
    local file="$1" expected="$2" actual
    [[ -z "$expected" ]] && { log_error "Checksum esperado ausente para $file"; return 1; }
    actual=$(aiws_sha256 "$file")
    if [[ "$actual" != "$expected" ]]; then
        log_error "Checksum divergente para $file"
        log_error "  esperado: $expected"
        log_error "  obtido:   $actual"
        return 1
    fi
    log_ok "SHA-256 conferido ($actual)"
}

# Verifica se um tar não contém caminhos absolutos nem '..'
aiws_tar_is_safe() {
    ! tar -tzf "$1" | grep -qE '^/|(^|/)\.\.(/|$)'
}

# ------------------------------------------------------------------------------
# Backups: cópia com timestamp em ~/.local/state/aiws/backups/<ts>/<caminho>
# Nada é apagado; restauração é manual (cp -a).
# ------------------------------------------------------------------------------
aiws_backup_path() {
    local src="$1" ts dest home
    [[ -e "$src" ]] || return 0
    home=$(aiws_real_home)
    ts="${AIWS_BACKUP_TS:-$(date +%Y%m%d-%H%M%S)}"
    dest="$(aiws_state_dir)/backups/$ts/${src#"$home"/}"
    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        printf '%s[dry-run]%s backup %s -> %s\n' "$C_BLUE" "$C_NC" "$src" "$dest"
        return 0
    fi
    mkdir -p "$(dirname "$dest")"
    cp -a "$src" "$dest"
    chmod -R go-rwx "$(aiws_state_dir)/backups/$ts" 2>/dev/null || true
    log_ok "Backup: $src -> $dest"
}
