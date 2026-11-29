#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe brew install jandedobbeleer/oh-my-posh/oh-my-posh
run_safe brew install ghostty zsh tmux zsh-autosuggestions zsh-syntax-highlighting
run_safe brew install --cask font-awesome-terminal-fonts font-fira-code font-meslo-lg-nerd-font font-powerline-symbols font-symbols-only-nerd-font
