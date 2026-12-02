#!/usr/bin/env bats
# Unit tests for src/scripts/lib/machine.sh (the ~/.machine_work work-machine
# gate) and the install scripts that consume it. The fake brew stub records
# its invocations, so the tests assert exactly which packages reach `brew`
# on a personal machine (identical to the historical behavior) and on a work
# machine (flag file present): excluded packages never appear in any brew
# line, skipped ones log a plain Skipping line, and kept ones still install.
# shellcheck disable=SC2016  # snippets and stub bodies are intentionally single-quoted

setup() {
    load helpers/setup
    common_setup

    # Copy utils.sh, the machine lib, and the real install scripts into a
    # sandbox tree so ERROR_LOG_FILE lands in the sandbox, not the repo.
    FIXTURE_SCRIPTS_DIR="$SANDBOX/project/src/scripts"
    FIXTURE_ERROR_LOG="$SANDBOX/project/setup_errors.log"
    export FIXTURE_SCRIPTS_DIR FIXTURE_ERROR_LOG
    mkdir -p "$FIXTURE_SCRIPTS_DIR/install" "$FIXTURE_SCRIPTS_DIR/lib" "$SANDBOX/bin"
    cp "$REAL_SCRIPTS_DIR/utils.sh" "$FIXTURE_SCRIPTS_DIR/"
    cp "$REAL_SCRIPTS_DIR/lib/machine.sh" "$REAL_SCRIPTS_DIR/lib/projects.sh" \
        "$FIXTURE_SCRIPTS_DIR/lib/"
    cp "$REAL_SCRIPTS_DIR/install/"*.sh "$FIXTURE_SCRIPTS_DIR/install/"
    seed_proton_drive_cli_stubs
}

teardown() {
    common_teardown
}

# Run a snippet through the sandbox machine.sh lib.
machine_snippet() {
    bash -c 'source "$1"; shift; eval "$*"' _ "$FIXTURE_SCRIPTS_DIR/lib/machine.sh" "$@"
}

# Run one real install script from the sandbox tree.
run_install_script() {
    run bash "$FIXTURE_SCRIPTS_DIR/install/$1.sh"
}

# dev.sh also invokes npm, gem, ln (via the sudo stub) and run_clone_all
# (system-scripts); stub all four so the script reaches the end without
# leaving the sandbox or logging [ERROR] lines.
seed_dev_stubs() {
    printf '#!/bin/bash\necho "npm $*" >>"$STUB_CALL_LOG"\nexit 0\n' >"$SANDBOX/bin/npm"
    printf '#!/bin/bash\necho "gem $*" >>"$STUB_CALL_LOG"\nexit 0\n' >"$SANDBOX/bin/gem"
    printf '#!/bin/bash\necho "ln $*" >>"$STUB_CALL_LOG"\nexit 0\n' >"$SANDBOX/bin/ln"
    chmod +x "$SANDBOX/bin/npm" "$SANDBOX/bin/gem" "$SANDBOX/bin/ln"
    mkdir -p "$HOME/Projects/system-scripts/git-scripts"
    printf '#!/bin/bash\nexit 0\n' >"$HOME/Projects/system-scripts/git-scripts/clone-all.sh"
    export PATH="$SANDBOX/bin:$PATH"
}

# --- is_work_machine ---------------------------------------------------------

@test "is_work_machine is false without the flag file" {
    run machine_snippet 'is_work_machine && echo work || echo personal'
    assert_success
    assert_output "personal"
}

@test "is_work_machine is true when the flag file exists" {
    touch "$HOME/.machine_work"
    run machine_snippet 'is_work_machine && echo work || echo personal'
    assert_success
    assert_output "work"
}

# --- should_install_app ------------------------------------------------------

