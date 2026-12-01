#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# shellcheck source=../lib/machine.sh
source "$(dirname "$0")/../lib/machine.sh"

if [[ -n "${SMOKE_MODE:-}" ]]; then
    # Smoke profile: one formula and one cask keep the pour mechanisms
    # exercised without the heavy security suites; the ~/Hacking clones are
    # multi-GB (SecLists alone is ~3.6 GB).
    run_safe_retry brew install nmap
    if should_install_app signal; then
        run_safe_retry brew install --cask signal
    fi
else
    run_safe_retry brew install --cask 1password 1password-cli
    run_safe_retry brew install openvpn
    # Per-package work-machine gate (src/scripts/lib/machine.sh): skipped apps
    # are dropped from the brew line instead of skipping whole lines.
    consumer_casks=(proton-pass protonvpn signal)
    installable=()
    for app in "${consumer_casks[@]}"; do
        if should_install_app "$app"; then
            installable+=("$app")
        fi
    done
    if ((${#installable[@]} > 0)); then
        run_safe_retry brew install --cask "${installable[@]}"
    fi
    run_safe_retry brew install exiftool nmap
    run_safe_retry brew install --cask burp-suite
    # The zap cask (Zed Attack Proxy) was disabled upstream on 2026-09-01 — it
    # does not pass the macOS Gatekeeper check, so brew refuses to install it.
    # Re-add a direct download from https://github.com/zaproxy/zaproxy/releases
    # if the cask is not resurrected.

    # The Proton Pass CLI install script is gated by the same proton-pass
    # identifier as the cask: skipped on work machines (licensing/policy).
    if should_install_app proton-pass; then
        run_safe bash -c 'curl -fsSL https://proton.me/download/pass-cli/install.sh | bash'
    fi

    ensure_directory "$HOME/Hacking"

    # Shallow, single-branch clones with GIT_TERMINAL_PROMPT=0 (the pattern
    # config/tmux-plugins.sh uses): SecLists alone is a ~3.6 GB repository,
    # so a full-history clone wastes minutes on every run.
    if [[ ! -d "$HOME/Hacking/PayloadsAllTheThings" ]]; then
        run_safe env GIT_TERMINAL_PROMPT=0 git clone --depth 1 --single-branch https://github.com/swisskyrepo/PayloadsAllTheThings "$HOME/Hacking/PayloadsAllTheThings"
    fi

    if [[ ! -d "$HOME/Hacking/SecLists" ]]; then
        run_safe env GIT_TERMINAL_PROMPT=0 git clone --depth 1 --single-branch https://github.com/danielmiessler/SecLists "$HOME/Hacking/SecLists"
    fi
fi
