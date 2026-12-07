#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - backend Arch (pacman + AUR). Contrato em lib/distro.sh.
#
# Repositórios oficiais: 'pacman -S --needed', nunca -Sy (atualização parcial).
# AUR: só com revisão humana do PKGBUILD; nunca aceito por --yes.
# ==============================================================================

_pkg_arch_name() { echo pacman; }

_aur_helper() { if aiws_has paru; then echo paru; elif aiws_has yay; then echo yay; fi; }

_pkg_arch_update_hint() {
    local h; h=$(_aur_helper)
    echo "sudo pacman -Syu${h:+ (ou '$h -Syu', que inclui o AUR)}"
}

_pacman_in_repos() { pacman -Si "$1" >/dev/null 2>&1; }

_pkg_arch_installed() {
    local p v first=""
    for p in "$@"; do
        v=$(pacman -Q "$p" 2>/dev/null) || return 1
        [[ -n "$first" ]] || first=${v##* }
    done
    printf '%s\n' "$first"
}

_pkg_arch_available() { pacman -Si "$1" 2>/dev/null | awk -F': *' '/^Version/{print $2; exit}'; }

_pkg_arch_pending() {
    aiws_has checkupdates || return 1
    checkupdates 2>/dev/null | wc -l
}

_pkg_arch_install() {
    local p repos=""
    for p in "$@"; do
        _pacman_in_repos "$p" || { log_error "$p não está nos repositórios sincronizados"; return 1; }
        repos+="$p@$(pacman -Si "$p" | awk -F': *' '/^Repository/{print $2; exit}') "
    done
    # Pendências de atualização = risco de atualização parcial. Nunca rodamos -Sy.
    if aiws_has checkupdates && [[ -n "$(checkupdates 2>/dev/null | head -n1)" ]]; then
        log_warn "Há atualizações pendentes no sistema. Instalar pacotes novos sobre uma base desatualizada"
        log_warn "pode causar atualização parcial. Recomendado: 'sudo pacman -Syu' antes."
        aiws_confirm "Instalar $* mesmo assim (pacman -S --needed, sem -y)?" review || return 2
    fi
    log_info "Pacote oficial: ${repos% }"
    aiws_confirm "Executar: sudo pacman -S --needed $* ?" safe || return 2
    local -a extra=()
    [[ "$AIWS_YES" == 1 ]] && extra=(--noconfirm)
    aiws_run sudo pacman -S --needed "${extra[@]}" "$@"
}

# ------------------------------------------------------------------ AUR
_aur_available() {
    aiws_fetch "https://aur.archlinux.org/rpc/v5/info?arg%5B%5D=$1" 2>/dev/null |
        python3 -c 'import json,sys; r=json.load(sys.stdin)["results"]; print(r[0]["Version"] if r else "")' 2>/dev/null
}

_aur_install() {
    local pkg="$1" helper info url
    helper=$(_aur_helper)
    url="https://aur.archlinux.org/packages/$pkg"
    info=$(aiws_fetch "https://aur.archlinux.org/rpc/v5/info?arg%5B%5D=$pkg" 2>/dev/null |
        python3 -c 'import json,sys,datetime
r=json.load(sys.stdin)["results"]
if not r: sys.exit(1)
r=r[0]; t=lambda x: datetime.datetime.fromtimestamp(x).date() if x else "-"
print("versão={} mantenedor={} votos={} atualizado={} desatualizado={} upstream={}".format(
    r["Version"], r.get("Maintainer") or "ÓRFÃO", r["NumVotes"], t(r["LastModified"]), t(r.get("OutOfDate")), r.get("URL")))' 2>/dev/null) ||
        { log_error "Pacote AUR '$pkg' não encontrado"; return 1; }
    log_warn "AUR é mantido pela comunidade e é potencialmente não confiável: $url"
    log_info "$info"
    if [[ -z "$helper" ]]; then
        log_warn "Nenhum AUR helper (paru/yay). Instalação manual sem privilégios:"
        log_warn "  git clone https://aur.archlinux.org/$pkg.git && cd $pkg && less PKGBUILD && makepkg -si"
        return 2
    fi
    if [[ "$AIWS_DRY_RUN" != 1 && "$AIWS_NON_INTERACTIVE" != 1 && -t 0 ]]; then
        local tmp; tmp=$(mktemp)
        if aiws_download "https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=$pkg" "$tmp"; then
            log_info "Revise o PKGBUILD (fontes, checksums, comandos). Feche o pager para continuar."
            "${PAGER:-less}" "$tmp" || true
        fi
        rm -f "$tmp"
    fi
    # AUR nunca é aceito por --yes: exige revisão humana
    aiws_confirm "Revisou o PKGBUILD e deseja construir/instalar '$pkg' via $helper (sem --noconfirm)?" review || return 2
    aiws_run "$helper" -S --needed "$pkg"
}
