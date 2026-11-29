#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# rmdir only removes empty defaults (a non-empty directory is user data to
# keep), so a failure is the intended no-op and must stay silent.
rmdir "$HOME/Music" 2>>"$ERROR_LOG_FILE" || true
rmdir "$HOME/Public" 2>>"$ERROR_LOG_FILE" || true
rmdir "$HOME/Templates" 2>>"$ERROR_LOG_FILE" || true
run_safe mkdir -p "$HOME/AppImages" "$HOME/Books" "$HOME/Games" "$HOME/Hacking" "$HOME/Projects/opensource" "$HOME/Projects/personal"
if [[ -d "$HOME/Scripts" ]]; then
    run_safe chmod 755 "$HOME/Scripts"
fi
if [[ -d "$HOME/Hacking" ]]; then
    run_safe chmod 700 "$HOME/Hacking"
fi
