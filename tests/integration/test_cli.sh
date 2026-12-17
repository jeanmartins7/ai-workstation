#!/usr/bin/env bash
# Testes de integração do CLI 'aiws' em HOME descartável com stubs (sem rede, sem sudo)

snapshot() { (cd "$HOME" && find . -mindepth 1 | sort); }

test_help_and_unknown_option() {
    sandbox
    local out
    out=$(aiws help) || fail "help deveria retornar 0"
    assert_contains "$out" "aiws install"
    out=$(aiws install --nao-existe 2>&1) && fail "opção desconhecida deveria falhar"
    assert_contains "$out" "Opção desconhecida"
}

test_list_profile_shows_installed_and_available() {
    sandbox
    local out p
    out=$(aiws list profile 2>&1) || fail "list profile falhou: $out"
    assert_contains "$out" "PERFIL"
    for p in core ia ide backend frontend mobile devops security proxmox writes science models-3d gamedev proxy full; do
        grep -Eq "^$p +(instalado|parcial|disponível) +[0-9]+/[0-9]+ " <<<"$out" || fail "perfil ausente: $p"
    done
    grep -Eq "^devops +[a-zí]+ +[0-9]+/157 " <<<"$out" || fail "total devops incorreto"
    grep -Eq "^writes +[a-zí]+ +[0-9]+/4 " <<<"$out" || fail "total writes incorreto"
    assert_not_contains "$out" "agents"
    [[ "$(aiws list profiles 2>&1)" == "$out" ]] || fail "alias 'profiles' difere"
    out=$(aiws list profile devops 2>&1) && fail "argumento extra deveria falhar"
    assert_contains "$out" "Uso: aiws list profile"
}

test_profiles_full_is_virtual_and_names_are_validated() {
    sandbox
    local out full all
    out=$(aiws list --profile nao-existe 2>&1) && fail "perfil desconhecido deveria falhar"
    assert_contains "$out" "Perfil desconhecido: nao-existe"
    out=$(aiws list --profile agents 2>&1) || fail "alias agents falhou"
    assert_contains "$out" "renomeado para 'ia'"
    ! grep -rnE '^profiles *=.*\bfull\b' "$AIWS_ROOT/config" || fail "'full' não deve constar nas entradas"
    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    full=$(AIWS_SEL_PROFILE=full aiws_catalog_select | sort)
    all=$(AIWS_SEL_ALL=1 aiws_catalog_select | sort)
    assert_eq "$full" "$all" "--profile full deve ser igual a --all"
    out=$(AIWS_SEL_PROFILE=backend,writes aiws_catalog_select | grep -v '^backend-' | tr '\n' ' ')
    assert_eq "$out" "typescript ts-node types-node claude-skill-writes codex-skill-writes opencode-skill-writes antigravity-skill-writes " "múltiplos perfis"
    assert_eq "$(AIWS_SEL_PROFILE=backend,writes aiws_catalog_select | grep -c '^backend-')" 264 "skills backend em múltiplos perfis"
}

test_install_requires_selection() {
    sandbox
    local out
    out=$(aiws install --non-interactive 2>&1) && fail "install sem seleção deveria falhar"
    assert_contains "$out" "Informe ferramentas"
}

test_preflight_reports_semantic_node_version() {
    sandbox
    local out
    out=$(FAKE_NODE_VERSION=9.11.2 aiws preflight 2>&1)
    assert_contains "$out" "[incompatible] node"
    out=$(FAKE_NODE_VERSION=9.11.2 aiws preflight --strict 2>&1) && fail "--strict deveria falhar com node < 22"
    out=$(FAKE_NODE_VERSION=22.11.0 aiws preflight 2>&1)
    assert_contains "$out" "[ok]          node       22.11.0"
}

test_dry_run_changes_nothing() {
    sandbox
    local before after
    before=$(snapshot)
    aiws install typescript aws-refresh claude-skill-aiws spec-kit --dry-run --non-interactive >/dev/null 2>&1
    after=$(snapshot)
    # o stub do npm cria o prefixo ao ser consultado; nada além disso pode surgir
    after=$(grep -v '^./.npm-global' <<<"$after")
    assert_eq "$after" "$before" "dry-run alterou o HOME"
    assert_not_contains "$(<"$STUB_LOG")" "npm install"
    assert_not_contains "$(<"$STUB_LOG")" "uv tool install"
}

test_npm_install_without_sudo_and_idempotent() {
    sandbox
    local out
    out=$(aiws install typescript --yes --non-interactive 2>&1) || fail "install falhou: $out"
    assert_contains "$(<"$STUB_LOG")" "npm install -g --no-fund --no-audit typescript"
    assert_not_contains "$(<"$STUB_LOG")" "SUDO"
    assert_file "$HOME/.local/state/aiws/installs.tsv"
    : >"$STUB_LOG"
    out=$(aiws install typescript --yes --non-interactive 2>&1)
    assert_contains "$out" "Já instalado"
    assert_not_contains "$(<"$STUB_LOG")" "npm install"
}

test_node_too_old_blocks_npm_tools_only() {
    sandbox
    local out
    out=$(FAKE_NODE_VERSION=20.0.0 aiws install typescript aws-refresh --yes --non-interactive 2>&1)
    assert_contains "$out" "requisito não satisfeito: node>=22"
    assert_not_contains "$(<"$STUB_LOG")" "npm install"
    assert_file "$HOME/.local/bin/aws-refresh"           # independente do Node
    out=$(FAKE_NODE_VERSION=20.0.0 aiws install typescript --yes --non-interactive --strict 2>&1) &&
        fail "--strict deveria abortar"
    return 0
}

test_non_interactive_without_yes_skips() {
    sandbox
    aiws install aws-refresh --non-interactive >/dev/null 2>&1
    assert_no_file "$HOME/.local/bin/aws-refresh"
}

test_asset_never_overwrites_without_review() {
    sandbox
    aiws install aws-refresh --yes --non-interactive >/dev/null 2>&1
    assert_file "$HOME/.local/bin/aws-refresh"
    echo "# alteração pessoal" >>"$HOME/.local/bin/aws-refresh"
    local out
    out=$(aiws install aws-refresh --yes --non-interactive 2>&1)
    assert_contains "$out" "Já instalado"
    out=$(aiws update aws-refresh --yes --non-interactive 2>&1)
    assert_contains "$out" "difere do asset"
    assert_contains "$(<"$HOME/.local/bin/aws-refresh")" "# alteração pessoal"
}

test_config_changes_need_human_even_with_yes() {
    sandbox
    mkdir -p "$HOME/.local/bin"
    printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/claude"; chmod +x "$HOME/.local/bin/claude"
    export PATH="$HOME/.local/bin:$PATH"
    local out
    out=$(aiws install claude-skill-aiws --yes --non-interactive 2>&1)
    assert_no_file "$HOME/.claude/skills/aiws/SKILL.md"
    assert_contains "$out" "requer confirmação interativa"
}

