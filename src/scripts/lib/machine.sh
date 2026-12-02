#!/bin/bash

# Machine-kind helpers shared by the install scripts and the dotfiles
# provisioning library (lib/dotfiles-install.sh sources this file). The
# ~/.machine_work flag file (offered on interactive runs by the dotfiles
# phase) marks a work machine: personal apps are then skipped at install
# time, and dotfiles provisioning links the work-machine config variants.
# The flag file is the single source of truth — no CLI or environment
# override — and the install gate never uninstalls pre-existing apps, so
# idempotent re-runs stay safe.

# Homebrew package names that are not installed on work machines (personal
# apps; licensing/policy). Install scripts pass each package individually
# through should_install_app, so adding a name here takes effect on the next
# run without touching the scripts.
WORK_MACHINE_SKIP_APPS=(
    brave-browser duckduckgo spotify  # install/media.sh
    balenaetcher google-gemini notion # install/productivity.sh
    grok-bot proton-drive proton-mail raycast
    standard-notes steam
    postman                      # install/dev.sh
    protonvpn proton-pass signal # install/security.sh
    # proton-drive also gates the official Proton Drive CLI in
    # install/security.sh (same identifier as the desktop cask above).
)

# is_work_machine = exit 0 iff ~/.machine_work exists; an absent file means
# the machine is personal and everything installs as before.
is_work_machine() {
    [[ -f "$HOME/.machine_work" ]]
}

# should_install_app APP = exit 0 when APP should be installed on this
# machine. On a work machine, an app on the central skip list logs a plain
# informational line (never [ERROR], so the CI error-log judging is
# unaffected) and returns 1.
should_install_app() {
    local app="$1"
    local skipped

    if is_work_machine; then
        for skipped in "${WORK_MACHINE_SKIP_APPS[@]}"; do
            if [[ "$app" == "$skipped" ]]; then
                echo "Skipping $app (work machine)" >&2
                return 1
            fi
        done
    fi
    return 0
}
