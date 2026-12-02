#!/usr/bin/env bats
# Unit tests for the SMOKE_MODE / MACOS_SETUP_CI CI guards in the leaf
# install scripts (issue #67). The fake brew/curl/git/tldr stubs record their
# invocations, so the tests assert exactly which commands reach the real
# tools: under SMOKE_MODE=1 each script issues only its CORE tier (one real
# install per mechanism), full mode (no SMOKE_MODE) still issues the HEAVY
# calls, and MACOS_SETUP_CI=1 skips the post-install brew refresh.
#
# Each @test runs in its own subshell, so per-test variable changes are
# intentional.
# shellcheck disable=SC2016,SC2030,SC2031

setup() {
    load helpers/setup
    common_setup

    # Copy utils.sh, the machine lib, and the real install scripts into a
    # sandbox tree so ERROR_LOG_FILE lands in the sandbox, not the repo.
    FIXTURE_SCRIPTS_DIR="$SANDBOX/project/src/scripts"
    FIXTURE_ERROR_LOG="$SANDBOX/project/setup_errors.log"
    export FIXTURE_SCRIPTS_DIR FIXTURE_ERROR_LOG
    mkdir -p "$FIXTURE_SCRIPTS_DIR/install" "$FIXTURE_SCRIPTS_DIR/lib"
    cp "$REAL_SCRIPTS_DIR/utils.sh" "$FIXTURE_SCRIPTS_DIR/"
    cp "$REAL_SCRIPTS_DIR/lib/machine.sh" "$REAL_SCRIPTS_DIR/lib/projects.sh" \
        "$FIXTURE_SCRIPTS_DIR/lib/"
    cp "$REAL_SCRIPTS_DIR/install/"*.sh "$FIXTURE_SCRIPTS_DIR/install/"
    seed_proton_drive_cli_stubs
}

teardown() {
    common_teardown
}

# Run one real install script from the sandbox tree.
run_install_script() {
    run bash "$FIXTURE_SCRIPTS_DIR/install/$1.sh"
}

# --- cli.sh -------------------------------------------------------------------

@test "cli.sh under SMOKE_MODE installs only the CORE formula line" {
    export SMOKE_MODE=1
    run_install_script cli
    assert_success
    # The tldr stub is on PATH, so the tealdeer guard resolves without brew.
    # gstreamer is HEAVY: the first smoke run's timing log showed it
    # dominates this script's pour time.
    run cat "$STUB_CALL_LOG"
    assert_output "brew install bat ripgrep jq fzf"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "cli.sh in full mode installs the full line and links" {
    run_install_script cli
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_line --regexp '^brew install age bat btop curl .* gstreamer$'
    assert_line "brew link ffmpeg-full imagemagick-full -f --overwrite"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

# --- media.sh -----------------------------------------------------------------

@test "media.sh under SMOKE_MODE installs only the vlc cask" {
    export SMOKE_MODE=1
    run_install_script media
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_output "brew install --cask vlc"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

# --- productivity.sh ----------------------------------------------------------

@test "productivity.sh under SMOKE_MODE installs chrome, zoom, and raycast" {
    export SMOKE_MODE=1
    run_install_script productivity
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_output "$(printf '%s\n' \
        'brew install --cask google-chrome' \
        'brew install --cask zoom' \
        'brew install raycast')"
    refute_line --regexp 'libreoffice|balenaetcher|notion|keepassxc'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

# --- dev.sh -------------------------------------------------------------------

@test "dev.sh under SMOKE_MODE keeps one install per mechanism" {
    export SMOKE_MODE=1
    run_install_script dev
    assert_success
    run cat "$STUB_CALL_LOG"
    # One formula pour, the visual-studio-code cask, the src-cli tap, the
    # nvm curl|bash installer, and the opencode curl|bash installer.
    assert_line "brew install node gh neovim shellcheck"
    assert_line "brew install --cask visual-studio-code"
    assert_line "brew install sourcegraph/src-cli/src-cli"
    assert_line "curl -sSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh"
    assert_line "curl -fsSL https://opencode.ai/install"
    refute_line --regexp 'python@3.12|openjdk|julia|podman|colima|@vue/cli|rustup|clone-all|ollama|postman'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

# --- security.sh --------------------------------------------------------------

@test "security.sh under SMOKE_MODE installs nmap and signal only" {
    export SMOKE_MODE=1
    run_install_script security
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_output "brew install nmap
brew install --cask signal"
    refute_line --regexp '1password|openvpn|proton|burp-suite|exiftool|SecLists|PayloadsAllTheThings|pass-cli'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "security.sh in full mode clones the ~/Hacking repos shallowly" {
    run_install_script security
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_line "git clone --depth 1 --single-branch https://github.com/swisskyrepo/PayloadsAllTheThings $HOME/Hacking/PayloadsAllTheThings"
    assert_line "git clone --depth 1 --single-branch https://github.com/danielmiessler/SecLists $HOME/Hacking/SecLists"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

# --- shell.sh -----------------------------------------------------------------

@test "shell.sh under SMOKE_MODE installs one font cask only" {
    export SMOKE_MODE=1
    run_install_script shell
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_output "$(printf '%s\n' \
        'brew install jandedobbeleer/oh-my-posh/oh-my-posh' \
        'brew install ghostty zsh tmux zsh-autosuggestions zsh-syntax-highlighting' \
        'brew install --cask font-fira-code')"
    refute_line --regexp 'font-meslo|font-powerline|font-symbols|font-awesome'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "shell.sh in full mode installs all five font casks" {
    run_install_script shell
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_line "brew install --cask font-awesome-terminal-fonts font-fira-code font-meslo-lg-nerd-font font-powerline-symbols font-symbols-only-nerd-font"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

# --- post-install.sh ----------------------------------------------------------

@test "post-install.sh under MACOS_SETUP_CI skips the brew refresh" {
    export MACOS_SETUP_CI=1
    run_install_script post-install
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_output "tldr --update"
    refute_line --regexp '^brew (update|upgrade)$'
    refute_line "brew cleanup"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "post-install.sh in full mode runs update, upgrade, and cleanup" {
    run_install_script post-install
    assert_success
    run cat "$STUB_CALL_LOG"
    assert_output "$(printf '%s\n' \
        'brew update' \
        'brew upgrade' \
        'brew cleanup' \
        'tldr --update')"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}