test_writes_skill_targets_every_agent() {
    sandbox
    local -a ids=(claude-skill-writes codex-skill-writes opencode-skill-writes antigravity-skill-writes)
    local -a dirs=(.claude/skills .agents/skills .config/opencode/skills .gemini/config/skills)
    local b d out
    mkdir -p "$HOME/.local/bin"
    for b in claude codex opencode agy; do
        printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/$b"; chmod +x "$HOME/.local/bin/$b"
    done
    export PATH="$HOME/.local/bin:$PATH"

    out=$(aiws install "${ids[@]}" --dry-run --non-interactive 2>&1) || fail "dry-run falhou: $out"
    for d in "${dirs[@]}"; do
        assert_contains "$out" "$HOME/$d/writes"
        assert_no_file "$HOME/$d/writes"
    done

    # Instalação real pelo adaptador (a confirmação humana é coberta em outro teste)
    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    for b in "${ids[@]}"; do _asset_install "$b" || fail "$b não instalou"; done
    for d in "${dirs[@]}"; do
        assert_contains "$(<"$HOME/$d/writes/SKILL.md")" "name: writes"
    done
    for b in "${ids[@]}"; do assert_ok _asset_installed "$b"; done
}

test_manual_tools_are_reported_not_installed() {
    sandbox
    local out
    out=$(aiws install windsurf --yes --non-interactive 2>&1)
    assert_contains "$out" "sem método de instalação verificável"
    assert_contains "$out" "manual"
}

test_uv_tool_install_spec_kit() {
    sandbox
    local out
    out=$(aiws install spec-kit --yes --non-interactive 2>&1)
    assert_contains "$(<"$STUB_LOG")" "uv tool install specify-cli"
    assert_contains "$out" "instalado"
}

test_log_file_is_private() {
    sandbox
    aiws install aws-refresh --yes --non-interactive --log-file "$HOME/l/aiws.log" >/dev/null 2>&1
    assert_file "$HOME/l/aiws.log"
    assert_eq "$(stat -c %a "$HOME/l/aiws.log")" "600"
}

test_backup_config_skips_credentials() {
    sandbox
    mkdir -p "$HOME/.claude"
    echo '{}' >"$HOME/.claude/settings.json"
    echo 'segredo' >"$HOME/.claude/.credentials.json"
    aiws backup-config >/dev/null 2>&1
    local copies; copies=$(find "$HOME/.local/state/aiws/backups" -type f)
    assert_contains "$copies" "settings.json"
    assert_not_contains "$copies" "credentials"
}

test_validate_and_user_dropin() {
    sandbox
    mkdir -p "$XDG_CONFIG_HOME/aiws/tools.d"
    printf '[quebrada]\nname = X\nmethod = invalido\n' >"$XDG_CONFIG_HOME/aiws/tools.d/x.ini"
    local out
    out=$(aiws validate 2>&1) && fail "drop-in inválido deveria falhar"
    assert_contains "$out" "quebrada: método inválido"
}

test_aws_refresh_flow() {
    sandbox
    local s="$AIWS_ROOT/assets/aws-refresh.sh" out
    out=$("$s" inexistente 2>&1) && fail "perfil inexistente deveria falhar"
    out=$("$s" default 2>&1) && fail "perfil não-SSO inválido deveria falhar"
    assert_contains "$out" "não usa SSO"
    out=$("$s" sso-dev --export 2>/dev/null) || fail "fluxo SSO falhou"
    assert_contains "$(<"$STUB_LOG")" "sso login --profile sso-dev"
    assert_contains "$out" "export AWS_PROFILE=sso-dev"
    : >"$STUB_LOG"
    "$s" sso-dev >/dev/null 2>&1
    assert_not_contains "$(<"$STUB_LOG")" "sso login"   # sessão válida: não reloga
}

test_px_start_refuses_password_and_missing_px() {
    sandbox
    local out
    out=$("$AIWS_ROOT/assets/px-start.sh" --password=x 2>&1) && fail "senha por argumento deveria ser recusada"
    assert_contains "$out" "keyring"
    out=$("$AIWS_ROOT/assets/px-start.sh" 2>&1); [[ $? -eq 127 ]] || fail "sem px deveria sair com 127"
}

test_devin_wrapper_without_binary() {
    sandbox
    local out
    out=$("$AIWS_ROOT/assets/devin-wrapper.sh" --version 2>&1); [[ $? -eq 127 ]] || fail "esperado 127"
    assert_contains "$out" "aiws install devin-cli"
    mkdir -p "$XDG_DATA_HOME/aiws/devin/1.0/bin"
    printf '#!/bin/sh\necho "devin 1.0 $*"\n' >"$XDG_DATA_HOME/aiws/devin/1.0/bin/devin"
    chmod +x "$XDG_DATA_HOME/aiws/devin/1.0/bin/devin"
    ln -s 1.0 "$XDG_DATA_HOME/aiws/devin/current"
    assert_eq "$("$AIWS_ROOT/assets/devin-wrapper.sh" x)" "devin 1.0 x"
}

test_egm_plugins_detection_and_dry_run() {
    sandbox
    mkdir -p "$HOME/.local/bin"
    cat >"$HOME/.local/bin/agy" <<'EOF'
#!/bin/sh
if [ "$1" = "plugin" ] && [ "$2" = "help" ]; then echo "install <target>"; exit 0; fi
if [ "$1" = "plugin" ] && [ "$2" = "list" ]; then echo '{"imports":[]}'; exit 0; fi
echo "1.2.12"
EOF
    cat >"$HOME/.local/bin/claude" <<'EOF'
#!/bin/sh
if [ "$1" = "plugin" ] && [ "$2" = "--help" ]; then echo "marketplace"; exit 0; fi
if [ "$1" = "plugin" ] && [ "$2" = "list" ]; then
    [ -f "$HOME/.claude/egm_installed" ] && printf "egm@egm\nVersion: 0.1.0\n" && exit 0
    exit 0
fi
echo "2.0.0"
EOF
    cat >"$HOME/.local/bin/codex" <<'EOF'
#!/bin/sh
if [ "$1" = "plugin" ] && [ "$2" = "--help" ]; then echo "marketplace"; exit 0; fi
if [ "$1" = "plugin" ] && [ "$2" = "list" ]; then
    echo '{"installed":[]}'
    exit 0
fi
echo "0.1.0"
EOF
    chmod +x "$HOME/.local/bin/agy" "$HOME/.local/bin/claude" "$HOME/.local/bin/codex"
    export PATH="$HOME/.local/bin:$PATH"

    local out
    out=$(aiws install egm-agy egm-claude egm-codex --dry-run --non-interactive 2>&1) || fail "dry-run egm falhou: $out"
    assert_contains "$out" "egm-agy"
    assert_contains "$out" "egm-claude"
    assert_contains "$out" "egm-codex"

    # Simula plugins instalados nos 3 agentes e verifica detecção
    mkdir -p "$HOME/.gemini/config/plugins/egm"
    echo '{"name":"egm","version":"0.1.0"}' >"$HOME/.gemini/config/plugins/egm/plugin.json"
    mkdir -p "$HOME/.claude" && touch "$HOME/.claude/egm_installed"
    mkdir -p "$HOME/.codex/plugins/cache/egm/egm/0.1.0"

    out=$(aiws list --only egm-agy,egm-claude,egm-codex 2>&1) || fail "list egm falhou: $out"
    assert_contains "$out" "egm-agy"
    assert_contains "$out" "egm-claude"
    assert_contains "$out" "egm-codex"
    assert_not_contains "$out" "ausente"
}

