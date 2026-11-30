#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe_retry brew install --cask balenaetcher bruno google-chrome google-gemini keepassxc notion proton-drive proton-mail
# flameshot was disabled upstream on 2026-09-01 (fails the macOS Gatekeeper
# check), so brew refuses to install it; re-add if the cask is resurrected.
# libreoffice fails on its own line because documentfoundation occasionally
# re-uploads a stable DMG, leaving the cask's sha256 stale until Homebrew
# bumps it; the CI error-log check tolerates that self-healing failure.
run_safe_retry brew install --cask libreoffice
# zoom's package postinstall auto-launches the app; when brew cannot quit it
# (no Apple Events permission on CI runners) the command exits non-zero even
# though the install succeeded, so it fails on its own line.
run_safe_retry brew install --cask zoom
run_safe_retry brew install raycast
