#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# shellcheck source=../lib/machine.sh
source "$(dirname "$0")/../lib/machine.sh"

# Per-package work-machine gate (src/scripts/lib/machine.sh): skipped apps
# are dropped from the brew line instead of skipping whole lines.
productivity_casks=(
    balenaetcher bruno google-chrome google-gemini grok-bot keepassxc
    notion obsidian proton-drive proton-mail standard-notes steam
)
# Smoke profile: keep google-chrome (the workflow verifies its app bundle)
# without the rest.
if [[ -n "${SMOKE_MODE:-}" ]]; then
    productivity_casks=(google-chrome)
fi
installable=()
for app in "${productivity_casks[@]}"; do
    if should_install_app "$app"; then
        installable+=("$app")
    fi
done
if ((${#installable[@]} > 0)); then
    run_safe_retry brew install --cask "${installable[@]}"
fi
# flameshot was disabled upstream on 2026-09-01 (fails the macOS Gatekeeper
# check), so brew refuses to install it; re-add if the cask is resurrected.
# libreoffice fails on its own line because documentfoundation occasionally
# re-uploads a stable DMG, leaving the cask's sha256 stale until Homebrew
# bumps it; the CI error-log check tolerates that self-healing failure.
if [[ -z "${SMOKE_MODE:-}" ]]; then
    run_safe_retry brew install --cask libreoffice
fi
# zoom's package postinstall auto-launches the app; when brew cannot quit it
# (no Apple Events permission on CI runners) the command exits non-zero even
# though the install succeeded, so it fails on its own line.
run_safe_retry brew install --cask zoom
if should_install_app raycast; then
    run_safe_retry brew install raycast
fi
