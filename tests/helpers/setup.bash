#!/bin/bash
# Shared setup for the bats unit tests. Load with: load helpers/setup

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$TESTS_DIR/.." && pwd)"
REAL_SCRIPTS_DIR="$REPO_ROOT/src/scripts"
export TESTS_DIR REPO_ROOT REAL_SCRIPTS_DIR

# bats-support, bats-assert and bats-file live in different places depending on
# how they were installed (bats-action, Homebrew, distro packages).
BATS_LIB_PATH="${BATS_LIB_PATH:+$BATS_LIB_PATH:}/usr/lib:/usr/local/lib:/opt/homebrew/lib"
export BATS_LIB_PATH

# Child scripts replaced by tests/fixtures/child-script.sh in the sandbox tree.
FIXTURE_INSTALL_SCRIPTS=(pre-install cli media productivity dev security shell post-install)
FIXTURE_CONFIG_SCRIPTS=(system-config organizeHome dev validate-config shell tmux-plugins completion)

common_setup() {
    # run --separate-stderr needs bats >= 1.5.0.
    bats_require_minimum_version 1.5.0
    bats_load_library bats-support
    bats_load_library bats-assert
    bats_load_library bats-file

    SANDBOX="$(mktemp -d "${BATS_TMPDIR:-/tmp}/macos-setup-tests.XXXXXX")"
    export SANDBOX
    export HOME="$SANDBOX/home"
    mkdir -p "$HOME"

    # Fake binaries (curl, zsh) shadow the real ones.
    export PATH="$TESTS_DIR/stubs:$PATH"
    export STUB_CALL_LOG="$SANDBOX/stub-calls.log"
    export CALL_LOG="$SANDBOX/child-calls.log"
    # Keep Proton Drive CLI installs inside the sandbox. Production installs
    # to /usr/local/bin when this is unset.
    export PROTON_DRIVE_INSTALL_DIR="$SANDBOX/usr/local/bin"
    mkdir -p "$PROTON_DRIVE_INSTALL_DIR"
    # XDG_STATE_HOME would route state logs (dotfiles-sync) outside the
    # sandbox HOME on machines that export it, so reset it like the other
    # ambient variables below.
    unset XDG_STATE_HOME
    unset FIXTURE_FAIL CURL_STUB_MODE CURL_STUB_BODY GIT_STUB_STATE GIT_STUB_CLONE_FAIL
}

# security.sh verifies the Proton Drive CLI SHA-512. The curl stub writes a
# placeholder body, so tests that exercise that install prepend a shasum
# stub which reports the official pin. Do not put it on the shared stubs
# PATH: dotfiles-install.sh uses real shasum for wallpaper checksums.
seed_proton_drive_cli_stubs() {
    mkdir -p "$SANDBOX/bin"
    cp "$TESTS_DIR/helpers/proton-drive-shasum-stub" "$SANDBOX/bin/shasum"
    chmod +x "$SANDBOX/bin/shasum"
    export PATH="$SANDBOX/bin:$PATH"
}

common_teardown() {
    if [[ -n "${SANDBOX:-}" && -d "$SANDBOX" ]]; then
        rm -rf "$SANDBOX"
    fi
}

# Build $SANDBOX/project/src/scripts with copies of the real utils.sh and
# orchestrators, and a recording fixture in place of every child script.
# utils.sh derives PROJECT_ROOT from its own location, so ERROR_LOG_FILE
# points at $SANDBOX/project/setup_errors.log.
build_scripts_fixture() {
    FIXTURE_SCRIPTS_DIR="$SANDBOX/project/src/scripts"
    FIXTURE_ERROR_LOG="$SANDBOX/project/setup_errors.log"
    export FIXTURE_SCRIPTS_DIR FIXTURE_ERROR_LOG

    mkdir -p "$FIXTURE_SCRIPTS_DIR/install" "$FIXTURE_SCRIPTS_DIR/config" "$FIXTURE_SCRIPTS_DIR/lib"
    cp "$REAL_SCRIPTS_DIR/utils.sh" \
        "$REAL_SCRIPTS_DIR/run-install.sh" \
        "$REAL_SCRIPTS_DIR/run-config.sh" \
        "$REAL_SCRIPTS_DIR/master.sh" \
        "$FIXTURE_SCRIPTS_DIR/"
    cp "$REAL_SCRIPTS_DIR/lib/dotfiles-install.sh" \
        "$FIXTURE_SCRIPTS_DIR/lib/dotfiles-install.sh"
    cp "$REAL_SCRIPTS_DIR/lib/machine.sh" \
        "$FIXTURE_SCRIPTS_DIR/lib/machine.sh"

    local name
    for name in "${FIXTURE_INSTALL_SCRIPTS[@]}"; do
        cp "$TESTS_DIR/fixtures/child-script.sh" "$FIXTURE_SCRIPTS_DIR/install/$name.sh"
    done
    for name in "${FIXTURE_CONFIG_SCRIPTS[@]}"; do
        cp "$TESTS_DIR/fixtures/child-script.sh" "$FIXTURE_SCRIPTS_DIR/config/$name.sh"
    done
}

# Seed the sandbox standalone dotfiles clone at ~/Projects/dotfiles from
# tests/fixtures/dotfiles so scripts under test resolve a real clone with the
# live repository layout (hybrid apps, cooldown configs, home files).
seed_dotfiles_clone() {
    mkdir -p "$HOME/Projects/dotfiles"
    cp -a "$TESTS_DIR/fixtures/dotfiles/." "$HOME/Projects/dotfiles/"
}
