#!/usr/bin/env bats
# Unit tests for src/scripts/lib/projects.sh: system-scripts bootstrap and
# the clone-all delegation contract. The git stub stands in for real git (a
# local seed directory carries its files into the clone), so no network
# access is needed. Each @test runs in its own subshell, so per-test
# variable changes are intentional.
# shellcheck disable=SC2030,SC2031

setup() {
    load helpers/setup
    common_setup

    # shellcheck source=../src/scripts/lib/projects.sh
    source "$REAL_SCRIPTS_DIR/lib/projects.sh"

    MARKER="$SANDBOX/marker"
    export MARKER
}

teardown() {
    common_teardown
}

# seed_clone_all DIR = write a fake clone-all.sh that records the
# environment run_clone_all handed it, so tests assert the delegation
# contract without cloning anything.
seed_clone_all() {
    mkdir -p "$1/git-scripts"
    cat >"$1/git-scripts/clone-all.sh" <<'EOF'
#!/bin/bash
printf 'projects_dir=%s\nusername=%s\n' "$PROJECTS_DIR" "$GITHUB_USERNAME" >"$MARKER"
EOF
}

@test "ensure_system_scripts_clone clones a missing checkout from the canonical repo" {
    run --separate-stderr ensure_system_scripts_clone
    assert_success
    assert_dir_exists "$HOME/Projects/system-scripts"
    assert_file_contains "$STUB_CALL_LOG" \
        "git clone https://github.com/garretpatten/system-scripts.git $HOME/Projects/system-scripts"
}

@test "ensure_system_scripts_clone honors the SYSTEM_SCRIPTS_REPO override" {
    SYSTEM_SCRIPTS_REPO="$SANDBOX/seed-repo" run --separate-stderr ensure_system_scripts_clone
    assert_success
    assert_dir_exists "$HOME/Projects/system-scripts"
    assert_file_contains "$STUB_CALL_LOG" \
        "git clone $SANDBOX/seed-repo $HOME/Projects/system-scripts"
}

@test "ensure_system_scripts_clone skips an existing checkout" {
    mkdir -p "$HOME/Projects/system-scripts"
    printf 'keep\n' >"$HOME/Projects/system-scripts/local-only"
    # No git call happens, so create the stub log the assertion reads.
    touch "$STUB_CALL_LOG"

    run --separate-stderr ensure_system_scripts_clone
    assert_success
    assert_file_exists "$HOME/Projects/system-scripts/local-only"
    assert_file_not_contains "$STUB_CALL_LOG" "git clone"
}

@test "run_clone_all delegates to clone-all.sh with pinned env" {
    seed_clone_all "$HOME/Projects/system-scripts"

    run run_clone_all
    assert_success
    assert_equal "$(<"$MARKER")" "projects_dir=$HOME/Projects
username=garretpatten"
}

@test "run_clone_all honors an existing GITHUB_USERNAME" {
    seed_clone_all "$HOME/Projects/system-scripts"

    GITHUB_USERNAME=custom run run_clone_all
    assert_success
    assert_file_contains "$MARKER" "username=custom"
}

@test "run_clone_all honors the SYSTEM_SCRIPTS_HOME override" {
    seed_clone_all "$SANDBOX/custom-system-scripts"
    SYSTEM_SCRIPTS_HOME="$SANDBOX/custom-system-scripts" run run_clone_all
    assert_success
    assert_file_exists "$MARKER"
}

@test "run_clone_all fails when clone-all.sh is missing" {
    mkdir -p "$HOME/Projects/system-scripts"

    run --separate-stderr run_clone_all
    assert_failure
    assert_file_not_exists "$MARKER"
}

@test "run_clone_all fails when the bootstrap clone fails" {
    GIT_STUB_CLONE_FAIL=1 run --separate-stderr run_clone_all
    assert_failure
    assert_dir_not_exists "$HOME/Projects/system-scripts"
}
