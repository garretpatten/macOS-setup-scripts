#!/bin/bash

# Full provisioning: same chronological order as the original master script —
# system defaults and home layout early, category installs, dev configuration
# right after dev installs, shell configuration after brew maintenance.

# shellcheck source=utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/utils.sh"
# shellcheck source=lib/dotfiles-install.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/dotfiles-install.sh"

ROOT="$(dirname "${BASH_SOURCE[0]}")"
IDIR="$ROOT/install"
CDIR="$ROOT/config"

run() {
    # Per-script timing so CI logs show where the run spends its time.
    local start end
    start=$(date +%s)
    bash "$1" 2>>"$ERROR_LOG_FILE" || log_error "Failed to execute $1"
    end=$(date +%s)
    echo "⏱ ${1##*/} took $((end - start))s"
}

main() {
    if [[ "$OSTYPE" != "darwin"* ]]; then
        log_error "This script is designed for macOS only. Current OS: $OSTYPE"
        exit 1
    fi

    local skip_pre_install=false
    local arg
    for arg in "$@"; do
        if [[ "$arg" == "--ci" ]]; then
            skip_pre_install=true
            # Leaf scripts read this to skip CI-impossible steps (colima
            # start) and CI-only waste (the post-install brew refresh).
            export MACOS_SETUP_CI=1
        fi
        if [[ "$arg" == "--smoke" ]]; then
            # Smoke profile: implies --ci; leaf scripts keep only their CORE
            # tier so every install mechanism stays exercised in minutes.
            skip_pre_install=true
            export SMOKE_MODE=1
        fi
    done

    # Config steps read from the standalone dotfiles clone; make sure it
    # exists and record its path before anything links against it.
    if ! ensure_dotfiles_clone; then
        log_error "Failed to ensure the dotfiles clone at ~/Projects/dotfiles; config steps may be incomplete"
    fi

    if ! $skip_pre_install; then
        run "$IDIR/pre-install.sh"
    fi

    run "$CDIR/system-config.sh"
    run "$CDIR/organizeHome.sh"

    run "$IDIR/cli.sh"
    run "$IDIR/media.sh"
    run "$IDIR/productivity.sh"
    run "$IDIR/dev.sh"
    run "$CDIR/dev.sh"
    run "$CDIR/validate-config.sh"
    run "$IDIR/security.sh"
    run "$IDIR/shell.sh"
    run "$IDIR/post-install.sh"

    zsh "$CDIR/shell.sh" 2>>"$ERROR_LOG_FILE" || log_error "Failed to execute config/shell.sh"
    run "$CDIR/tmux-plugins.sh"
    run "$CDIR/completion.sh"
}

# Only run when executed directly, so tests can source this file safely.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
