#!/bin/bash

# Run Homebrew installs, external installers, and repo clones (no defaults/dotfiles).
# Pass --ci to skip pre-install.sh (Homebrew bootstrap, Xcode CLT, softwareupdate).
# Pass --smoke for the smoke profile: implies --ci and exports SMOKE_MODE so
# leaf scripts install only their CORE tier.

# shellcheck source=utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/utils.sh"

IDIR="$SCRIPTS_DIR/install"

run_install() {
    bash "$1" 2>>"$ERROR_LOG_FILE" || log_error "Failed to execute $1"
}

main() {
    if [[ "$OSTYPE" != "darwin"* ]]; then
        log_error "Install scripts require macOS. Current OS: $OSTYPE"
        exit 1
    fi

    local skip_pre_install=false
    local arg
    for arg in "$@"; do
        if [[ "$arg" == "--ci" ]]; then
            skip_pre_install=true
            export MACOS_SETUP_CI=1
        fi
        if [[ "$arg" == "--smoke" ]]; then
            skip_pre_install=true
            export SMOKE_MODE=1
        fi
    done

    if ! $skip_pre_install; then
        run_install "$IDIR/pre-install.sh"
    fi

    run_install "$IDIR/cli.sh"
    run_install "$IDIR/media.sh"
    run_install "$IDIR/productivity.sh"
    run_install "$IDIR/dev.sh"
    run_install "$IDIR/security.sh"
    run_install "$IDIR/shell.sh"
    run_install "$IDIR/post-install.sh"
}

# Only run when executed directly, so tests can source this file safely.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
