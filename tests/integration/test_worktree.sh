#!/usr/bin/env bash
# Skill git-worktree: scripts/worktree.sh (create/list/remove/status/hooks)

WT="$AIWS_ROOT/integrations/skills/git/git-worktree/scripts/worktree.sh"

# mk_repo: repositório com um commit, .env ignorado e .worktreeinclude
mk_repo() {
    sandbox
    export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
    REPO="$SANDBOX/repo"
    git init -q -b main "$REPO"
    printf '.env\nnode_modules/\n' >"$REPO/.gitignore"
    printf '.env\n' >"$REPO/.worktreeinclude"
    echo a >"$REPO/a.txt"
    git -C "$REPO" add -A && git -C "$REPO" commit -qm init
    echo SECRET=1 >"$REPO/.env"
    mkdir -p "$REPO/node_modules" && echo x >"$REPO/node_modules/x.js"
    cd "$REPO" || fail "cd"
}

test_worktree_create_copies_include_and_ignores_dir() {
    mk_repo
    local path
    path=$(bash "$WT" create feat-a 2>/dev/null) || fail "create falhou"
    assert_eq "$path" "$(cd "$REPO" && pwd -P)/.worktrees/feat-a" "caminho"
    assert_eq "$(git -C "$path" branch --show-current)" "feat/feat-a" "branch"
    assert_file "$path/.env"
    assert_no_file "$path/node_modules/x.js"
    assert_eq "$(git -C "$REPO" status --porcelain)" "" "checkout principal limpa"
}

test_worktree_status_detects_linked() {
    mk_repo
    local path
    assert_contains "$(bash "$WT" status)" "mode=main-checkout"
    path=$(bash "$WT" create b 2>/dev/null)
    assert_contains "$(cd "$path" && bash "$WT" status)" "mode=linked-worktree"
}

test_worktree_remove_refuses_dirty_then_force() {
    mk_repo
    local path rc
    path=$(bash "$WT" create c 2>/dev/null)
    echo novo >"$path/novo.txt"
    bash "$WT" remove c 2>/dev/null; rc=$?
    assert_eq "$rc" 3 "rc com trabalho pendente"
    assert_file "$path/novo.txt"
    bash "$WT" remove c --force --delete-branch 2>/dev/null || fail "remove --force falhou"
    assert_no_file "$path"
    assert_fail git -C "$REPO" show-ref --verify --quiet refs/heads/feat/c
}

test_worktree_remove_clean_keeps_unmerged_branch() {
    mk_repo
    local path
    path=$(bash "$WT" create d 2>/dev/null)
    echo d >"$path/d.txt" && git -C "$path" add d.txt && git -C "$path" commit -qm d
    bash "$WT" remove d 2>/dev/null || fail "remove limpo falhou"
    assert_no_file "$path"
    assert_ok git -C "$REPO" show-ref --verify --quiet refs/heads/feat/d
}

test_worktree_rejects_main_checkout_and_bad_dir() {
    mk_repo
    assert_fail bash "$WT" remove "$REPO" 2>/dev/null
    assert_fail bash "$WT" create x --dir ../fora 2>/dev/null
}

test_worktree_hooks_create_and_remove() {
    mk_repo
    command -v jq >/dev/null || command -v python3 >/dev/null || return 0
    local path
    path=$(printf '{"name":"h1","cwd":"%s"}' "$REPO" | bash "$WT" hook-create 2>/dev/null) || fail "hook-create falhou"
    assert_eq "$path" "$(cd "$REPO" && pwd -P)/.claude/worktrees/h1" "caminho do hook"
    assert_eq "$(git -C "$path" branch --show-current)" "feat/h1" "branch do hook"
    assert_file "$path/.env"
    echo sujo >"$path/s.txt"
    printf '{"worktree_path":"%s"}' "$path" | bash "$WT" hook-remove 2>/dev/null
    assert_file "$path/s.txt"
    rm "$path/s.txt"
    printf '{"worktree_path":"%s"}' "$path" | bash "$WT" hook-remove 2>/dev/null
    assert_no_file "$path"
}

# Sem achados HIGH. MEDIUM esperados: a skill documenta hooks e .worktreeinclude (.env).
test_worktree_skill_has_no_high_findings() {
    sandbox
    command -v python3 >/dev/null || return 0
    local rc
    python3 -I "$AIWS_ROOT/integrations/skills/security/skill-guard/scripts/skill_scan.py" \
        --allow "$AIWS_ROOT/config/skill-scan-allow.conf" \
        "$AIWS_ROOT/integrations/skills/git/git-worktree" >/dev/null; rc=$?
    ((rc <= 1)) || fail "scanner reprovou a skill (rc=$rc)"
}