@test "should_install_app installs everything on a personal machine" {
    run --separate-stderr machine_snippet 'for app in brave-browser spotify notion raycast postman signal vlc 1password; do if should_install_app "$app"; then echo "installed: $app"; else echo "refused: $app"; fi; done'
    assert_success
    assert_output "$(printf '%s\n' \
        'installed: brave-browser' \
        'installed: spotify' \
        'installed: notion' \
        'installed: raycast' \
        'installed: postman' \
        'installed: signal' \
        'installed: vlc' \
        'installed: 1password')"
}

@test "should_install_app skips the central list on a work machine" {
    touch "$HOME/.machine_work"
    run --separate-stderr machine_snippet 'for app in brave-browser duckduckgo spotify balenaetcher google-gemini grok-bot notion proton-drive proton-mail raycast postman protonvpn proton-pass signal standard-notes steam; do if should_install_app "$app"; then echo "installed: $app"; else echo "refused: $app"; fi; done'
    assert_success
    assert_output "$(printf '%s\n' \
        'refused: brave-browser' \
        'refused: duckduckgo' \
        'refused: spotify' \
        'refused: balenaetcher' \
        'refused: google-gemini' \
        'refused: grok-bot' \
        'refused: notion' \
        'refused: proton-drive' \
        'refused: proton-mail' \
        'refused: raycast' \
        'refused: postman' \
        'refused: protonvpn' \
        'refused: proton-pass' \
        'refused: signal' \
        'refused: standard-notes' \
        'refused: steam')"
}

@test "should_install_app keeps everything else on a work machine" {
    touch "$HOME/.machine_work"
    run --separate-stderr machine_snippet 'for app in vlc gstreamer google-chrome bruno keepassxc libreoffice obsidian zoom ollama visual-studio-code 1password 1password-cli openvpn tailscale-app burp-suite nmap exiftool; do if should_install_app "$app"; then echo "installed: $app"; else echo "refused: $app"; fi; done'
    assert_success
    assert_output "$(printf '%s\n' \
        'installed: vlc' \
        'installed: gstreamer' \
        'installed: google-chrome' \
        'installed: bruno' \
        'installed: keepassxc' \
        'installed: libreoffice' \
        'installed: obsidian' \
        'installed: zoom' \
        'installed: ollama' \
        'installed: visual-studio-code' \
        'installed: 1password' \
        'installed: 1password-cli' \
        'installed: openvpn' \
        'installed: tailscale-app' \
        'installed: burp-suite' \
        'installed: nmap' \
        'installed: exiftool')"
}

@test "should_install_app logs a plain Skipping line, never [ERROR]" {
    touch "$HOME/.machine_work"
    run machine_snippet 'should_install_app postman; echo done'
    assert_success
    assert_line "Skipping postman (work machine)"
    refute_line --regexp '\[ERROR\]'
}

# --- install scripts on a personal machine (output identical to today) -------

