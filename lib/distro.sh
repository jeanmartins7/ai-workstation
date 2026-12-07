#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - detecção da distribuição e fachada do gerenciador de pacotes do sistema
#
# Famílias suportadas: arch | debian | fedora. Qualquer outra vira 'unsupported'
# (os métodos que não dependem da distro — npm, pipx, uv, skills — continuam
# funcionando). Override: AIWS_DISTRO=arch|debian|fedora|unsupported.
#
# Cada backend (lib/pkg/<família>.sh) implementa, recebendo nomes de pacote:
#   _pkg_<f>_installed <pkg...>   -> 0 se todos instalados; imprime a versão do 1º
#   _pkg_<f>_available <pkg>      -> imprime a versão candidata (vazio = indisponível)
#   _pkg_<f>_install   <pkg...>   -> instala (respeita --dry-run / confirmação)
#   _pkg_<f>_pending              -> imprime nº de atualizações pendentes; 1 = não verificável
#   _pkg_<f>_update_hint          -> comando de atualização do sistema inteiro
#   _pkg_<f>_name                 -> nome do gerenciador (para mensagens)
# ==============================================================================

[[ -n "${_AIWS_DISTRO_LOADED:-}" ]] && return 0
_AIWS_DISTRO_LOADED=1

AIWS_DISTRO_FAMILIES=(arch debian fedora)

# Lê uma chave de um arquivo os-release sem executá-lo (o arquivo é dado, não código).
_os_release_get() {
    local file="$1" key="$2" line val
    [[ -r "$file" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == "$key="* ]] || continue
        val="${line#*=}"
        val="${val#[\"\']}"; val="${val%[\"\']}"
        printf '%s' "$val"
        return 0
    done <"$file"
    return 1
}

_os_release_file() {
    local f
    for f in "${AIWS_OS_RELEASE:-}" /etc/os-release /usr/lib/os-release; do
        [[ -n "$f" && -r "$f" ]] && { printf '%s' "$f"; return 0; }
    done
    return 1
}

# Mapeia um ID de os-release para uma família.
_distro_family_of() {
    case "$1" in
        arch | archarm | artix | endeavouros | manjaro | manjaro-arm | cachyos | garuda | omarchy) echo arch ;;
        debian | ubuntu | linuxmint | pop | elementary | zorin | kali | raspbian | neon | tuxedo) echo debian ;;
        fedora | rhel | centos | rocky | almalinux | ol | nobara | ultramarine) echo fedora ;;
        *) return 1 ;;
    esac
}

# Calcula a família da distro e guarda em AIWS_DISTRO_FAMILY (no shell atual, não em
# subshell, para que o cache valha para todas as chamadas seguintes).
# Ordem: AIWS_DISTRO, ID, cada item de ID_LIKE.
aiws_distro_init() {
    local fam="" file id like t
    if [[ -n "${AIWS_DISTRO:-}" ]]; then
        case "$AIWS_DISTRO" in
            arch | debian | fedora | unsupported) fam=$AIWS_DISTRO ;;
            *) die "AIWS_DISTRO inválido: $AIWS_DISTRO (use arch, debian, fedora ou unsupported)" ;;
        esac
    elif file=$(_os_release_file); then
        id=$(_os_release_get "$file" ID || true)
        like=$(_os_release_get "$file" ID_LIKE || true)
        for t in $id $like; do
            fam=$(_distro_family_of "$t") && break
            fam=""
        done
    fi
    AIWS_DISTRO_FAMILY=${fam:-unsupported}
}

# Família da distro atual: arch | debian | fedora | unsupported.
aiws_distro() {
    [[ -n "${AIWS_DISTRO_FAMILY:-}" ]] || aiws_distro_init
    printf '%s\n' "$AIWS_DISTRO_FAMILY"
}

# Nome legível da distro (PRETTY_NAME).
aiws_distro_pretty() {
    local file
    file=$(_os_release_file) && _os_release_get "$file" PRETTY_NAME && return 0
    echo desconhecido
}

aiws_distro_supported() { [[ "$(aiws_distro)" != unsupported ]]; }

# ------------------------------------------------------------------ fachada
_pkg_call() {
    local op="$1" fam; shift
    fam=${AIWS_DISTRO_FAMILY:-unsupported}
    if [[ "$fam" == unsupported ]]; then
        case "$op" in
            name) echo "nenhum" ;;
            update_hint) echo "o gerenciador de pacotes da sua distro" ;;
        esac
        return 1
    fi
    "_pkg_${fam}_${op}" "$@"
}

pkg_installed() { _pkg_call installed "$@"; }
pkg_available() { _pkg_call available "$@"; }
pkg_install() { _pkg_call install "$@"; }
pkg_pending() { _pkg_call pending; }
pkg_update_hint() { _pkg_call update_hint; }
pkg_manager_name() { _pkg_call name; }

# Dica de instalação de um pré-requisito para mensagens. Recebe o nome do pacote em
# cada família (arch debian fedora); "-" = não empacotado ali.
#   aiws_pkg_hint python-pipx pipx pipx  ->  "sudo apt-get install pipx" (no Debian)
aiws_pkg_hint() {
    local p
    case "${AIWS_DISTRO_FAMILY:-unsupported}" in
        arch) p=$1; [[ "$p" != - ]] && { echo "sudo pacman -S $p"; return; } ;;
        debian) p=$2; [[ "$p" != - ]] && { echo "sudo apt-get install $p"; return; } ;;
        fedora) p=$3; [[ "$p" != - ]] && { echo "sudo dnf install $p"; return; } ;;
    esac
    echo "o gerenciador de pacotes da sua distro ou o instalador oficial"
}

# Pacotes do sistema de uma entrada 'method = system' na distro atual: pkg_<família>
# ou, só no Arch, pkg_aur. 0 se a entrada tem pacote para esta distro.
aiws_system_has_pkg() {
    local fam=${AIWS_DISTRO_FAMILY:-unsupported}
    [[ "$fam" != unsupported && -n "${AIWS_T[$1.pkg_$fam]:-}" ]] && return 0
    [[ "$fam" == arch && -n "${AIWS_T[$1.pkg_aur]:-}" ]]
}

for _f in "${AIWS_DISTRO_FAMILIES[@]}"; do
    # shellcheck disable=SC1090
    source "$AIWS_ROOT/lib/pkg/$_f.sh"
done
unset _f

aiws_distro_init
