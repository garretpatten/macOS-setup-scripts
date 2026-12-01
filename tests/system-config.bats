#!/usr/bin/env bats
# Unit tests for src/scripts/config/system-config.sh, with a recording
# `defaults` stub and a pass-through `sudo` stub. Verifies the OS guard and
# that the defaults writes (including the sudo block) reach the stub while the
# error log stays clean. Each @test runs in its own subshell, so per-test
# variable changes are intentional.
# shellcheck disable=SC2030,SC2031

setup() {
    load helpers/setup
    common_setup

    # Sandbox project tree with the real utils.sh and system-config.sh.
    FIXTURE_SCRIPTS_DIR="$SANDBOX/project/src/scripts"
    FIXTURE_ERROR_LOG="$SANDBOX/project/setup_errors.log"
    export FIXTURE_SCRIPTS_DIR FIXTURE_ERROR_LOG
    mkdir -p "$FIXTURE_SCRIPTS_DIR/config"
    cp "$REAL_SCRIPTS_DIR/utils.sh" "$FIXTURE_SCRIPTS_DIR/utils.sh"
    cp "$REAL_SCRIPTS_DIR/config/system-config.sh" \
        "$FIXTURE_SCRIPTS_DIR/config/system-config.sh"

    # shellcheck source=../src/scripts/config/system-config.sh
    source "$FIXTURE_SCRIPTS_DIR/config/system-config.sh"
}

teardown() {
    common_teardown
}

@test "sourcing system-config.sh defines main without running defaults" {
    assert_equal "$(type -t main)" "function"
    assert_file_not_exists "$STUB_CALL_LOG"
}

@test "main refuses to run outside macOS" {
    OSTYPE="linux-gnu"
    run --separate-stderr main
    assert_failure 1
    assert_file_not_exists "$STUB_CALL_LOG"
    assert_file_contains "$FIXTURE_ERROR_LOG" "\[ERROR\] system-config.sh requires macOS"
}

@test "main writes defaults into every documented domain" {
    OSTYPE="darwin23"
    run main
    assert_success

    # A sample per section: appearance, trackpad, Finder, Dock, menu bar,
    # Night Shift.
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write NSGlobalDomain AppleInterfaceStyle -string Dark$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag -bool true$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write com.apple.finder AppleShowAllFiles -bool true$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write com.apple.dock autohide -bool true$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write com.apple.menuextra.clock DateFormat -string .*$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write com.apple.CoreBrightness CBBlueLightReductionScheduleType -int 2$"
}

@test "main redirects screenshots into the sandbox home" {
    OSTYPE="darwin23"
    run main
    assert_success
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write com.apple.screencapture location -string $HOME/Pictures/Screenshots$"
    assert_dir_exists "$HOME/Pictures/Screenshots"
}

@test "main reaches the root-level defaults through the sudo block" {
    OSTYPE="darwin23"
    run main
    assert_success
    # The sudo stub runs `env ... bash -c '...'` as the current user, whose
    # sourced utils.sh provides run_safe for the inner commands.
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write /Library/Preferences/com.apple.loginwindow GuestEnabled -bool false$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool true$"
    assert_file_contains "$STUB_CALL_LOG" "^pmset -a lidwake 1$"
    # Parity with ubuntu's idle-delay 0: the display never auto-sleeps.
    assert_file_contains "$STUB_CALL_LOG" "^pmset -a displaysleep 0$"
}

@test "main leaves only macOS-only binary failures in the error log" {
    OSTYPE="darwin23"
    run main
    assert_success
    # The sandbox host has no socketfilterproxy, so run_safe logs those; every
    # other command (all ~57 defaults writes, pmset) must have succeeded.
    run bash -c "grep '\[ERROR\]' '$FIXTURE_ERROR_LOG' \
        | grep -v -e socketfilterproxy || true"
    assert_output ""
}
