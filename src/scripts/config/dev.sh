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

    # Always ensure the reference identity; every write is idempotent so
    # machines with an existing ~/.gitconfig converge too (parity with
    # ubuntu-setup-scripts config/dev/gitconfig.sh).
    run_safe git config --global --replace-all credential.helper osxkeychain
    run_safe git config --global http.postBuffer 157286400
    run_safe git config --global pack.window 1
    run_safe git config --global user.email 'garret.patten@proton.me'
    run_safe git config --global user.name 'Garret Patten'
    run_safe git config --global pull.rebase false
    run_safe git config --global init.defaultBranch master
    run_safe git config --global user.signingkey 64E5152761C10A3B
    run_safe git config --global commit.gpgsign true

    # gh CLI is the credential helper for GitHub and Gist; the empty-string
    # entry must stay first so it resets (and then overrides) the Keychain
    # helper for github.com only. Resolve gh's absolute path at run time —
    # it differs between the Apple Silicon and Intel Homebrew prefixes.
    run_safe git config --global credential.https://github.com.useHttpPath true
    local gh_bin
    gh_bin="$(command -v gh 2>/dev/null || true)"
    [[ -z "$gh_bin" ]] && gh_bin="gh"
    run_safe git config --global --replace-all credential.https://github.com.helper ""
    run_safe git config --global --add credential.https://github.com.helper "!$gh_bin auth git-credential"
    run_safe git config --global --replace-all credential.https://gist.github.com.helper ""
    run_safe git config --global --add credential.https://gist.github.com.helper "!$gh_bin auth git-credential"

    # Desktop picture (parity with ubuntu's gsettings picture-uri): set from
    # the manifest url asset. Runs after dotfiles.sh so the wallpaper exists
    # on a fresh machine; skipped in CI, where osascript has no GUI session
    # to talk to (same rule as colima start).
    local wallpaper="$HOME/.local/share/backgrounds/2026-06-05-20-22-40-trees-and-greenery-forest.png"
    if [[ -z "${MACOS_SETUP_CI:-}" && -f "$wallpaper" ]]; then
        run_safe osascript -e 'tell application "System Events" to tell every desktop to set picture to "'"$wallpaper"'"'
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
