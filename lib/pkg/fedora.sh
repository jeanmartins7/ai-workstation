#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - backend Fedora/RHEL (dnf). Contrato em lib/distro.sh.
#
# Usa só os repositórios já habilitados: o aiws nunca habilita COPR nem
# repositórios de terceiros.
# ==============================================================================

_pkg_fedora_name() { echo dnf; }

_pkg_fedora_update_hint() { echo "sudo dnf upgrade --refresh"; }

_pkg_fedora_installed() {
    local p v first=""
    for p in "$@"; do
        v=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "$p" 2>/dev/null) || return 1
        [[ -n "$first" ]] || first=$v
    done
    printf '%s\n' "$first"
}

# 'dnf info' lista o instalado e depois o disponível: a última versão vence.
_pkg_fedora_available() {
    dnf info -q "$1" 2>/dev/null |
        awk -F': *' '/^Version/{v=$2} /^Release/{r=$2} END{if (v != "") print v (r != "" ? "-" r : "")}'
}

_pkg_fedora_pending() {
    aiws_has dnf || return 1
    local out rc
    out=$(dnf check-update -q 2>/dev/null); rc=$?
    case $rc in
        0) echo 0 ;;
        100) grep -c '^[^[:space:]]' <<<"$out" || true ;;
        *) return 1 ;;
    esac
}

_pkg_fedora_install() {
    local p
    local -a missing=()
    for p in "$@"; do
        [[ -n "$(_pkg_fedora_available "$p")" ]] || missing+=("$p")
    done
    if ((${#missing[@]})); then
        log_error "Fora dos repositórios habilitados: ${missing[*]}."
        return 1
    fi
    log_info "Pacote(s) da distro: $* (dnf)"
    aiws_confirm "Executar: sudo dnf install $* ?" safe || return 2
    local -a extra=()
    [[ "$AIWS_YES" == 1 ]] && extra=(-y)
    aiws_run sudo dnf install "${extra[@]}" "$@"
}
