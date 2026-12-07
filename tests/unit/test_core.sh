#!/usr/bin/env bash
# Testes unitários das bibliotecas (sem rede, sem alterar o sistema)

FIX="$AIWS_ROOT/tests/fixtures/catalog"

test_version_ge_is_semantic() {
    load_libs
    assert_ok aiws_version_ge 22.0.0 22.0.0
    assert_ok aiws_version_ge 22.10.0 22.9.0
    assert_ok aiws_version_ge v26.8.1 22
    assert_ok aiws_version_ge 100.0 22.0.0
    assert_fail aiws_version_ge 9.11.2 22.0.0      # lexicograficamente "9" > "2"
    assert_fail aiws_version_ge 21.99.99 22.0.0
    assert_fail aiws_version_ge 22.5.0 22.19.0
    assert_ok aiws_version_ge 22.19.0-rc.1 22.19.0
}

test_extract_version() {
    load_libs
    assert_eq "$(aiws_extract_version 'aws-cli/2.34.32 Python/3.14.7')" "2.34.32"
    assert_eq "$(aiws_extract_version 'v26.8.1')" "26.8.1"
    assert_eq "$(aiws_extract_version 'git version 2.55.0')" "2.55.0"
    assert_eq "$(aiws_extract_version 'sem versão')" ""
}

test_catalog_parses_and_overrides() {
    load_libs
    local out
    out=$(aiws_catalog_load "$FIX" 2>&1)
    aiws_catalog_load "$FIX" 2>/dev/null
    assert_eq "${#AIWS_TOOL_IDS[@]}" 4 "número de ferramentas"
    assert_eq "$(tget alpha name)" "Alpha Override" "override em tools.d"
    assert_eq "$(tget beta package)" "@scope/beta"
    assert_eq "$(tget gamma missing default)" "default" "valor padrão"
    assert_contains "$out" "linha inválida ignorada"
    assert_contains "$out" "'alpha' redefinido"
}

test_catalog_validate_detects_errors() {
    load_libs
    aiws_catalog_load "$FIX" 2>/dev/null
    assert_ok aiws_catalog_validate
    AIWS_T[beta.method]=wget
    AIWS_T[alpha.source]=http://inseguro.example
    AIWS_T[gamma.depends]=nao-existe
    unset 'AIWS_T[delta.verify]'
    local out
    out=$(aiws_catalog_validate) && fail "deveria falhar"
    assert_contains "$out" "beta: método inválido"
    assert_contains "$out" "alpha: source deve ser https://"
    assert_contains "$out" "gamma: depends referencia ferramenta inexistente"
    assert_contains "$out" "delta: campo obrigatório ausente: verify"
}

