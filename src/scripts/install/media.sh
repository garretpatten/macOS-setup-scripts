#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe brew install --cask brave-browser duckduckgo spotify vlc
run_safe brew install gstreamer
