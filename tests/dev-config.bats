#!/usr/bin/env bats
# Unit tests for src/scripts/config/dev.sh: dotfiles.sh ordering, git config
# branching on core.hooksPath and ~/.gitconfig (via a stateful git stub), and
# failure logging. Each @test runs in its own subshell, so per-test variable
# changes are intentional.
# shellcheck disable=SC2030,SC2031

setup() {
    load helpers/setup
    common_setup

    # Sandbox project tree with the real utils.sh and dev.sh, and a recording
    # fixture in place of the dotfiles.sh child script.
    FIXTURE_SCRIPTS_DIR="$SANDBOX/project/src/scripts"
    FIXTURE_ERROR_LOG="$SANDBOX/project/setup_errors.log"
    export FIXTURE_SCRIPTS_DIR FIXTURE_ERROR_LOG
    mkdir -p "$FIXTURE_SCRIPTS_DIR/config"
    cp "$REAL_SCRIPTS_DIR/utils.sh" "$FIXTURE_SCRIPTS_DIR/utils.sh"
    cp "$REAL_SCRIPTS_DIR/config/dev.sh" "$FIXTURE_SCRIPTS_DIR/config/dev.sh"
    cp "$TESTS_DIR/fixtures/child-script.sh" \
        "$FIXTURE_SCRIPTS_DIR/config/dotfiles.sh"

    # The stateful git stub needs its config state inside the sandbox.
    export GIT_STUB_STATE="$SANDBOX/git-config.state"
}

teardown() {
    common_teardown
}

# Source dev.sh in a child shell, pretend to be macOS, and call main "$@".
dev_main() {
    bash -c 'source "$1"; shift; OSTYPE="darwin23"; main "$@"' \
        _ "$FIXTURE_SCRIPTS_DIR/config/dev.sh" "$@"
}

@test "sourcing dev.sh defines main without running anything" {
    run bash -c 'source "$1"; type -t main' _ "$FIXTURE_SCRIPTS_DIR/config/dev.sh"
    assert_success
    assert_output "function"
    assert_file_not_exists "$CALL_LOG"
    assert_file_not_exists "$STUB_CALL_LOG"
}

@test "main runs dotfiles.sh first" {
    run dev_main
    assert_success
    run cat "$CALL_LOG"
    assert_line --index 0 config/dotfiles.sh
}

@test "main sets core.hooksPath when unset" {
    run dev_main
    assert_success
    assert_file_contains "$GIT_STUB_STATE" \
        "^core.hooksPath=$HOME/.config/githooks$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^git config --global core.hooksPath $HOME/.config/githooks$"
}

@test "main skips git identity when hooksPath and ~/.gitconfig exist" {
    touch "$HOME/.gitconfig"
    printf 'core.hooksPath=/custom\n' >"$GIT_STUB_STATE"

    run dev_main
    assert_success
    # The hooksPath probe still ran, but no `config --global` write did: the
    # stub state is unchanged and no identity key was added.
    assert_equal "$(grep -c '^git config --global' "$STUB_CALL_LOG")" 1
    assert_file_contains "$GIT_STUB_STATE" "^core.hooksPath=/custom$"
    assert_file_not_contains "$GIT_STUB_STATE" "user.email"
    # dotfiles.sh and colima start still ran (the colima stub fails, so its
    # run_safe failure is logged and the run continues).
    assert_file_contains "$CALL_LOG" "^config/dotfiles.sh$"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Command failed: colima start"
}

@test "MACOS_SETUP_CI=1 skips colima start" {
    # colima can never start its VM on a hosted runner; CI skips the step
    # outright instead of waiting minutes for the tolerated failure.
    run bash -c 'export MACOS_SETUP_CI=1; source "$1"; shift; OSTYPE="darwin23"; main "$@"' \
        _ "$FIXTURE_SCRIPTS_DIR/config/dev.sh"
    assert_success

    # The rest of the script still ran.
    assert_file_contains "$CALL_LOG" "^config/dotfiles.sh$"
    assert_file_contains "$GIT_STUB_STATE" "^core.hooksPath="
    assert_file_not_contains "$STUB_CALL_LOG" "^colima start$"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "main writes the git identity into a fresh home" {
    run dev_main
    assert_success
    assert_file_contains "$GIT_STUB_STATE" '^credential.helper=store$'
    assert_file_contains "$GIT_STUB_STATE" '^http.postBuffer=157286400$'
    assert_file_contains "$GIT_STUB_STATE" '^pack.window=1$'
    assert_file_contains "$GIT_STUB_STATE" '^user.email=garret.patten@proton.me$'
    assert_file_contains "$GIT_STUB_STATE" '^user.name=Garret Patten$'
    assert_file_contains "$GIT_STUB_STATE" '^pull.rebase=false$'
    assert_file_contains "$GIT_STUB_STATE" '^init.defaultBranch=main$'
}

@test "a failing dotfiles.sh is logged and later steps still run" {
    export FIXTURE_FAIL="config/dotfiles.sh"
    run dev_main
    assert_success
    assert_file_contains "$FIXTURE_ERROR_LOG" "^fixture failure: config/dotfiles.sh$"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Failed to execute config/dotfiles.sh$"
    # The hooksPath logic still ran after the failure.
    assert_file_contains "$GIT_STUB_STATE" "^core.hooksPath="
}
