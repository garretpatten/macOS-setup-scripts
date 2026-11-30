#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# shellcheck source=../lib/machine.sh
source "$(dirname "$0")/../lib/machine.sh"

# Per-package work-machine gate (src/scripts/lib/machine.sh): skipped apps
# are dropped from the brew line instead of skipping whole lines.
media_casks=(brave-browser duckduckgo spotify vlc)
installable=()
for app in "${media_casks[@]}"; do
    if should_install_app "$app"; then
        installable+=("$app")
    fi
done
if ((${#installable[@]} > 0)); then
    run_safe_retry brew install --cask "${installable[@]}"
fi
run_safe_retry brew install gstreamer
