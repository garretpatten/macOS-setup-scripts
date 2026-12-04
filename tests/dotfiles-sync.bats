#!/usr/bin/env bats
# Unit tests for src/scripts/config/dotfiles-sync.sh (the daily launchd
# job) and its wiring from config/dotfiles.sh. The clone at
# ~/Projects/dotfiles is a real git repository cloned from a local origin
# seeded with tests/fixtures/dotfiles, so pull/dirty/diverged semantics
# are exercised for real — no network. Each @test runs in its own subshell,
# so per-test mutations are fine.
# shellcheck disable=SC2030,SC2031

setup() {
    load helpers/setup
    common_setup

    # The git stub cannot emulate status/pull; wrap the real git in front
    # of it so the job's git calls act on real repositories.
    seed_real_git

    export XDG_CONFIG_HOME="$HOME/.config"

    # Local "origin" seeded from the dotfiles fixture, cloned to the
    # canonical sandbox path the job resolves.
    ORIGIN="$SANDBOX/dotfiles-origin"
    export ORIGIN
    git -c init.defaultBranch=master init -q "$ORIGIN"
    cp -a "$TESTS_DIR/fixtures/dotfiles/." "$ORIGIN/"
    git -C "$ORIGIN" add -A
    git -C "$ORIGIN" -c user.name=Test -c user.email=test@example.com \
        commit -qm "fixture dotfiles"
    git clone -q "$ORIGIN" "$HOME/Projects/dotfiles"
}

teardown() {
    common_teardown
}