test_frontend_profile_detection_and_dry_run() {
    sandbox
    mkdir -p "$HOME/.local/bin"
    cat >"$HOME/.local/bin/agy" <<'EOF'
#!/bin/sh
if [ "$1" = "plugin" ] && [ "$2" = "help" ]; then echo "install <target>"; exit 0; fi
if [ "$1" = "plugin" ] && [ "$2" = "list" ]; then echo '{"imports":[]}'; exit 0; fi
if [ "$1" = "mcp" ] && [ "$2" = "help" ]; then echo "add"; exit 0; fi
echo "1.5.19"
EOF
    cat >"$HOME/.local/bin/claude" <<'EOF'
#!/bin/sh
if [ "$1" = "plugin" ] && [ "$2" = "--help" ]; then echo "marketplace"; exit 0; fi
if [ "$1" = "plugin" ] && [ "$2" = "list" ]; then exit 0; fi
echo "2.0.0"
EOF
    chmod +x "$HOME/.local/bin/agy" "$HOME/.local/bin/claude"
    export PATH="$HOME/.local/bin:$PATH"

    local out
    out=$(aiws install shadcn-mcp-claude shadcn-mcp-agy magic-21st-claude magic-21st-agy frontend-design-claude frontend-design-agy web-design-guidelines-claude web-design-guidelines-agy chrome-devtools-mcp-claude chrome-devtools-mcp-agy --dry-run --non-interactive 2>&1) || fail "dry-run frontend falhou: $out"
    assert_contains "$out" "claude mcp add --scope user shadcn -- npx -y shadcn@latest mcp"
    assert_contains "$out" "agy mcp add chrome-devtools -- npx -y chrome-devtools-mcp@latest --no-usage-statistics"
    assert_contains "$out" "sparse-checkout set skills/web-design-guidelines"
    assert_contains "$out" "frontend-design-agy"

    # Simula MCPs e skills já configurados e verifica detecção
    echo '{"mcpServers":{"shadcn":{}}}' >"$HOME/.claude.json"
    mkdir -p "$HOME/.gemini/config/skills/web-design-guidelines"
    echo '{"mcpServers":{"shadcn":{},"chrome-devtools":{}}}' >"$HOME/.gemini/config/mcp_config.json"
    touch "$HOME/.gemini/config/skills/web-design-guidelines/SKILL.md"

    out=$(aiws list --only shadcn-mcp-claude,shadcn-mcp-agy,chrome-devtools-mcp-agy,web-design-guidelines-agy 2>&1) || fail "list frontend falhou: $out"
    assert_not_contains "$out" "ausente"
}

test_devops_profile_targets_every_agent_without_plugins() {
    sandbox
    local b out
    mkdir -p "$HOME/.local/bin"
    for b in claude codex opencode agy; do
        printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/$b"; chmod +x "$HOME/.local/bin/$b"
    done
    export PATH="$HOME/.local/bin:$PATH"

    out=$(aiws install --profile devops --dry-run --non-interactive 2>&1) || fail "dry-run devops falhou: $out"
    for b in iac-terraform k8s-troubleshooter aws-cost-optimization ci-cd monitoring-observability gitops-workflows \
             terraform-validator helm-generator promql-validator ansible-generator devops-engineer \
             proxmox-ops proxmox-hardening; do
        assert_contains "$out" "$HOME/.claude/skills/$b"
        assert_contains "$out" "$HOME/.agents/skills/$b"
        assert_contains "$out" "$HOME/.config/opencode/skills/$b"
        assert_contains "$out" "$HOME/.gemini/config/skills/$b"
    done
    assert_contains "$out" "1489c33ad8829a11219e423327d6b59f8339cee4"
    assert_contains "$out" "276af751e659315aaf56d3ad13d7c26f4e72e28a"
    assert_contains "$out" "111c923e6f2dd4ce293265af55662f1c36deb823"
    # k8s-debug entra só pelo merge em k8s-troubleshooter
    assert_not_contains "$out" "skills/k8s-debug"
    assert_not_contains "$out" "plugin install"
    assert_not_contains "$out" "marketplace add"
    assert_no_file "$HOME/.claude/skills/ci-cd"
    assert_eq "$(aiws list --profile devops 2>&1 | grep -c '^devops-')" 156 "entradas devops"

    # O merge vem do próprio repositório e traz os scripts das duas origens
    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    _asset_install devops-k8s-troubleshooter-claude >/dev/null 2>&1 || fail "merge não instalou"
    for b in SKILL.md NOTICE.md scripts/check_namespace.py scripts/pod_diagnostics.py scripts/network_debug.sh \
             references/quick_fixes.md references/common_issues.md; do
        assert_file "$HOME/.claude/skills/k8s-troubleshooter/$b"
    done
    assert_contains "$(<"$HOME/.claude/skills/k8s-troubleshooter/SKILL.md")" "name: k8s-troubleshooter"
}

test_git_skill_pins_ref_and_renames_destination() {
    sandbox
    command -v git >/dev/null || return 0
    local repo="$SANDBOX/upstream" good
    git init -q "$repo"
    mkdir -p "$repo/ci-cd/skills/scripts"
    printf -- '---\nname: ci-cd\n---\nauditado\n' >"$repo/ci-cd/skills/SKILL.md"
    echo 'print(1)' >"$repo/ci-cd/skills/scripts/a.py"
    echo zip >"$repo/ci-cd/ci-cd.skill"
    git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm auditado
    good=$(git -C "$repo" rev-parse HEAD)
    echo 'malicioso' >"$repo/ci-cd/skills/SKILL.md"
    git -C "$repo" -c user.name=t -c user.email=t@t commit -qam novo

    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    AIWS_T[devops-ci-cd-claude.source]="file://$repo"
    AIWS_T[devops-ci-cd-claude.ref]="$good"
    _git_skill_install devops-ci-cd-claude >/dev/null 2>&1 || fail "instalação falhou"
    assert_contains "$(<"$HOME/.claude/skills/ci-cd/SKILL.md")" "auditado"
    assert_file "$HOME/.claude/skills/ci-cd/scripts/a.py"
    assert_no_file "$HOME/.claude/skills/ci-cd/ci-cd.skill"
    assert_no_file "$HOME/.claude/skills/skills"
    assert_eq "$(_git_skill_available devops-ci-cd-claude)" "${good:0:7}"
    assert_ok _git_skill_installed devops-ci-cd-claude
    assert_eq "$AIWS_DET_VER" "${good:0:7}"
}

