#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe_retry brew install jandedobbeleer/oh-my-posh/oh-my-posh
run_safe_retry brew install ghostty zsh tmux zsh-autosuggestions zsh-syntax-highlighting
if [[ -n "${SMOKE_MODE:-}" ]]; then
    # Smoke profile: one font cask keeps the cask mechanism exercised.
    run_safe_retry brew install --cask font-fira-code
else
    run_safe_retry brew install --cask font-awesome-terminal-fonts font-fira-code font-meslo-lg-nerd-font font-powerline-symbols font-symbols-only-nerd-font
fi
