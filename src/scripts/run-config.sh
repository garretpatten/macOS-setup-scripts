#!/bin/bash

# Apply macOS defaults, home layout, dotfiles, and related configuration (no brew installs).

# shellcheck source=utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/utils.sh"
# shellcheck source=lib/dotfiles-install.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/dotfiles-install.sh"

CDIR="$SCRIPTS_DIR/config"

run_config() {
    bash "$1" 2>>"$ERROR_LOG_FILE" || log_error "Failed to execute $1"
}

main() {
    if [[ "$OSTYPE" != "darwin"* ]]; then
        log_error "Config scripts require macOS. Current OS: $OSTYPE"
        exit 1
    fi

    # Config steps read from the standalone dotfiles clone; make sure it
    # exists and record its path before anything links against it.
    if ! ensure_dotfiles_clone; then
        log_error "Failed to ensure the dotfiles clone at ~/Projects/dotfiles; config steps may be incomplete"
    fi

    run_config "$CDIR/system-config.sh"
    run_config "$CDIR/organizeHome.sh"
    run_config "$CDIR/dev.sh"
    run_config "$CDIR/validate-config.sh"
    zsh "$CDIR/shell.sh" 2>>"$ERROR_LOG_FILE" || log_error "Failed to execute config/shell.sh"
    run_config "$CDIR/tmux-plugins.sh"
    run_config "$CDIR/completion.sh"
}

# Only run when executed directly, so tests can source this file safely.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