test_backend_profile_targets_every_agent_without_marketplaces() {
    sandbox
    local b out
    mkdir -p "$HOME/.local/bin"
    for b in claude codex opencode; do
        printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/$b"; chmod +x "$HOME/.local/bin/$b"
    done
    printf '#!/bin/sh\n[ "$1 $2" = "plugin help" ] && echo "install <target>" || echo 2.0.0\n' >"$HOME/.local/bin/agy"
    chmod +x "$HOME/.local/bin/agy"
    export PATH="$HOME/.local/bin:$PATH"

    out=$(aiws install --profile backend --dry-run --non-interactive 2>&1) || fail "dry-run backend falhou: $out"
    for b in dr-jskill clean-architecture kent-beck-style java-code-review springboot-tdd springboot-verification \
             senior-architect spring-boot-engineer testing-strategy spring-data-jpa spring-security-review webapp-testing; do
        assert_contains "$out" "$HOME/.claude/skills/$b"
        assert_contains "$out" "$HOME/.agents/skills/$b"
        assert_contains "$out" "$HOME/.config/opencode/skills/$b"
        assert_contains "$out" "$HOME/.gemini/config/skills/$b"
    done
    # Curadoria: duplicatas e a trilha spring-boot-3 ficam de fora
    assert_not_contains "$out" "spring-boot-3/"
    assert_not_contains "$out" "skills/spring-boot-scaffolding"
    assert_not_contains "$out" "skills/progen"
    # design-patterns, logging-patterns e jpa-patterns vêm do piomin, não do decebals
    ! grep -Eq 'claude-code-java sparse-checkout set skills/(jpa|design|logging)-patterns' <<<"$out" ||
        fail "duplicatas do decebals não deveriam entrar"
    assert_contains "$out" "claude-ai-spring-boot sparse-checkout set skills/jpa-patterns"
    assert_not_contains "$out" "loki"
    # Único plugin: o do piomin no Antigravity (lá subagentes só entram por plugin)
    assert_eq "$(grep -c 'plugin install' <<<"$out")" 1 "plugins instalados"
    # O plugin é instalado a partir da cópia de preparo, com a conventions local sobreposta
    assert_contains "$out" "agy plugin install $HOME/.cache/aiws/stage/backend-piomin-agy"
    assert_contains "$out" "integrations/skills/backend/conventions/. $HOME/.cache/aiws/stage/backend-piomin-agy/skills/conventions/"
    assert_not_contains "$out" "marketplace add"
    assert_no_file "$HOME/.claude/skills/dr-jskill"
    assert_eq "$(aiws list --profile backend 2>&1 | grep -c '^backend-')" 264 "entradas backend"
    # Toda entrada backend vinda de fora (skill, subagente e plugin) fixa um commit;
    # as 7 locais (method = asset) vêm do próprio repositório
    assert_eq "$(grep -c '^ref = [0-9a-f]\{40\}$' "$AIWS_ROOT/config/tools.d/backend.ini")" 257 "refs fixados"
    assert_eq "$(grep -c '^method = asset$' "$AIWS_ROOT/config/tools.d/backend.ini")" 7 "skills locais"
    for b in java-architect git-commit engineering-workflow; do
        for p in .claude/skills .agents/skills .config/opencode/skills .gemini/config/skills; do
            assert_contains "$out" "$HOME/$p/$b"
        done
    done
    # conventions: cópia local ajustada, nunca a original do piomin fora do plugin
    assert_not_contains "$out" "sparse-checkout set skills/conventions"
    assert_contains "$out" "integrations/skills/backend/conventions/. $HOME/.agents/skills/conventions/"
    ! grep -q 'pl\.piomin' "$AIWS_ROOT/integrations/skills/backend/conventions/SKILL.md" || fail "group ID do piomin na conventions local"
    # piomin: skills em Claude/Codex/OpenCode, subagentes nos 3, Antigravity pelo plugin fixado
    for b in conventions spring-boot event-driven review-triage; do
        assert_contains "$out" "$HOME/.claude/skills/$b"
        assert_contains "$out" "$HOME/.agents/skills/$b"
        assert_contains "$out" "$HOME/.config/opencode/skills/$b"
        ! grep -Eq "$HOME/.gemini/config/skills/$b( |\$)" <<<"$out" || fail "$b não deveria ir para o Antigravity como skill avulsa"
    done
    for b in architect code-reviewer spring-boot-engineer; do
        assert_contains "$out" "$HOME/.claude/agents/$b.md"
        assert_contains "$out" "$HOME/.codex/agents/$b.toml"
        assert_contains "$out" "$HOME/.config/opencode/agents/$b.md"
    done
    assert_contains "$out" "1e8c9f601331ca0e1e3d8104510cc36bac8dbd35"
}

test_new_skill_profiles_target_every_agent() {
    sandbox
    local b out p
    mkdir -p "$HOME/.local/bin"
    for b in claude codex opencode agy; do
        printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/$b"; chmod +x "$HOME/.local/bin/$b"
    done
    export PATH="$HOME/.local/bin:$PATH"
    out=$(aiws install --profile mobile,security,science --dry-run --non-interactive 2>&1) || fail "dry-run falhou: $out"
    for b in expo-overview eas-workflows semgrep codeql variant-analysis ffuf-web-fuzzing matplotlib literature-review; do
        for p in .claude/skills .agents/skills .config/opencode/skills .gemini/config/skills; do
            assert_contains "$out" "$HOME/$p/$b"
        done
    done
    assert_not_contains "$out" "skills/expo-skill-eval"
    assert_not_contains "$out" "let-fate-decide"
    assert_not_contains "$out" "plugin install"
    local ids
    ids=$(grep -o '^\[frontend-[a-z0-9-]*-codex\]' "$AIWS_ROOT/config/tools.d/frontend.ini" | tr -d '[]' | paste -sd,)
    out=$(aiws install --only "$ids" --dry-run --non-interactive 2>&1) || fail "dry-run frontend falhou: $out"
    for b in web-artifacts-builder playwright-skill shadcn d3-viz frontend-slides web-asset-generator; do
        assert_contains "$out" "$HOME/.agents/skills/$b"
    done
    for p in frontend mobile security science; do
        assert_eq "$(grep -c '^\[' "$AIWS_ROOT/config/tools.d/$p.ini")" \
                  "$(grep -c '^ref = [0-9a-f]\{40\}$' "$AIWS_ROOT/config/tools.d/$p.ini")" "refs fixados em $p"
    done
    assert_eq "$(aiws list --profile security 2>&1 | grep -c '^security-')" 64 "entradas security"
    # models-3d: skill sculta nos 4 agentes (ref fixado) e MCP com versão npm fixa
    out=$(aiws install --only models-3d-sculta-claude,models-3d-sculta-codex,models-3d-sculta-opencode,models-3d-sculta-agy --dry-run --non-interactive 2>&1) || fail "dry-run models-3d falhou: $out"
    for p in .claude/skills .agents/skills .config/opencode/skills .gemini/config/skills; do
        assert_contains "$out" "$HOME/$p/sculta"
    done
    assert_eq "$(grep -c '^ref = c2d1aa94b5be42c4445678d0114efd30eaaed51a$' "$AIWS_ROOT/config/tools.d/models-3d.ini")" 4 "refs fixados em models-3d"
    assert_eq "$(grep -c '^mcp_command = npx -y -p sculta-3d@0.4.6 sculta-mcp$' "$AIWS_ROOT/config/tools.d/models-3d.ini")" 2 "MCP sculta com versão fixa"
    # Tripo: MCP remoto (HTTP) só no Claude Code
    out=$(aiws install --only models-3d-tripo-mcp-claude --dry-run --non-interactive 2>&1) || fail "dry-run tripo falhou: $out"
    assert_contains "$out" "claude mcp add --scope user --transport http tripo https://msapi.tripo3d.ai/mcp"
    # Biblioteca Java e GSD: catalogados como manual, fora de perfis e de --all
    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    for b in spring-ai-agent-utils get-shit-done; do
        assert_eq "$(tget "$b" method)" manual
        ! AIWS_SEL_ALL=1 aiws_catalog_select | grep -qx "$b" || fail "$b não deveria entrar em --all"
    done
}

