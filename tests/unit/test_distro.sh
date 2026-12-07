#!/usr/bin/env bash
# Testes da detecção de distro (lib/distro.sh) e do mapeamento do catálogo.

_family_of_os_release() {
    local f; f=$(mktemp)
    printf '%b' "$1" >"$f"
    (
        unset AIWS_DISTRO AIWS_DISTRO_FAMILY
        export AIWS_OS_RELEASE="$f"
        load_libs
        aiws_distro_init
        aiws_distro
    )
    rm -f "$f"
}

test_os_release_families() {
    assert_eq "$(_family_of_os_release 'ID=arch\n')" arch "arch"
    assert_eq "$(_family_of_os_release 'ID=omarchy\nID_LIKE=arch\n')" arch "omarchy"
    assert_eq "$(_family_of_os_release 'ID=cachyos\nID_LIKE="arch"\n')" arch "cachyos"
    assert_eq "$(_family_of_os_release 'ID=some-arch-spin\nID_LIKE=arch\n')" arch "derivada via ID_LIKE"
    assert_eq "$(_family_of_os_release 'ID=debian\n')" debian "debian"
    assert_eq "$(_family_of_os_release 'ID=ubuntu\nID_LIKE=debian\n')" debian "ubuntu"
    assert_eq "$(_family_of_os_release 'ID=linuxmint\nID_LIKE="ubuntu debian"\n')" debian "mint"
    assert_eq "$(_family_of_os_release 'ID="fedora"\n')" fedora "fedora"
    assert_eq "$(_family_of_os_release 'ID="rocky"\nID_LIKE="rhel centos fedora"\n')" fedora "rocky"
    assert_eq "$(_family_of_os_release 'ID=alpine\n')" unsupported "alpine"
    assert_eq "$(_family_of_os_release 'ID=opensuse-tumbleweed\nID_LIKE="opensuse suse"\n')" unsupported "opensuse"
}

test_os_release_is_parsed_not_executed() {
    local marker; marker=$(mktemp -u)
    assert_eq "$(_family_of_os_release "ID=debian\$(touch $marker)\nID=fedora\n")" unsupported "valor com \$() não pode casar"
    assert_no_file "$marker"
}

test_aiws_distro_override_and_validation() {
    (
        export AIWS_DISTRO=fedora
        load_libs
        assert_eq "$(aiws_distro)" fedora
        assert_eq "$(pkg_manager_name)" dnf
    ) || exit 1
    (
        export AIWS_DISTRO=gentoo
        load_libs 2>/dev/null
    ) && fail "AIWS_DISTRO inválido deveria abortar"
    return 0
}

test_pkg_hint_per_family() {
    (export AIWS_DISTRO=arch; load_libs; assert_eq "$(aiws_pkg_hint python-pipx pipx pipx)" "sudo pacman -S python-pipx") || exit 1
    (export AIWS_DISTRO=debian; load_libs; assert_eq "$(aiws_pkg_hint python-pipx pipx pipx)" "sudo apt-get install pipx") || exit 1
    (export AIWS_DISTRO=debian; load_libs; assert_contains "$(aiws_pkg_hint uv - uv)" "instalador oficial") || exit 1
    (export AIWS_DISTRO=fedora; load_libs; assert_eq "$(aiws_pkg_hint uv - uv)" "sudo dnf install uv") || exit 1
}

test_real_catalog_system_entries_have_arch_package() {
    load_libs
    aiws_catalog_load "$AIWS_ROOT"
    local id n=0
    for id in "${AIWS_TOOL_IDS[@]}"; do
        [[ "${AIWS_T[$id.method]}" == system ]] || continue
        n=$((n + 1))
        [[ -n "${AIWS_T[$id.pkg_arch]:-}${AIWS_T[$id.pkg_aur]:-}" ]] || fail "$id sem pacote para o Arch"
        [[ -z "${AIWS_T[$id._legacy_method]:-}" ]] || fail "$id ainda usa method = ${AIWS_T[$id._legacy_method]}"
    done
    ((n >= 20)) || fail "esperado >= 20 entradas system, obtido $n"
    assert_eq "${AIWS_T[go.pkg_debian]}" golang-go
    assert_eq "${AIWS_T[go.pkg_fedora]}" golang
}
