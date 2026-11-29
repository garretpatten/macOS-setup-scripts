#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

run_safe brew update
run_safe brew upgrade
run_safe brew cleanup

if command -v tldr >/dev/null 2>&1; then
    run_safe tldr --update
fi