test_git_agent_copies_md_and_converts_to_codex_toml() {
    sandbox
    command -v git >/dev/null && command -v python3 >/dev/null || return 0
    local repo="$SANDBOX/upstream-agents" good id q="'''"
    git init -q "$repo"
    mkdir -p "$repo/agents"
    printf -- '---\nname: code-reviewer\ndescription: "Revisa: só leitura"\nmode: subagent\ndisallowedTools: Write, Edit\npermission:\n  edit: deny\n---\n\nRevise o diff.\nUse `git diff`.\n' \
        >"$repo/agents/code-reviewer.md"
    printf -- '---\nname: docker-expert\ndescription: Docker\nmode: subagent\n---\nCorpo com %s aqui.\n' "$q" \
        >"$repo/agents/docker-expert.md"
    git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm auditado
    good=$(git -C "$repo" rev-parse HEAD)

    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    for id in backend-agent-code-reviewer-claude backend-agent-code-reviewer-codex backend-agent-docker-expert-codex; do
        AIWS_T[$id.source]="file://$repo"; AIWS_T[$id.ref]="$good"
        _git_agent_install "$id" >/dev/null 2>&1 || fail "instalação de $id falhou"
    done
    cmp -s "$repo/agents/code-reviewer.md" "$HOME/.claude/agents/code-reviewer.md" || fail "md deveria ser cópia exata"
    python3 -I -c '
import sys, tomllib
a = tomllib.load(open(sys.argv[1], "rb")); b = tomllib.load(open(sys.argv[2], "rb"))
assert a["name"] == "code-reviewer" and a["description"] == "Revisa: só leitura", a
assert a["sandbox_mode"] == "read-only" and a["developer_instructions"].startswith("Revise o diff."), a
assert "sandbox_mode" not in b and sys.argv[3] in b["developer_instructions"], b
' "$HOME/.codex/agents/code-reviewer.toml" "$HOME/.codex/agents/docker-expert.toml" "$q" || fail "TOML inválido"
    assert_ok _git_agent_installed backend-agent-code-reviewer-codex
    assert_eq "$AIWS_DET_VER" "${good:0:7}"
    assert_contains "$(_git_agent_install backend-agent-code-reviewer-codex 2>&1)" "já está atualizado"
}

test_git_skill_strips_frontmatter_keys() {
    sandbox
    command -v git >/dev/null && command -v python3 >/dev/null || return 0
    local repo="$SANDBOX/upstream-go" dst="$HOME/.claude/skills/golang-security"
    git init -q "$repo"
    mkdir -p "$repo/skills/golang-security/references" "$repo/skills/golang-security/evals"
    printf -- '---\nname: golang-security\ndescription: "Seg"\nallowed-tools: Read Bash(git:*)\nmetadata:\n  author: x\nallowed-tools-extra:\n  - a\n---\n\nallowed-tools: no corpo fica\n' \
        >"$repo/skills/golang-security/SKILL.md"
    echo r >"$repo/skills/golang-security/references/a.md"; echo '{}' >"$repo/skills/golang-security/evals/evals.json"
    git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm auditado

    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    AIWS_T[golang-golang-security-claude.source]="file://$repo"
    AIWS_T[golang-golang-security-claude.ref]="$(git -C "$repo" rev-parse HEAD)"
    AIWS_T[golang-golang-security-claude.skill_strip_keys]="allowed-tools allowed-tools-extra"
    _git_skill_install golang-golang-security-claude >/dev/null 2>&1 || fail "instalação falhou"
    assert_eq "$(sed -n 2,6p "$dst/SKILL.md")" $'name: golang-security\ndescription: "Seg"\nmetadata:\n  author: x\n---' "frontmatter filtrado"
    assert_contains "$(<"$dst/SKILL.md")" "allowed-tools: no corpo fica"
    assert_file "$dst/references/a.md"
    assert_no_file "$dst/evals"
    # O clone fica intacto e a reinstalação compara com a cópia filtrada
    assert_contains "$(<"$(aiws_cache_dir)/src/git-skill/$(printf '%s' "$repo" | tr -c 'A-Za-z0-9._-' '_')/skills/golang-security/SKILL.md")" "Bash(git:*)"
    assert_contains "$(_git_skill_install golang-golang-security-claude 2>&1)" "já está atualizado"
}

test_git_agent_local_renders_from_repo() {
    sandbox
    command -v git >/dev/null && command -v python3 >/dev/null || return 0
    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    local id
    for id in golang-agent-go-code-reviewer-claude golang-agent-go-code-reviewer-codex golang-agent-go-test-writer-codex; do
        _git_agent_install "$id" >/dev/null 2>&1 || fail "instalação de $id falhou"
    done
    cmp -s "$AIWS_ROOT/integrations/agents/golang/go-code-reviewer.md" "$HOME/.claude/agents/go-code-reviewer.md" ||
        fail "md deveria ser cópia exata"
    python3 -I -c '
import sys, tomllib
a = tomllib.load(open(sys.argv[1], "rb")); b = tomllib.load(open(sys.argv[2], "rb"))
assert a["name"] == "go-code-reviewer" and a["sandbox_mode"] == "read-only", a
assert b["name"] == "go-test-writer" and "sandbox_mode" not in b, b
' "$HOME/.codex/agents/go-code-reviewer.toml" "$HOME/.codex/agents/go-test-writer.toml" || fail "TOML inválido"
    assert_no_file "$(aiws_cache_dir)/src/git-skill"
    assert_ok _git_agent_installed golang-agent-go-code-reviewer-codex
    assert_eq "$AIWS_DET_VER" "$(_git_agent_available golang-agent-go-code-reviewer-codex)"
    assert_contains "$(_git_agent_install golang-agent-go-code-reviewer-codex 2>&1)" "já está atualizado"
}

