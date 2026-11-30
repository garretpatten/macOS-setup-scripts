#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe_retry brew update
run_safe_retry brew upgrade
run_safe brew cleanup

if command -v tldr >/dev/null 2>&1; then
    run_safe tldr --update
fi
