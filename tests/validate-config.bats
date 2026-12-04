#!/usr/bin/env bats
# Unit tests for src/scripts/config/validate-config.sh, run against a sandbox
# project tree whose ~/Projects/dotfiles clone is seeded from
# tests/fixtures/dotfiles and provisioned exactly like config/dotfiles.sh
# (Tier-1 symlinks, opencode/ghostty hybrids, manifest link/file entries).
# Each @test runs in its own subshell, so per-test mutations are fine.
# shellcheck disable=SC2030,SC2031

setup() {
    load helpers/setup
    common_setup

    export XDG_CONFIG_HOME="$HOME/.config"

    # Sandbox project tree with the real utils.sh, lib, manifest, and
    # validate-config.sh so PROJECT_ROOT, ERROR_LOG_FILE, and MANIFEST_FILE
    # resolve inside $SANDBOX.
    FIXTURE_SCRIPTS_DIR="$SANDBOX/project/src/scripts"
    FIXTURE_ERROR_LOG="$SANDBOX/project/setup_errors.log"
    export FIXTURE_SCRIPTS_DIR FIXTURE_ERROR_LOG
    mkdir -p "$FIXTURE_SCRIPTS_DIR/config" "$FIXTURE_SCRIPTS_DIR/lib"
    cp "$REAL_SCRIPTS_DIR/utils.sh" "$FIXTURE_SCRIPTS_DIR/utils.sh"
    cp "$REAL_SCRIPTS_DIR/lib/dotfiles-install.sh" \
        "$FIXTURE_SCRIPTS_DIR/lib/dotfiles-install.sh"
    cp "$REAL_SCRIPTS_DIR/lib/machine.sh" \
        "$FIXTURE_SCRIPTS_DIR/lib/machine.sh"
    cp "$REAL_SCRIPTS_DIR/config/validate-config.sh" \
        "$FIXTURE_SCRIPTS_DIR/config/validate-config.sh"
    cp "$REAL_SCRIPTS_DIR/config/dotfiles.manifest" \
        "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest"
    cp "$REAL_SCRIPTS_DIR/config/dotfiles-sync.sh" \
        "$FIXTURE_SCRIPTS_DIR/config/dotfiles-sync.sh"
    # The manifest url entry pins the real wallpaper checksum; point it at
    # the curl stub's body digest so the sandbox download is hermetic. The
    # URL stays the real one, so the validator's url-entry check still runs.
    stub_checksum="$(printf 'stub body\n' | sha256sum | awk '{print $1}')"
    sed -i "s/588834e4bbd7dc3727ad81b4e2309c963ff375d62cbde7c7eceb70bce5698bf2/$stub_checksum/" \
        "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest"

    seed_dotfiles_clone

    # shellcheck source=../src/scripts/lib/dotfiles-install.sh
    source "$FIXTURE_SCRIPTS_DIR/lib/dotfiles-install.sh"
    # Provision the sandbox exactly like config/dotfiles.sh does (the tmux
    # shim retirement and the interactive machine flag are not under test).
    link_dotfiles_xdg_config_dirs
    link_opencode_hybrid
    link_ghostty_hybrid
    install_dotfiles_from_manifest "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest"
    install_dotfiles_sync_agent

    # Provision the outcomes that validate-config.sh asserts beyond the tier
    # model, exactly as their provisioning steps write them: the git
    # identity (via the stateful git stub state), the opencode CLI binary,
    # and the manifest url wallpaper asset.
    cat >"$SANDBOX/git-config.state" <<STATE
credential.helper=osxkeychain
init.defaultBranch=master
user.signingkey=64E5152761C10A3B
commit.gpgsign=true
credential.https://github.com.useHttpPath=true
credential.https://github.com.helper=
credential.https://github.com.helper=!gh auth git-credential
credential.https://gist.github.com.helper=
credential.https://gist.github.com.helper=!gh auth git-credential
core.hooksPath=$HOME/.config/githooks
STATE
    mkdir -p "$HOME/.opencode/bin"
    printf '#!/bin/bash\n' >"$HOME/.opencode/bin/opencode"
    chmod +x "$HOME/.opencode/bin/opencode"
}

teardown() {
    common_teardown
}