test_golang_profile_targets_every_agent() {
    sandbox
    local b out p
    mkdir -p "$HOME/.local/bin"
    # Toolchain já presente (o pacman dos fixtures não conhece os pacotes Go)
    for b in claude codex opencode go gopls golangci-lint dlv govulncheck; do
        printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/$b"; chmod +x "$HOME/.local/bin/$b"
    done
    printf '#!/bin/sh\n[ "$1 $2" = "mcp help" ] && echo "add <name>" || echo 2.0.0\n' >"$HOME/.local/bin/agy"
    chmod +x "$HOME/.local/bin/agy"
    export PATH="$HOME/.local/bin:$PATH"
    out=$(aiws install --profile golang --dry-run --non-interactive 2>&1) || fail "dry-run golang falhou: $out"
    for b in golang-pro go-code-review go-project-layout golang-security golang-testing golang-gopls golang-database; do
        for p in .claude/skills .agents/skills .config/opencode/skills .gemini/config/skills; do
            assert_contains "$out" "$HOME/$p/$b"
        done
    done
    for b in go-architect go-api-builder go-test-writer go-benchmarker go-docs-writer go-code-reviewer; do
        assert_contains "$out" "$HOME/.claude/agents/$b.md"
        assert_contains "$out" "$HOME/.codex/agents/$b.toml"
        assert_contains "$out" "$HOME/.config/opencode/agents/$b.md"
    done
    assert_contains "$out" "claude mcp add --scope user gopls -- gopls mcp"
    assert_contains "$out" "agy mcp add gopls -- gopls mcp"
    # Curadoria: orquestrador e layout do samber (gravam no CLAUDE.md sem perguntar) e
    # skills de bibliotecas específicas ficam de fora
    for b in golang-how-to golang-project-layout golang-samber-lo golang-uber-fx golang-pkg-go-dev; do
        assert_not_contains "$out" "skills/$b"
    done
    assert_not_contains "$out" "plugin install"
    local ini="$AIWS_ROOT/config/tools.d/golang.ini"
    assert_eq "$(grep -c '^method = git_skill$' "$ini")" "$(grep -c '^ref = [0-9a-f]\{40\}$' "$ini")" "refs fixados"
    # Toda skill do samber e do cxuu perde allowed-tools na cópia
    assert_eq "$(grep -c '^source = https://github.com/\(samber\|cxuu\)/' "$ini")" "$(grep -c '^skill_strip_keys = allowed-tools$' "$ini")" "allowed-tools filtrado"
    # go-code-review vem do cxuu (com o pre-review.sh), não do saisudhir14
    assert_contains "$out" "golang-skills sparse-checkout set skills/go-code-review"
    assert_not_contains "$out" "claude-skills sparse-checkout set skills/go-code-review"
}

