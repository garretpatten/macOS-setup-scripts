#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe_retry brew install --cask 1password 1password-cli
run_safe_retry brew install openvpn
run_safe_retry brew install --cask proton-pass protonvpn signal
run_safe_retry brew install exiftool nmap
run_safe_retry brew install --cask burp-suite
# The zap cask (Zed Attack Proxy) was disabled upstream on 2026-09-01 — it
# does not pass the macOS Gatekeeper check, so brew refuses to install it.
# Re-add a direct download from https://github.com/zaproxy/zaproxy/releases
# if the cask is not resurrected.

run_safe bash -c 'curl -fsSL https://proton.me/download/pass-cli/install.sh | bash'

ensure_directory "$HOME/Hacking"

if [[ ! -d "$HOME/Hacking/PayloadsAllTheThings" ]]; then
    run_safe git clone https://github.com/swisskyrepo/PayloadsAllTheThings "$HOME/Hacking/PayloadsAllTheThings"
fi

if [[ ! -d "$HOME/Hacking/SecLists" ]]; then
    run_safe git clone https://github.com/danielmiessler/SecLists "$HOME/Hacking/SecLists"
fi
