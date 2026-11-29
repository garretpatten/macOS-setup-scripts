#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe_retry brew install --cask balenaetcher bruno flameshot google-chrome google-gemini keepassxc libreoffice notion proton-drive proton-mail
# zoom's package postinstall auto-launches the app; when brew cannot quit it
# (no Apple Events permission on CI runners) the command exits non-zero even
# though the install succeeded, so it fails on its own line.
run_safe_retry brew install --cask zoom
run_safe_retry brew install raycast