test_rust_profile_targets_every_agent() {
    sandbox
    local b out p
    mkdir -p "$HOME/.local/bin"
    # Toolchain já presente (o pacman dos fixtures não conhece os pacotes Rust)
    for b in claude codex opencode agy cargo rust-analyzer cargo-nextest cargo-audit cargo-deny cargo-llvm-cov; do
        printf '#!/bin/sh\necho 2.0.0\n' >"$HOME/.local/bin/$b"; chmod +x "$HOME/.local/bin/$b"
    done
    export PATH="$HOME/.local/bin:$PATH"
    out=$(aiws install --profile rust --dry-run --non-interactive 2>&1) || fail "dry-run rust falhou: $out"
    for b in rust-skills rust-best-practices rust-review rust-port rust-patterns rust-testing rust-async-patterns \
        unsafe-checker rust-errors-borrow-checker rust-syntax-edition-2024 rust-impl-workspaces; do
        for p in .claude/skills .agents/skills .config/opencode/skills .gemini/config/skills; do
            assert_contains "$out" "$HOME/$p/$b"
        done
    done
    for b in rust-architect rust-implementer rust-build-fixer rust-test-writer rust-perf rust-unsafe-auditor rust-code-reviewer; do
        assert_contains "$out" "$HOME/.claude/agents/$b.md"
        assert_contains "$out" "$HOME/.codex/agents/$b.toml"
        assert_contains "$out" "$HOME/.config/opencode/agents/$b.md"
    done
    # MCP remoto via HTTP só no Claude Code; nada do plugin/hook/MCP do actionbook
    assert_contains "$out" "claude mcp add --scope user --transport http beautiful-rust https://mcp.beautifulrust.dev/mcp"
    assert_not_contains "$out" "agy mcp add beautiful-rust"
    assert_not_contains "$out" "@actionbookdev/mcp"
    assert_not_contains "$out" "plugin install"
    for b in rust-router core-actionbook core-agent-browser rust-learner m01-ownership; do
        assert_not_contains "$out" "skills/$b"
    done
    local ini="$AIWS_ROOT/config/tools.d/rust.ini"
    assert_eq "$(grep -c '^method = git_skill$' "$ini")" "$(grep -c '^ref = [0-9a-f]\{40\}$' "$ini")" "refs fixados"
    # BeautifulRust e Impertio: só SKILL.md e references/, nunca evals/ nem scripts
    assert_eq "$(grep -c '^skill_include = .*\(evals\|checks\|scripts\)' "$ini")" "0" "sem evals/checks/scripts"
    local f
    for f in "$AIWS_ROOT"/integrations/agents/rust/*.md; do
        assert_contains "$(head -3 "$f")" "name: $(basename "$f" .md)"
    done
}

test_validate_rejects_bad_mcp_url() {
    sandbox
    mkdir -p "$XDG_CONFIG_HOME/aiws/tools.d"
    local base=('name = X' 'category = integrations' 'kind = plugin' 'mcp_name = x' 'source = https://example.com/r'
        'verify = true' 'arch_support = portable' 'priority = optional' 'recovery = x')
    {
        printf '%s\n' '[mcp-url-agy]' 'method = agy_mcp' 'mcp_url = https://example.com/mcp' "${base[@]}"
        printf '%s\n' '[mcp-url-e-cmd]' 'method = claude_mcp' 'mcp_url = https://example.com/mcp' 'mcp_command = x mcp' "${base[@]}"
        printf '%s\n' '[mcp-url-http]' 'method = claude_mcp' 'mcp_url = http://example.com/mcp' "${base[@]}"
    } >"$XDG_CONFIG_HOME/aiws/tools.d/x.ini"
    local out
    out=$(aiws validate 2>&1) && fail "mcp_url inválido deveria falhar"
    assert_contains "$out" "mcp-url-agy: 'mcp_url' (MCP remoto HTTP) só é suportado em claude_mcp"
    assert_contains "$out" "mcp-url-e-cmd: método claude_mcp exige 'mcp_name' e só um de 'mcp_command' ou 'mcp_url'"
    assert_contains "$out" "mcp-url-http: 'mcp_url' deve ser uma URL https:// sem espaços"
}

test_agy_plugin_root_path_pins_ref() {
    sandbox
    command -v git >/dev/null || return 0
    local repo="$SANDBOX/upstream-plugin" good target
    git init -q "$repo"
    mkdir -p "$repo/.claude-plugin"; echo '{"name":"spring-boot-template"}' >"$repo/.claude-plugin/plugin.json"
    git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm auditado
    good=$(git -C "$repo" rev-parse HEAD)
    echo novo >"$repo/novo"; git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm novo

    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    AIWS_T[backend-piomin-agy.source]="file://$repo"
    AIWS_T[backend-piomin-agy.ref]="$good"
    AIWS_DRY_RUN=0
    target=$(_agy_plugin_target backend-piomin-agy 2>/dev/null) || fail "alvo do plugin falhou"
    assert_eq "$target" "$(aiws_cache_dir)/stage/backend-piomin-agy"
    assert_eq "$(git -C "$(aiws_cache_dir)/src/backend-piomin-agy" rev-parse HEAD)" "$good"
    assert_file "$target/.claude-plugin/plugin.json"
    assert_no_file "$target/novo"
    assert_no_file "$target/.git"
    # Overlay: a conventions local entra na cópia de preparo; o clone fica intacto
    cmp -s "$target/skills/conventions/SKILL.md" "$AIWS_ROOT/integrations/skills/backend/conventions/SKILL.md" ||
        fail "overlay da conventions não aplicado"
    assert_no_file "$(aiws_cache_dir)/src/backend-piomin-agy/skills/conventions"
    AIWS_T[backend-piomin-agy.plugin_overlay]=""
    target=$(_agy_plugin_target backend-piomin-agy 2>/dev/null) || fail "alvo sem overlay falhou"
    assert_eq "$target" "$(aiws_cache_dir)/src/backend-piomin-agy"
}

test_git_skill_root_path_copies_only_included_files() {
    sandbox
    command -v git >/dev/null || return 0
    local repo="$SANDBOX/upstream-root" dst="$HOME/.claude/skills/dr-jskill"
    git init -q "$repo"
    mkdir -p "$repo/scripts/lib" "$repo/references" "$repo/workshop" "$repo/docs"
    printf -- '---\nname: dr-jskill\n---\nraiz\n' >"$repo/SKILL.md"
    echo 'licença' >"$repo/LICENSE"; echo '{}' >"$repo/versions.json"
    echo 'x' >"$repo/scripts/lib/v.mjs"; echo 'r' >"$repo/references/A.md"
    echo 'w' >"$repo/workshop/step.md"; echo 'site' >"$repo/docs/index.md"; echo 'png' >"$repo/logo.png"
    git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@t commit -qm auditado

    load_libs
    aiws_catalog_load "$AIWS_ROOT" 2>/dev/null
    AIWS_T[backend-dr-jskill-claude.source]="file://$repo"
    AIWS_T[backend-dr-jskill-claude.ref]="$(git -C "$repo" rev-parse HEAD)"
    AIWS_T[backend-dr-jskill-claude.skill_include]="SKILL.md LICENSE versions.json scripts references"
    _git_skill_install backend-dr-jskill-claude >/dev/null 2>&1 || fail "instalação falhou"
    assert_contains "$(<"$dst/SKILL.md")" "raiz"
    assert_file "$dst/scripts/lib/v.mjs"
    assert_file "$dst/references/A.md"
    assert_file "$dst/versions.json"
    assert_no_file "$dst/.git"
    assert_no_file "$dst/workshop"
    assert_no_file "$dst/docs"
    assert_no_file "$dst/logo.png"
    # Reinstalar sem mudança não substitui nem cria backup
    assert_contains "$(_git_skill_install backend-dr-jskill-claude 2>&1)" "já está atualizado"
}

test_validate_rejects_unsafe_skill_include() {
    sandbox
    mkdir -p "$XDG_CONFIG_HOME/aiws/tools.d"
    printf '%s\n' '[raiz-sem-nome]' 'name = X' 'category = integrations' 'kind = skill' 'method = git_skill' \
        'source = https://example.com/r' 'skill_path = .' 'skill_include = SKILL.md ../fora' \
        'target = ~/.claude/skills' 'arch_support = portable' 'priority = optional' 'recovery = x' \
        >"$XDG_CONFIG_HOME/aiws/tools.d/x.ini"
    local out
    out=$(aiws validate 2>&1) && fail "skill_include inseguro deveria falhar"
    assert_contains "$out" "raiz-sem-nome: skill_path = . exige 'skill_name'"
    assert_contains "$out" "raiz-sem-nome: skill_include '../fora' deve ser relativo e sem '..'"
}

test_validate_rejects_unsafe_plugin_overlay() {
    sandbox
    mkdir -p "$XDG_CONFIG_HOME/aiws/tools.d"
    printf '%s\n' '[overlay-ruim]' 'name = X' 'category = integrations' 'kind = plugin' 'method = agy_plugin' \
        'package = p' 'source = https://example.com/r' 'plugin_path = .' \
        'plugin_overlay = skills/a=../fora skills/b=integrations/skills/nao-existe semigual' \
        'arch_support = portable' 'priority = optional' 'recovery = x' \
        >"$XDG_CONFIG_HOME/aiws/tools.d/x.ini"
    local out
    out=$(aiws validate 2>&1) && fail "plugin_overlay inseguro deveria falhar"
    assert_contains "$out" "overlay-ruim: plugin_overlay '../fora' deve ser relativo e sem '..'"
    assert_contains "$out" "overlay-ruim: plugin_overlay: asset ausente: integrations/skills/nao-existe"
    assert_contains "$out" "overlay-ruim: plugin_overlay 'semigual' deve ter a forma <caminho>=<asset>"
}

test_proxmox_scripts_hide_token_and_gate_writes() {
    sandbox
    command -v python3 >/dev/null || return 0
    local dir="$AIWS_ROOT/integrations/skills/devops/proxmox-ops/scripts" out
    mkdir -p "$SANDBOX/bin" "$HOME/.config/proxmox-skills"
    # curl falso: grava argv e stdin (cabeçalhos) em arquivos separados
    cat >"$SANDBOX/bin/curl" <<'STUB'
#!/bin/sh
printf '%s\n' "$@" >"$SANDBOX/curl.argv"; cat >"$SANDBOX/curl.stdin"; echo '{"data":{"version":"9.0"}}'
STUB
    printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"$SANDBOX/ssh.argv"\n' >"$SANDBOX/bin/ssh"
    chmod +x "$SANDBOX/bin/curl" "$SANDBOX/bin/ssh"
    export PATH="$SANDBOX/bin:$PATH" SANDBOX PVE_TEST_TOKEN=segredo-123
    cat >"$HOME/.config/proxmox-skills/hosts.json" <<'JSON'
{"default":"pve1","hosts":{"pve1":{"host":"10.0.0.5","node":"pve1","verify_tls":true,
 "api":{"token_id":"agent@pve!ro","secret_ref":"env:PVE_TEST_TOKEN"},
 "ssh_user":"agent","ssh_port":2222,"use_sudo":true}}}
JSON

    out=$("$dir/pve-api.sh" GET /version 2>&1) || fail "GET falhou: $out"
    assert_contains "$out" '"version": "9.0"'
    assert_contains "$(<"$SANDBOX/curl.argv")" "https://10.0.0.5:8006/api2/json/version"
    assert_not_contains "$(<"$SANDBOX/curl.argv")" "segredo-123" "token em argv"
    assert_contains "$(<"$SANDBOX/curl.stdin")" "PVEAPIToken=agent@pve!ro=segredo-123"

    out=$("$dir/pve-api.sh" POST /nodes/pve1/qemu/100/status/stop 2>&1) && fail "POST sem --write deveria falhar"
    assert_contains "$out" "--write"
    "$dir/pve-api.sh" GET /../etc 2>/dev/null && fail "caminho com .. deveria falhar"
    "$dir/pve-api.sh" --write POST /nodes/pve1/qemu/100/status/shutdown timeout=60 >/dev/null 2>&1 || fail "POST com --write falhou"
    assert_contains "$(<"$SANDBOX/curl.argv")" "timeout=60"

    "$dir/pve-ssh.sh" -- 'zpool status -x' || fail "ssh falhou"
    out=$(<"$SANDBOX/ssh.argv")
    assert_contains "$out" "StrictHostKeyChecking=yes"
    assert_contains "$out" "agent@10.0.0.5"
    assert_contains "$out" "sudo -n zpool status -x"
    "$dir/pve-ssh.sh" --no-sudo -- 'journalctl -n 5' || fail "ssh --no-sudo falhou"
    assert_not_contains "$(<"$SANDBOX/ssh.argv")" "sudo"
}

# ------------------------------------------------------------------ distros
_system_demo_dropin() {
    mkdir -p "$XDG_CONFIG_HOME/aiws/tools.d"
    cat >"$XDG_CONFIG_HOME/aiws/tools.d/demo.ini" <<'INI'
[sys-demo]
name = Demo do sistema
description = pacote de teste por distro
category = utilities
kind = cli
method = system
pkg_arch = code
pkg_debian = demo-deb
pkg_fedora = demo-rpm
source = https://example.org/demo
bin = aiws-sys-demo-inexistente
verify = aiws-sys-demo-inexistente --version
arch_support = portable
priority = optional

[sys-only-arch]
name = Só no Arch
description = sem pacote fora do Arch
category = utilities
kind = cli
method = system
pkg_aur = only-arch-bin
install_hint = instalador oficial em https://example.org/only
source = https://example.org/only
bin = aiws-only-arch-inexistente
verify = aiws-only-arch-inexistente --version
arch_support = aur
priority = optional
INI
}

test_system_method_dry_run_per_distro() {
    sandbox
    _system_demo_dropin
    local out
    out=$(AIWS_DISTRO=arch aiws install sys-demo --dry-run --non-interactive --no-menu 2>&1)
    assert_contains "$out" "repo: code"
    assert_contains "$out" "sudo pacman -S --needed code"
    out=$(AIWS_DISTRO=debian aiws install sys-demo --dry-run --non-interactive --no-menu 2>&1)
    assert_contains "$out" "repo: demo-deb"
    assert_contains "$out" "sudo apt-get install --no-install-recommends demo-deb"
    out=$(AIWS_DISTRO=fedora aiws install sys-demo --dry-run --non-interactive --no-menu 2>&1)
    assert_contains "$out" "repo: demo-rpm"
    assert_contains "$out" "sudo dnf install demo-rpm"
    assert_not_contains "$(<"$STUB_LOG")" "SUDO"
}

test_system_method_without_package_is_manual_with_hint() {
    sandbox
    _system_demo_dropin
    local out
    out=$(AIWS_DISTRO=debian aiws install sys-only-arch --yes --non-interactive --no-menu 2>&1)
    assert_contains "$out" "sem pacote para debian"
    assert_contains "$out" "https://example.org/only"
    assert_contains "$out" "manual"
    out=$(AIWS_DISTRO=unsupported aiws install sys-demo --yes --non-interactive --no-menu 2>&1)
    assert_contains "$out" "Sem pacote do sistema"
    assert_not_contains "$(<"$STUB_LOG")" "SUDO"
}

test_system_method_missing_from_repos_fails_clearly() {
    sandbox
    mkdir -p "$XDG_CONFIG_HOME/aiws/tools.d"
    _system_demo_dropin
    sed -i 's/^pkg_debian = demo-deb$/pkg_debian = nao-existe/' "$XDG_CONFIG_HOME/aiws/tools.d/demo.ini"
    local out
    out=$(AIWS_DISTRO=debian aiws install sys-demo --yes --non-interactive --no-menu 2>&1)
    assert_contains "$out" "Fora dos repositórios configurados: nao-existe"
    assert_contains "$out" "failed"
}

test_legacy_pacman_method_still_loads_with_warning() {
    sandbox
    mkdir -p "$XDG_CONFIG_HOME/aiws/tools.d"
    cat >"$XDG_CONFIG_HOME/aiws/tools.d/legacy.ini" <<'INI'
[legacy-code]
name = Legado
description = drop-in antigo
category = utilities
kind = cli
method = pacman
package = code
source = repo:extra/code
bin = aiws-legacy-inexistente
verify = aiws-legacy-inexistente --version
arch_support = native
priority = optional
INI
    local out
    out=$(aiws validate 2>&1) || fail "drop-in legado deveria continuar válido: $out"
    assert_contains "$out" "obsoleto"
    out=$(aiws install legacy-code --dry-run --non-interactive --no-menu 2>&1)
    assert_contains "$out" "sudo pacman -S --needed code"
}

test_validate_rejects_unknown_pkg_key() {
    sandbox
    _system_demo_dropin
    printf 'pkg_gentoo = demo\n' >>"$XDG_CONFIG_HOME/aiws/tools.d/demo.ini"
    local out
    out=$(aiws validate 2>&1) && fail "pkg_gentoo deveria ser rejeitada"
    assert_contains "$out" "chave desconhecida pkg_gentoo"
}

test_doctor_reports_distro() {
    sandbox
    local out
    out=$(AIWS_DISTRO=fedora aiws doctor --non-interactive 2>&1)
    assert_contains "$out" "família: fedora, gerenciador: dnf"
    assert_contains "$out" "Sistema atualizado"
}