test_real_catalog_is_valid() {
    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    local out
    out=$(aiws_catalog_validate) || fail "catálogo real inválido: $out"
    ((${#AIWS_TOOL_IDS[@]} > 20)) || fail "catálogo real muito pequeno"
}

test_real_catalog_never_uses_plain_http_or_sudo_npm() {
    ! grep -nE '^(source|docs)\s*=\s*http://' "$AIWS_ROOT/config/tools.ini" || fail "URL http:// no catálogo"
    # comandos executados (aiws_run/linha de comando), não mensagens de ajuda
    ! grep -rnE '^\s*(aiws_run +)?sudo +(npm|pip)|aiws_run +sudo +pacman +-Sy|pacman -Sy(\s|$)[^u]' \
        "$AIWS_ROOT/bin" "$AIWS_ROOT/lib" "$AIWS_ROOT/installers" "$AIWS_ROOT/assets" ||
        fail "uso proibido de sudo npm/pip ou pacman -Sy"
}

test_select_filters() {
    load_libs
    aiws_catalog_load "$FIX" 2>/dev/null
    local r
    AIWS_SEL_ALL=1; r=$(aiws_catalog_select | tr '\n' ' ')
    assert_eq "$r" "alpha beta " "--all exclui manual e obsoletas"
    AIWS_SEL_ALL=0 AIWS_SEL_CATEGORY=ide; r=$(aiws_catalog_select | tr '\n' ' ')
    assert_eq "$r" "gamma delta "
    AIWS_SEL_CATEGORY="" AIWS_SEL_PROFILE=full AIWS_SEL_EXCLUDE=beta; r=$(aiws_catalog_select | tr '\n' ' ')
    assert_eq "$r" "alpha "
    AIWS_SEL_PROFILE="" AIWS_SEL_EXCLUDE="" AIWS_SEL_ONLY="gamma,beta"; r=$(aiws_catalog_select | tr '\n' ' ')
    assert_eq "$r" "beta gamma "
    AIWS_SEL_ONLY=""; r=$(aiws_catalog_select gamma | tr '\n' ' ')
    assert_eq "$r" "gamma " "seleção por id"
    r=$( (aiws_catalog_select nao-existe) 2>&1) && fail "id desconhecido deveria falhar"
    assert_contains "$r" "Ferramenta desconhecida"
}

test_dry_run_never_executes() {
    load_libs
    local tmp; tmp=$(mktemp -d)
    AIWS_DRY_RUN=1
    local out; out=$(aiws_run touch "$tmp/criado")
    assert_no_file "$tmp/criado"
    assert_contains "$out" "[dry-run] touch"
    AIWS_DRY_RUN=0
    aiws_run touch "$tmp/criado"
    assert_file "$tmp/criado"
    rm -rf "$tmp"
}

test_confirm_levels() {
    load_libs
    AIWS_DRY_RUN=0 AIWS_NON_INTERACTIVE=1 AIWS_YES=0
    assert_fail aiws_confirm "x" safe </dev/null
    AIWS_YES=1
    assert_ok aiws_confirm "x" safe </dev/null
    assert_fail aiws_confirm "AUR/integração" review </dev/null   # --yes não basta
}

test_log_redacts_secrets() {
    load_libs
    local tmp; tmp=$(mktemp)
    AIWS_LOG_FILE="$tmp"
    log_info "token=abc123 AKIAABCDEFGHIJKLMNOP ghp_aaaaaaaaaaaaaaaaaaaaaaaaaaaa sk-ant-abcdefghijklmnopqrstuvwxyz" >/dev/null
    local c; c=$(<"$tmp")
    assert_not_contains "$c" "abc123"
    assert_not_contains "$c" "ABCDEFGHIJKLMNOP"
    assert_not_contains "$c" "aaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    assert_not_contains "$c" "abcdefghijklmnopqrstuvwxyz"
    rm -f "$tmp"
}

test_requirement_ok() {
    load_libs
    AIWS_PREREQ_STATUS=([node]=ok [npm]=ok [pipx]=missing [python]=ok)
    AIWS_PREREQ_VERSION=([node]=22.11.0 [python]=3.10.4)
    assert_ok aiws_requirement_ok node
    assert_ok aiws_requirement_ok "node>=22"
    assert_fail aiws_requirement_ok "node>=22.19"
    assert_fail aiws_requirement_ok pipx
    assert_fail aiws_requirement_ok "python>=3.11"
    assert_ok aiws_requirement_ok bash               # comando arbitrário presente
    assert_fail aiws_requirement_ok comando-que-nao-existe-xyz
}

test_probe_does_not_use_shell() {
    load_libs
    local tmp; tmp=$(mktemp -d)
    # metacaracteres viram argumentos literais, nunca comandos
    aiws_probe "echo ok; touch $tmp/injetado" >/dev/null
    assert_no_file "$tmp/injetado"
    assert_eq "$(aiws_probe 'echo $HOME')" '$HOME'
    rm -rf "$tmp"
}

test_sha256_and_tar_safety() {
    load_libs
    local tmp; tmp=$(mktemp -d)
    echo conteudo >"$tmp/f"
    local sum; sum=$(sha256sum "$tmp/f" | cut -d' ' -f1)
    assert_ok aiws_verify_sha256 "$tmp/f" "$sum" >/dev/null
    assert_fail aiws_verify_sha256 "$tmp/f" "$(printf '0%.0s' {1..64})" 2>/dev/null
    assert_fail aiws_verify_sha256 "$tmp/f" "" 2>/dev/null
    mkdir -p "$tmp/a/b"; echo x >"$tmp/a/b/ok"
    tar -czf "$tmp/ok.tgz" -C "$tmp/a" b
    assert_ok aiws_tar_is_safe "$tmp/ok.tgz"
    python3 - "$tmp/bad.tgz" <<'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz") as t:
    data = b"x"
    info = tarfile.TarInfo("../escape"); info.size = len(data)
    t.addfile(info, io.BytesIO(data))
PY
    assert_fail aiws_tar_is_safe "$tmp/bad.tgz"
    rm -rf "$tmp"
}

test_download_refuses_http() {
    load_libs
    local out
    out=$(aiws_download "http://example.org/x.sh" /dev/null 2>&1) && fail "deveria recusar http"
    assert_contains "$out" "não HTTPS"
}