# Wrap the real git binary (the stubs dir shadows it) so the job and the
# test repos run real porcelain, pull, and clone against the sandbox.
seed_real_git() {
    local real_git
    real_git="$(PATH="${PATH#"$TESTS_DIR/stubs:"}" command -v git)"
    mkdir -p "$SANDBOX/bin"
    printf '#!/bin/bash\nexec %q "$@"\n' "$real_git" >"$SANDBOX/bin/git"
    chmod +x "$SANDBOX/bin/git"
    export PATH="$SANDBOX/bin:$PATH"
}

# origin_commit MESSAGE = commit everything currently staged in the origin
# repo (call after adding new fixture content there).
origin_commit() {
    git -C "$ORIGIN" add -A
    git -C "$ORIGIN" -c user.name=Test -c user.email=test@example.com \
        commit -qm "$1"
}

run_sync() {
    run --separate-stderr bash "$REAL_SCRIPTS_DIR/config/dotfiles-sync.sh"
}

@test "a clean clone is pulled, relinked, and restored" {
    mkdir -p "$ORIGIN/config/newapp"
    printf 'new\n' >"$ORIGIN/config/newapp/app.conf"
    origin_commit "add newapp"

    run_sync
    assert_success

    # The pull landed and the relink pass linked the newly added app plus
    # the hybrids (existence checks resolve through the symlinks).
    assert_file_exists "$HOME/Projects/dotfiles/config/newapp/app.conf"
    assert_file_exists "$HOME/.config/newapp/app.conf"
    assert_file_exists "$HOME/.config/ghostty/config"
    assert_file_exists "$HOME/.config/opencode/opencode.jsonc"

    # nvim restore ran from the clone's lazy-lock.json pins.
    assert_file_contains "$STUB_CALL_LOG" '^nvim --headless +Lazy! restore +qa$'

    # Success is quiet: no notification, a completion line in the log.
    assert_file_not_contains "$STUB_CALL_LOG" 'osascript'
    assert_file_contains "$HOME/.local/state/dotfiles-sync.log" \
        'dotfiles sync complete'
    # The job never leaves machine noise in the clone.
    assert_equal "$(git -C "$HOME/Projects/dotfiles" status --porcelain)" ""
}

@test "a dirty clone is skipped and notified" {
    mkdir -p "$ORIGIN/config/newapp"
    printf 'new\n' >"$ORIGIN/config/newapp/app.conf"
    origin_commit "add newapp"
    printf 'local noise\n' >>"$HOME/Projects/dotfiles/config/btop/btop.conf"

    run_sync
    assert_success

    # Local state untouched: the new commit did not land and the local
    # modification survived; no later step ran.
    assert_file_not_exists "$HOME/Projects/dotfiles/config/newapp"
    assert_file_contains "$HOME/Projects/dotfiles/config/btop/btop.conf" \
        '^local noise$'
    assert_file_not_contains "$STUB_CALL_LOG" '^nvim '

    # Exactly one failure-only desktop notification.
    assert_file_contains "$STUB_CALL_LOG" \
        '^osascript -e display notification "clone is dirty'
    assert_file_contains "$HOME/.local/state/dotfiles-sync.log" \
        'clone is dirty; skipping until it is cleaned up'
}

@test "DOTFILES_SYNC_NOTIFY=0 in ~/.local_extras suppresses the notification" {
    # The stub log must exist for assert_file_not_contains; a suppressed
    # run makes no stub call at all.
    : >"$STUB_CALL_LOG"
    printf 'export DOTFILES_SYNC_NOTIFY=0\n' >"$HOME/.local_extras"
    printf 'local noise\n' >>"$HOME/Projects/dotfiles/config/btop/btop.conf"

    run_sync
    assert_success

    assert_file_not_contains "$STUB_CALL_LOG" 'osascript'
    assert_file_contains "$HOME/.local/state/dotfiles-sync.log" \
        'notification suppressed (DOTFILES_SYNC_NOTIFY=0'
}

@test "a diverged clone is skipped without losing the local commit" {
    mkdir -p "$ORIGIN/config/upstream-app"
    printf 'up\n' >"$ORIGIN/config/upstream-app/app.conf"
    origin_commit "upstream change"
    git -C "$HOME/Projects/dotfiles" \
        -c user.name=Test -c user.email=test@example.com \
        commit -q --allow-empty -m "local work"
    local head
    head="$(git -C "$HOME/Projects/dotfiles" rev-parse HEAD)"

    run_sync
    assert_success

    # Never stash, never reset: the local commit survives untouched and
    # the upstream change did not land.
    assert_equal "$(git -C "$HOME/Projects/dotfiles" rev-parse HEAD)" "$head"
    assert_file_not_exists "$HOME/Projects/dotfiles/config/upstream-app"
    assert_file_contains "$STUB_CALL_LOG" \
        '^osascript -e display notification "pull failed'
    assert_file_contains "$HOME/.local/state/dotfiles-sync.log" \
        'pull failed (diverged or offline); skipping'
}

@test "config/dotfiles.sh installs and loads the sync LaunchAgent" {
    # Fixture tree with the real leaf + lib + manifest + job script so the
    # leaf's $0-relative sources resolve inside the sandbox.
    local fixture stub_checksum real_checksum
    fixture="$SANDBOX/project/src/scripts"
    mkdir -p "$fixture/config" "$fixture/lib"
    cp "$REAL_SCRIPTS_DIR/utils.sh" "$fixture/utils.sh"
    cp "$REAL_SCRIPTS_DIR/lib/dotfiles-install.sh" "$fixture/lib/"
    cp "$REAL_SCRIPTS_DIR/lib/machine.sh" "$fixture/lib/"
    cp "$REAL_SCRIPTS_DIR/config/dotfiles.sh" "$fixture/config/"
    cp "$REAL_SCRIPTS_DIR/config/dotfiles-sync.sh" "$fixture/config/"
    cp "$REAL_SCRIPTS_DIR/config/dotfiles.manifest" "$fixture/config/"
    # Hermetic url entry: pin the curl stub's body digest instead of the
    # real wallpaper checksum (same trick as validate-config.bats).
    stub_checksum="$(printf 'stub body\n' | sha256sum | awk '{print $1}')"
    real_checksum="$(grep '^url ' "$REAL_SCRIPTS_DIR/config/dotfiles.manifest" |
        sed 's/^url [^ ]* //; s/ .*$//')"
    sed -i "s/$real_checksum/$stub_checksum/" "$fixture/config/dotfiles.manifest"

    run --separate-stderr bash "$fixture/config/dotfiles.sh" </dev/null
    assert_success

    # The agent is installed for this checkout and loaded via launchctl.
    local plist="$HOME/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist"
    assert_file_exists "$plist"
    assert_file_contains "$plist" "<string>$fixture/config/dotfiles-sync.sh</string>"
    assert_file_contains "$STUB_CALL_LOG" \
        "^launchctl bootstrap gui/$(id -u) $plist$"

    # The provisioning link pass still ran alongside the agent install.
    assert_file_exists "$HOME/.config/btop/btop.conf"
    assert_file_exists "$HOME/.zshrc"
}
