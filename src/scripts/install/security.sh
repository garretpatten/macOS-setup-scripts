#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe brew install --cask 1password 1password-cli
run_safe brew install openvpn
run_safe brew install --cask proton-pass protonvpn signal
run_safe brew install exiftool nmap
run_safe brew install --cask burp-suite
run_safe brew install --cask zap

run_safe bash -c 'curl -fsSL https://proton.me/download/pass-cli/install.sh | bash'

ensure_directory "$HOME/Hacking"

if [[ ! -d "$HOME/Hacking/PayloadsAllTheThings" ]]; then
    run_safe git clone https://github.com/swisskyrepo/PayloadsAllTheThings "$HOME/Hacking/PayloadsAllTheThings"
fi

if [[ ! -d "$HOME/Hacking/SecLists" ]]; then
    run_safe git clone https://github.com/danielmiessler/SecLists "$HOME/Hacking/SecLists"
fi