run_validate() {
    run --separate-stderr bash "$FIXTURE_SCRIPTS_DIR/config/validate-config.sh"
}

@test "passes when the full tier model is provisioned" {
    run_validate
    assert_success
    # 2>> creates the log, but nothing should be written to it.
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "resolves the clone from ~/.dotfiles_path" {
    # A non-canonical ~/.dotfiles_path entry (here: a symlink alias of the
    # clone) must still compare equal to the resolved link targets.
    ln -s "$HOME/Projects/dotfiles" "$SANDBOX/clone-alias"
    printf '%s\n' "$SANDBOX/clone-alias" >"$HOME/.dotfiles_path"
    run_validate
    assert_success
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "fails when the clone is missing" {
    rm -rf "$HOME/Projects/dotfiles"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] dotfiles clone is missing: .*/Projects/dotfiles"
    assert_file_not_contains "$FIXTURE_ERROR_LOG" "validation failed"
}

@test "fails when a source cooldown config is missing" {
    rm "$HOME/Projects/dotfiles/config/uv/uv.toml"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] uv cooldown config in the dotfiles clone is missing: .*/config/uv/uv\.toml$"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] uv cooldown config (~/.config/uv/uv.toml) is missing"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Dotfiles tier and cooldown validation failed (3 check(s))$"
}

@test "fails when a source config drops the cooldown key" {
    printf '[registry]\n# cooldown removed\n' \
        >"$HOME/Projects/dotfiles/home/.cargo/config.toml"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] cargo cooldown config in the dotfiles clone does not enable the cooldown (no 'global-min-publish-age')"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] cargo cooldown config (~/.cargo/config.toml) does not enable the cooldown"
}

@test "fails when the manifest does not link a home cooldown file" {
    grep -v '^link home/.cargo/config.toml ' \
        "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest" >"$SANDBOX/manifest.tmp"
    mv "$SANDBOX/manifest.tmp" "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] config/dotfiles.manifest does not link home/.cargo/config.toml$"
}

@test "fails when a provisioned home link is missing" {
    rm "$HOME/.npmrc"
    run_validate
    assert_failure
    # The clone-link check and the cooldown-key check both report the miss.
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] npm cooldown config (~/.npmrc) is missing: .*\.npmrc$"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Dotfiles tier and cooldown validation failed (2 check(s))$"
}

@test "fails when a home link does not resolve into the clone" {
    rm "$HOME/.zshrc"
    printf 'local only\n' >"$HOME/.zshrc"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] zshrc (~/.zshrc) does not resolve into the dotfiles clone"
}

@test "fails when the whole ~/.cargo tree is symlinked" {
    rm -rf "$HOME/.cargo"
    ln -s "$HOME/Projects/dotfiles/home/.cargo" "$HOME/.cargo"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] .*/\.cargo is a symlink; rustup owns its bin, env, and registry"
}

@test "fails when a Tier-1 config dir is missing" {
    rm "$XDG_CONFIG_HOME/btop"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] dotfiles btop config (~/.config/btop) is missing"
}

@test "fails when an opencode hybrid entry is missing" {
    rm "$XDG_CONFIG_HOME/opencode/cli.json"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] opencode hybrid entry (cli.json) is missing"
}

@test "fails when the ghostty entry has the wrong content" {
    printf 'font-size = 12\n' >"$XDG_CONFIG_HOME/ghostty/config"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] ghostty entry does not config-file-include base.conf"
}

@test "fails when a stale ~/.tmux.conf shim remains" {
    printf 'source-file old\n' >"$HOME/.tmux.conf"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] .*\.tmux\.conf should not exist; tmux reads ~/.config/tmux/tmux\.conf"
}

@test "reports every gap in one run" {
    rm "$HOME/Projects/dotfiles/config/pip/pip.conf"
    grep -v '^link-personal home/.npmrc ' \
        "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest" >"$SANDBOX/manifest.tmp"
    mv "$SANDBOX/manifest.tmp" "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest"
    rm "$HOME/.vimrc"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] pip cooldown config in the dotfiles clone is missing"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] config/dotfiles.manifest does not link-personal home/.npmrc$"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] vimrc (~/.vimrc) is missing"
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Dotfiles tier and cooldown validation failed (5 check(s))$"
}

