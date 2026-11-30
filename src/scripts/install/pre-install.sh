#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

if ! command -v brew >/dev/null 2>&1; then
    run_safe bash -c 'curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh | /bin/bash'
fi

run_safe_retry brew update
run_safe_retry brew upgrade
run_safe brew cleanup
run_safe brew analytics off

run_safe sudo rm -rf /Library/Developer/CommandLineTools/
run_safe sudo xcode-select --install
run_safe sudo xcodebuild -license accept
run_safe softwareupdate --all --install --force
