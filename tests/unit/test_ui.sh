#!/usr/bin/env bash
# Caixas de seleção do 'aiws install' (lib/ui.sh). As teclas vêm de um arquivo
# (AIWS_MENU_IN) e o desenho vai para /dev/null.

_menu_env() {
    sandbox
    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    export AIWS_MENU_IN="$SANDBOX/keys" AIWS_MENU_OUT=/dev/null
}

WRITES_IDS=(rtk claude-skill-writes codex-skill-writes opencode-skill-writes antigravity-skill-writes)

test_provider_and_group_of_agent_variants() {
    _menu_env
    assert_eq "$(aiws_tool_provider backend-dr-jskill-agy)" antigravity-cli "provedor pelo depends"
    assert_eq "$(aiws_tool_provider claude-code)" "" "o agente não é complemento de si mesmo"
    assert_eq "$(aiws_tool_provider rtk)" "" "rtk não pertence a um agente"
    assert_eq "$(aiws_tool_group backend-dr-jskill-codex)" backend-dr-jskill
    assert_eq "$(aiws_tool_group codex-skill-writes)" skill-writes
    assert_eq "$(aiws_tool_group_label backend-dr-jskill-codex)" dr-jskill
    assert_eq "$(aiws_tool_group_label codex-skill-writes)" "Skill writes"
}

test_enter_keeps_everything_selected() {
    _menu_env
    local -a chosen=()
    printf '\n\n' >"$AIWS_MENU_IN"
    aiws_menu_select chosen "${WRITES_IDS[@]}" || fail "menu cancelado"
    assert_eq "${chosen[*]}" "${WRITES_IDS[*]}"
}

test_first_box_clears_all_then_pick_providers() {
    _menu_env
    local -a chosen=()
    # Ferramentas: Enter (todas). Provedores: Espaço na 1ª linha desmarca todos,
    # depois marca Claude Code (linha 2) e OpenCode (linha 4).
    printf '\n j jj \n' >"$AIWS_MENU_IN"
    aiws_menu_select chosen "${WRITES_IDS[@]}" || fail "menu cancelado"
    assert_eq "${chosen[*]}" "rtk claude-skill-writes opencode-skill-writes"
}

test_uncheck_one_tool() {
    _menu_env
    local -a chosen=()
    # Ferramentas: desce até rtk (linha 2) e desmarca. Provedores: Enter (todos).
    printf 'j \n\n' >"$AIWS_MENU_IN"
    aiws_menu_select chosen "${WRITES_IDS[@]}" || fail "menu cancelado"
    assert_eq "${chosen[*]}" "claude-skill-writes codex-skill-writes opencode-skill-writes antigravity-skill-writes"
}

test_quit_cancels() {
    _menu_env
    local -a chosen=()
    printf 'q' >"$AIWS_MENU_IN"
    assert_fail aiws_menu_select chosen "${WRITES_IDS[@]}"
}

test_install_profile_uses_menu_and_skips_per_item_questions() {
    sandbox
    local b out
    mkdir -p "$HOME/.local/bin"
    for b in claude codex opencode agy; do
        printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/$b"; chmod +x "$HOME/.local/bin/$b"
    done
    export PATH="$HOME/.local/bin:$PATH" AIWS_MENU_IN="$SANDBOX/keys" AIWS_MENU_OUT=/dev/null
    # Perfil writes tem só uma ferramenta (4 agentes): vai direto aos provedores.
    # Desmarca todos e marca só Codex.
    printf ' jj \n' >"$AIWS_MENU_IN"
    out=$(aiws install --profile writes --dry-run 2>&1) || fail "install falhou: $out"
    assert_contains "$out" "$HOME/.agents/skills/writes"
    assert_not_contains "$out" "$HOME/.claude/skills/writes"
    assert_not_contains "$out" "Aplicar " "não deveria perguntar item a item"
}

test_no_menu_flag_and_explicit_ids_skip_menu() {
    sandbox
    export AIWS_MENU_IN="$SANDBOX/keys" AIWS_MENU_OUT=/dev/null
    printf 'q' >"$AIWS_MENU_IN"
    local out
    out=$(aiws install --profile writes --dry-run --no-menu 2>&1)
    assert_not_contains "$out" "Cancelado"
    out=$(aiws install claude-skill-writes codex-skill-writes --dry-run 2>&1)
    assert_not_contains "$out" "Cancelado"
}
