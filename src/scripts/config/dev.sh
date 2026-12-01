#!/bin/bash

# Git identity, hooks, and Colima configuration (depends on install/dev.sh).

# shellcheck source=../utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/../utils.sh"

main() {
    bash "$(dirname "${BASH_SOURCE[0]}")/dotfiles.sh" 2>>"$ERROR_LOG_FILE" || log_error "Failed to execute config/dotfiles.sh"

    # Shared Git pre-commit hook (symlinked by dotfiles.sh)
    if ! git config --global core.hooksPath >/dev/null 2>&1; then
        run_safe git config --global core.hooksPath "$HOME/.config/githooks"
    fi

    if [[ ! -f "$HOME/.gitconfig" ]]; then
        run_safe git config --global credential.helper store
        run_safe git config --global http.postBuffer 157286400
        run_safe git config --global pack.window 1
        run_safe git config --global user.email 'garret.patten@proton.me'
        run_safe git config --global user.name 'Garret Patten'
        run_safe git config --global pull.rebase false
        run_safe git config --global init.defaultBranch main
    fi

    # colima cannot start its VM on CI runners (no nested virtualization) and
    # can spend minutes downloading a Lima image before its tolerated
    # failure, so CI skips it entirely (MACOS_SETUP_CI is exported by the
    # --ci/--smoke orchestrator flags).
    if [[ -z "${MACOS_SETUP_CI:-}" ]]; then
        run_safe colima start
    fi
}

# Only run when executed directly, so tests can source this file safely.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
