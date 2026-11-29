#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe brew install --cask balenaetcher bruno flameshot google-chrome google-gemini keepassxc libreoffice notion proton-drive proton-mail zoom
run_safe brew install raycast
