#!/usr/bin/env bats
# Unit tests for src/scripts/config/tmux-plugins.sh: the `set -g @plugin`
# parsing (single-quoted lines only, dedupe via clone-once) and the tpm
# bootstrap, with a recording git stub. Each @test runs in its own subshell,
# so per-test variable changes are intentional.
# shellcheck disable=SC2030,SC2031

setup() {
    load helpers/setup
    common_setup

    # Sandbox project tree with the real utils.sh and the real tmux-plugins.sh,
    # so log_error/run_safe and the script land in the sandbox error log.
    FIXTURE_SCRIPTS_DIR="$SANDBOX/project/src/scripts"
    FIXTURE_ERROR_LOG="$SANDBOX/project/setup_errors.log"
    export FIXTURE_SCRIPTS_DIR FIXTURE_ERROR_LOG
    mkdir -p "$FIXTURE_SCRIPTS_DIR/config"
    cp "$REAL_SCRIPTS_DIR/utils.sh" "$FIXTURE_SCRIPTS_DIR/utils.sh"
    cp "$REAL_SCRIPTS_DIR/config/tmux-plugins.sh" \
        "$FIXTURE_SCRIPTS_DIR/config/tmux-plugins.sh"

    # The script reads $HOME/.config/tmux/tmux.conf.
    TMUX_CONF="$HOME/.config/tmux/tmux.conf"
    TPM_DIR="$HOME/.tmux/plugins/tpm"
    mkdir -p "$HOME/.config/tmux"
}

teardown() {
    common_teardown
}

# Run the real script (its source guard dispatches to main).
run_tmux_plugins() {
    run --separate-stderr bash "$FIXTURE_SCRIPTS_DIR/config/tmux-plugins.sh"
}

@test "missing tmux.conf skips plugin install without cloning" {
    run_tmux_plugins
    assert_success
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] tmux.conf not found at $TMUX_CONF; skipping tmux plugin install"
    assert_file_not_exists "$STUB_CALL_LOG"
}

@test "failed tpm clone logs an error and stops without cloning plugins" {
    printf "set -g @plugin 'tmux-plugins/tmux-sensible'\n" >"$TMUX_CONF"
    export GIT_STUB_CLONE_FAIL=1

    run_tmux_plugins
    assert_success
    assert_file_contains "$FIXTURE_ERROR_LOG" "\[ERROR\] Command failed: env GIT_TERMINAL_PROMPT=0 git clone"
    assert_file_contains "$FIXTURE_ERROR_LOG" "\[ERROR\] failed to clone tpm to $TPM_DIR"
    # Only the tpm clone was attempted.
    assert_equal "$(grep -c '^git clone' "$STUB_CALL_LOG")" 1
}

@test "plugin lines are parsed, deduped, and non-plugin lines ignored" {
    cat >"$TMUX_CONF" <<'CONF'
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'tmux-plugins/tmux-sensible'
set -g @plugin 'tmux-plugins/tmux-sensible'
set -g @plugin "tmux-plugins/tmux-copycat"
set -g @pane-border-status top
CONF

    run_tmux_plugins
    assert_success

    # tpm plus each unique single-quoted plugin, once each.
    assert_file_contains "$STUB_CALL_LOG" \
        "^git clone --depth=1 https://github.com/tmux-plugins/tpm $TPM_DIR$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^git clone --depth=1 --single-branch https://github.com/tmux-plugins/tmux-sensible $HOME/.tmux/plugins/tmux-sensible$"
    assert_equal "$(grep -c 'tmux-sensible' "$STUB_CALL_LOG")" 1
    assert_file_not_contains "$STUB_CALL_LOG" "tmux-copycat"
    assert_file_not_contains "$STUB_CALL_LOG" "pane-border"
    assert_equal "$(grep -c '^git clone' "$STUB_CALL_LOG")" 2
}

@test "a #branch suffix is stripped from the clone URL and the dest name" {
    printf "set -g @plugin 'tmux-plugins/tmux-sensible#v1.0'\n" >"$TMUX_CONF"

    run_tmux_plugins
    assert_success
    # The name (before #) feeds both the URL and the dest basename, so the
    # branch suffix never lands in either.
    assert_file_contains "$STUB_CALL_LOG" \
        "^git clone --depth=1 --single-branch https://github.com/tmux-plugins/tmux-sensible $HOME/.tmux/plugins/tmux-sensible$"
}
