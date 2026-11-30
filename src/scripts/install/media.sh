#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe_retry brew install --cask brave-browser duckduckgo spotify vlc
run_safe_retry brew install gstreamer
