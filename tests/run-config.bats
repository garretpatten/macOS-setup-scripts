#!/usr/bin/env bats
# Unit tests for src/scripts/run-config.sh, run against a sandbox
# src/scripts fixture tree whose child scripts only record that they ran.
# Each @test runs in its own subshell, so per-test variable changes are intentional.
# shellcheck disable=SC2030,SC2031

setup() {
    load helpers/setup
    common_setup
    build_scripts_fixture

    # shellcheck source=../src/scripts/run-config.sh
    source "$FIXTURE_SCRIPTS_DIR/run-config.sh"
}

teardown() {
    common_teardown
}

@test "sourcing run-config.sh defines functions without running configs" {
    assert_equal "$(type -t main)" "function"
    assert_equal "$(type -t run_config)" "function"
    assert_file_not_exists "$CALL_LOG"
}

@test "sourced run-config.sh writes errors to the sandbox log" {
    assert_equal "$ERROR_LOG_FILE" "$FIXTURE_ERROR_LOG"
    assert_equal "$CDIR" "$FIXTURE_SCRIPTS_DIR/config"
}

@test "main runs the config steps in order" {
    OSTYPE="darwin23"
    run main
    assert_success

    run cat "$CALL_LOG"
    assert_output "$(printf '%s\n' \
        config/system-config.sh \
        config/organizeHome.sh \
        config/dev.sh \
        config/validate-config.sh \
        config/shell.sh \
        config/tmux-plugins.sh \
        config/completion.sh)"
    # 2>> creates the log, but nothing should be written to it.
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "config/shell.sh is run with zsh" {
    OSTYPE="darwin23"
    run main
    assert_success
    assert_file_contains "$STUB_CALL_LOG" "^zsh $FIXTURE_SCRIPTS_DIR/config/shell.sh$"
    assert_equal "$(grep -c '^zsh ' "$STUB_CALL_LOG")" 1
}

@test "main ensures the dotfiles clone before config steps" {
    OSTYPE="darwin23"
    run main
    assert_success
    assert_dir_exists "$HOME/Projects/dotfiles"
    assert_file_exists "$HOME/.dotfiles_path"
    assert_file_contains "$HOME/.dotfiles_path" "$HOME/Projects/dotfiles"
}

@test "a failed dotfiles clone is logged and the run continues" {
    OSTYPE="darwin23"
    export GIT_STUB_CLONE_FAIL=1
    run --separate-stderr main
    assert_success
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Failed to ensure the dotfiles clone at ~/Projects/dotfiles"
    run cat "$CALL_LOG"
    assert_line --index 0 config/system-config.sh
    assert_line --index 6 config/completion.sh
}

@test "main ignores unrelated arguments" {
    OSTYPE="darwin23"
    run main --verbose
    assert_success
    run cat "$CALL_LOG"
    assert_line --index 0 config/system-config.sh
}

@test "main refuses to run outside macOS" {
    OSTYPE="linux-gnu"
    run --separate-stderr main
    assert_failure 1
    assert_file_not_exists "$CALL_LOG"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Config scripts require macOS. Current OS: linux-gnu"
}

@test "run_config failure logs to the error log and the run continues" {
    OSTYPE="darwin23"
    export FIXTURE_FAIL="config/dev.sh"
    run --separate-stderr main
    assert_success

    # Child stderr and the log_error line both land in ERROR_LOG_FILE.
    assert_file_contains "$FIXTURE_ERROR_LOG" "^fixture failure: config/dev.sh$"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Failed to execute $FIXTURE_SCRIPTS_DIR/config/dev.sh$"
    assert_equal "$(grep -c 'Failed to execute' "$FIXTURE_ERROR_LOG")" 1

    # Later scripts still ran.
    run cat "$CALL_LOG"
    assert_line --index 3 config/validate-config.sh
    assert_line --index 6 config/completion.sh
}

@test "run_config on a missing script logs a failure" {
    run --separate-stderr run_config "$FIXTURE_SCRIPTS_DIR/config/nope.sh"
    assert_success
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Failed to execute $FIXTURE_SCRIPTS_DIR/config/nope.sh$"
}

@test "executing run-config.sh directly calls main with its arguments" {
    run --separate-stderr bash "$FIXTURE_SCRIPTS_DIR/run-config.sh"
    if [[ "$OSTYPE" == "darwin"* ]]; then
        assert_success
        run cat "$CALL_LOG"
        assert_line --index 0 config/system-config.sh
        assert_line config/completion.sh
    else
        assert_failure 1
        assert_file_contains "$FIXTURE_ERROR_LOG" "Config scripts require macOS"
    fi
}
