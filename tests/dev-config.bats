#!/usr/bin/env bats
# Unit tests for src/scripts/config/dev.sh: dotfiles.sh ordering, git config
# branching on core.hooksPath plus the always-ensure identity writes (via a
# stateful git stub), the desktop-picture setter, and failure logging. Each
# @test runs in its own subshell, so per-test variable changes are
# intentional.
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

@test "main keeps an existing core.hooksPath" {
    printf 'core.hooksPath=/custom\n' >"$GIT_STUB_STATE"

    run dev_main
    assert_success
    # The valueless read probe ran, but the value was never overwritten.
    assert_file_contains "$STUB_CALL_LOG" "^git config --global core.hooksPath$"
    run cat "$STUB_CALL_LOG"
    refute_line --regexp "^git config --global core.hooksPath .*githooks$"
    assert_file_contains "$GIT_STUB_STATE" "^core.hooksPath=/custom$"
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
    assert_file_contains "$GIT_STUB_STATE" '^credential.helper=osxkeychain$'
    assert_file_contains "$GIT_STUB_STATE" '^http.postBuffer=157286400$'
    assert_file_contains "$GIT_STUB_STATE" '^pack.window=1$'
    assert_file_contains "$GIT_STUB_STATE" '^user.email=garret.patten@proton.me$'
    assert_file_contains "$GIT_STUB_STATE" '^user.name=Garret Patten$'
    assert_file_contains "$GIT_STUB_STATE" '^pull.rebase=false$'
    assert_file_contains "$GIT_STUB_STATE" '^init.defaultBranch=master$'
    assert_file_contains "$GIT_STUB_STATE" '^user.signingkey=64E5152761C10A3B$'
    assert_file_contains "$GIT_STUB_STATE" '^commit.gpgsign=true$'
    assert_file_contains "$GIT_STUB_STATE" \
        '^credential.https://github.com.useHttpPath=true$'
    # The empty-string reset stays first so it overrides the Keychain
    # helper for github.com only; the gh path is resolved at run time, so
    # accept any absolute or PATH-based gh.
    assert_file_contains "$GIT_STUB_STATE" \
        '^credential.https://github.com.helper=$'
    assert_file_contains "$GIT_STUB_STATE" \
        '^credential.https://github.com.helper=!.*gh auth git-credential$'
    assert_file_contains "$GIT_STUB_STATE" \
        '^credential.https://gist.github.com.helper=$'
    assert_file_contains "$GIT_STUB_STATE" \
        '^credential.https://gist.github.com.helper=!.*gh auth git-credential$'
    assert_file_contains "$GIT_STUB_STATE" \
        "^core.hooksPath=$HOME/.config/githooks$"
}

@test "main resolves the gh helper to the absolute gh path when present" {
    mkdir -p "$SANDBOX/bin"
    printf '#!/bin/bash\n' >"$SANDBOX/bin/gh"
    chmod +x "$SANDBOX/bin/gh"
    PATH="$SANDBOX/bin:$PATH" run dev_main
    assert_success
    assert_file_contains "$GIT_STUB_STATE" \
        "^credential.https://github.com.helper=!$SANDBOX/bin/gh auth git-credential$"
}

@test "main converges the identity on a machine with an existing ~/.gitconfig" {
    touch "$HOME/.gitconfig"
    run dev_main
    assert_success
    # Always-ensure: the parity keys are written even though ~/.gitconfig
    # already exists (the old write-only-if-missing anti-pattern).
    assert_file_contains "$GIT_STUB_STATE" '^init.defaultBranch=master$'
    assert_file_contains "$GIT_STUB_STATE" '^commit.gpgsign=true$'
}

@test "main sets the desktop picture when the wallpaper asset exists" {
    local wallpaper="$HOME/.local/share/backgrounds/2026-06-05-20-22-40-trees-and-greenery-forest.png"
    mkdir -p "$(dirname "$wallpaper")"
    : >"$wallpaper"

    run dev_main
    assert_success
    assert_file_contains "$STUB_CALL_LOG" \
        "osascript -e tell application .* set picture to .*2026-06-05-20-22-40-trees-and-greenery-forest.png\"$"
}

@test "main skips the desktop picture when the asset is missing or in CI" {
    run dev_main
    assert_success
    run cat "$STUB_CALL_LOG"
    refute_line --regexp 'osascript'

    local wallpaper="$HOME/.local/share/backgrounds/2026-06-05-20-22-40-trees-and-greenery-forest.png"
    mkdir -p "$(dirname "$wallpaper")"
    : >"$wallpaper"
    run bash -c 'export MACOS_SETUP_CI=1; source "$1"; shift; OSTYPE="darwin23"; main "$@"' \
        _ "$FIXTURE_SCRIPTS_DIR/config/dev.sh"
    assert_success
    run cat "$STUB_CALL_LOG"
    refute_line --regexp 'osascript'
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