@test "media.sh installs every package on a personal machine" {
    run_install_script media
    assert_success
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask brave-browser duckduckgo spotify vlc$"
    # gstreamer comes from cli.sh; the duplicate media.sh line is gone.
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "productivity.sh installs every package on a personal machine" {
    run_install_script productivity
    assert_success
    assert_file_contains "$STUB_CALL_LOG" \
        "^brew install --cask balenaetcher bruno google-chrome google-gemini grok-bot keepassxc notion obsidian proton-drive proton-mail standard-notes steam$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask libreoffice$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask zoom$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install raycast$"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "dev.sh installs every package on a personal machine" {
    seed_dev_stubs
    run_install_script dev
    assert_success
    assert_file_contains "$STUB_CALL_LOG" "^brew install node python@3.12"
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask ollama postman visual-studio-code$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install sourcegraph/src-cli/src-cli$"
    # opencode CLI: the curl|bash installer runs in every profile.
    assert_file_contains "$STUB_CALL_LOG" "^curl -fsSL https://opencode.ai/install$"
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "security.sh installs every package on a personal machine" {
    run_install_script security
    assert_success
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask 1password 1password-cli$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install openvpn$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask tailscale-app$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask proton-pass protonvpn signal$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install exiftool nmap$"
    assert_file_contains "$STUB_CALL_LOG" "^brew install --cask burp-suite$"
    assert_file_contains "$STUB_CALL_LOG" \
        "^curl -fsSL https://proton.me/download/pass-cli/install.sh$"
    # Official Proton Drive CLI: arch is darwin-arm64 or darwin-x64.
    assert_file_contains "$STUB_CALL_LOG" \
        "curl -fsSL https://proton.me/download/drive/cli/0.9.0/darwin-"
    assert_file_exists "$PROTON_DRIVE_INSTALL_DIR/proton-drive"
    # The desktop-app cask is not how the CLI is installed, and login is
    # left to the user (a sign-in hint may still appear on stdout).
    run cat "$STUB_CALL_LOG"
    refute_line --regexp 'brew install --cask proton-drive'
    refute_line --regexp 'tailscale up'
    refute_line --regexp 'proton-drive auth login'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

# --- install scripts on a work machine (flag file present) -------------------

@test "media.sh skips brave-browser, duckduckgo, and spotify on a work machine" {
    touch "$HOME/.machine_work"
    run_install_script media
    assert_success
    assert_line "Skipping brave-browser (work machine)"
    assert_line "Skipping duckduckgo (work machine)"
    assert_line "Skipping spotify (work machine)"

    run cat "$STUB_CALL_LOG"
    assert_line "brew install --cask vlc"
    refute_line --regexp 'brave-browser'
    refute_line --regexp 'duckduckgo'
    refute_line --regexp 'spotify'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "productivity.sh skips the personal apps on a work machine" {
    touch "$HOME/.machine_work"
    run_install_script productivity
    assert_success
    assert_line "Skipping balenaetcher (work machine)"
    assert_line "Skipping google-gemini (work machine)"
    assert_line "Skipping grok-bot (work machine)"
    assert_line "Skipping notion (work machine)"
    assert_line "Skipping proton-drive (work machine)"
    assert_line "Skipping proton-mail (work machine)"
    assert_line "Skipping raycast (work machine)"
    assert_line "Skipping standard-notes (work machine)"
    assert_line "Skipping steam (work machine)"

    run cat "$STUB_CALL_LOG"
    assert_line "brew install --cask bruno google-chrome keepassxc obsidian"
    assert_line "brew install --cask libreoffice"
    assert_line "brew install --cask zoom"
    refute_line --regexp 'balenaetcher|google-gemini|grok-bot|notion|proton-drive|proton-mail|raycast|standard-notes|steam'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "dev.sh skips postman on a work machine" {
    seed_dev_stubs
    touch "$HOME/.machine_work"
    run_install_script dev
    assert_success
    assert_line "Skipping postman (work machine)"

    run cat "$STUB_CALL_LOG"
    assert_line "brew install --cask ollama visual-studio-code"
    assert_file_contains "$STUB_CALL_LOG" "^brew install node python@3.12"
    assert_file_contains "$STUB_CALL_LOG" "^curl -fsSL https://opencode.ai/install$"
    refute_line --regexp 'postman'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}

@test "security.sh skips proton-pass, protonvpn, signal, and proton-drive on a work machine" {
    touch "$HOME/.machine_work"
    run_install_script security
    assert_success
    assert_line "Skipping proton-pass (work machine)"
    assert_line "Skipping protonvpn (work machine)"
    assert_line "Skipping signal (work machine)"
    assert_line "Skipping proton-drive (work machine)"

    run cat "$STUB_CALL_LOG"
    assert_line "brew install --cask 1password 1password-cli"
    assert_line "brew install openvpn"
    assert_line "brew install --cask tailscale-app"
    assert_line "brew install exiftool nmap"
    assert_line "brew install --cask burp-suite"
    refute_line --regexp 'proton-pass|protonvpn|signal'
    refute_line --regexp 'pass-cli'
    refute_line --regexp 'drive/cli|proton-drive'
    refute_line --regexp 'tailscale up'
    assert_file_empty "$FIXTURE_ERROR_LOG"
}