@test "passes in work-machine mode with variant links" {
    touch "$HOME/.machine_work"
    # Re-provision in work mode: githooks must not be linked, the npmrc and
    # opencode work variants apply, and skills links per-entry.
    rm "$XDG_CONFIG_HOME/githooks"
    link_dotfiles_xdg_config_dirs
    link_opencode_hybrid
    link_ghostty_hybrid
    install_dotfiles_from_manifest "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest"
    run_validate
    assert_success
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "fails on a work machine when githooks are linked" {
    touch "$HOME/.machine_work"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "githooks must stay machine-local on work machines"
}

@test "fails on a work machine when opencode.jsonc links the personal variant" {
    touch "$HOME/.machine_work"
    rm "$XDG_CONFIG_HOME/githooks"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "work machine opencode.jsonc must link the work variant"
}

# --- parity outcomes beyond the tier model -----------------------------------

@test "fails when a git identity parity key is missing" {
    grep -v '^user.signingkey=' "$SANDBOX/git-config.state" >"$SANDBOX/state.tmp"
    mv "$SANDBOX/state.tmp" "$SANDBOX/git-config.state"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] git user.signingkey is not set (git config --global user.signingkey)"
}

@test "fails when a git identity parity key drifts from the parity value" {
    sed -i 's/^init.defaultBranch=master$/init.defaultBranch=main/' \
        "$SANDBOX/git-config.state"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] git init.defaultBranch does not match the parity value (init.defaultBranch: 'main')"
}

@test "fails when the github gh credential helper is missing" {
    grep -v 'github.com.helper' "$SANDBOX/git-config.state" >"$SANDBOX/state.tmp"
    mv "$SANDBOX/state.tmp" "$SANDBOX/git-config.state"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] github credential gh helper is not set"
}

@test "fails when the opencode CLI binary is missing" {
    rm "$HOME/.opencode/bin/opencode"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] opencode CLI is missing or not executable: .*/\.opencode/bin/opencode"
}

@test "fails when the manifest drops the wallpaper url entry" {
    grep -v '^url https://raw.githubusercontent.com/garretpatten/wallpapers/' \
        "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest" >"$SANDBOX/manifest.tmp"
    mv "$SANDBOX/manifest.tmp" "$FIXTURE_SCRIPTS_DIR/config/dotfiles.manifest"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] config/dotfiles.manifest does not url wallpaper asset$"
}

@test "fails when the wallpaper asset is missing" {
    rm "$HOME/.local/share/backgrounds/2026-06-05-20-22-40-trees-and-greenery-forest.png"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] wallpaper asset is missing: .*/backgrounds/2026-06-05-20-22-40-trees-and-greenery-forest\.png"
}

@test "fails when the bundle cooldown copy is missing" {
    rm "$HOME/.bundle/config"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] bundle cooldown config (~/.bundle/config) is missing"
    # The clone source is still intact, so only the provisioned-side checks fire.
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] Dotfiles tier and cooldown validation failed (1 check(s))$"
}

# --- daily-sync LaunchAgent ---------------------------------------------------

@test "fails when the dotfiles sync LaunchAgent plist is missing" {
    rm "$HOME/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] dotfiles sync LaunchAgent is missing: .*com\.garretpatten\.dotfiles-sync\.plist$"
}

@test "fails when the sync LaunchAgent runs the wrong job script" {
    sed -i "s|config/dotfiles-sync.sh|config/other.sh|" \
        "$HOME/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist"
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] dotfiles sync LaunchAgent does not run .*config/dotfiles-sync\.sh"
}

@test "fails when the sync LaunchAgent is not loaded" {
    export LAUNCHCTL_STUB_FAIL=1
    run_validate
    assert_failure
    assert_file_contains "$FIXTURE_ERROR_LOG" \
        "\[ERROR\] dotfiles sync LaunchAgent is not loaded"
}

@test "CI mode asserts the installed plist only" {
    # CI skips the launchctl bootstrap (like colima start), so the loaded
    # check is gated there; the installed-plist checks still run.
    export MACOS_SETUP_CI=1
    export LAUNCHCTL_STUB_FAIL=1
    run_validate
    assert_success
    assert_file_empty "$FIXTURE_ERROR_LOG"
}
