#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - backend Debian/Ubuntu (apt). Contrato em lib/distro.sh.
#
# Usa só os repositórios já configurados: o aiws nunca adiciona repositórios
# de terceiros nem roda 'apt update' por conta própria.
# ==============================================================================

_pkg_debian_name() { echo apt; }

_pkg_debian_update_hint() { echo "sudo apt update && sudo apt upgrade"; }

_pkg_debian_installed() {
    local p out v first=""
    for p in "$@"; do
        out=$(dpkg-query -W -f='${db:Status-Status} ${Version}' "$p" 2>/dev/null) || return 1
        [[ "$out" == "installed "* ]] || return 1
        v=${out#installed }
        [[ "$v" =~ ^[0-9]+:(.*)$ ]] && v=${BASH_REMATCH[1]} # remove a época (2:1.0 -> 1.0)
        [[ -n "$first" ]] || first=$v
    done
    printf '%s\n' "$first"
}

_pkg_debian_available() {
    local v
    v=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/{print $2; exit}')
    [[ "$v" == "(none)" ]] && v=""
    [[ "$v" =~ ^[0-9]+:(.*)$ ]] && v=${BASH_REMATCH[1]}
    printf '%s\n' "$v"
}

# Conta atualizações pendentes pela simulação do apt (lê as listas locais; sem root, sem rede).
_pkg_debian_pending() {
    aiws_has apt-get || return 1
    apt-get -s -o Debug::NoLocking=1 upgrade 2>/dev/null | grep -c '^Inst ' || true
}

_pkg_debian_install() {
    local p
    local -a missing=()
    for p in "$@"; do
        [[ -n "$(_pkg_debian_available "$p")" ]] || missing+=("$p")
    done
    if ((${#missing[@]})); then
        log_error "Fora dos repositórios configurados: ${missing[*]}. Se o índice estiver velho, rode 'sudo apt update'."
        return 1
    fi
    log_info "Pacote(s) da distro: $* (apt)"
    aiws_confirm "Executar: sudo apt-get install --no-install-recommends $* ?" safe || return 2
    local -a extra=()
    [[ "$AIWS_YES" == 1 ]] && extra=(-y)
    aiws_run sudo apt-get install --no-install-recommends "${extra[@]}" "$@"
}
