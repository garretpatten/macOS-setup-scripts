#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# In CI (MACOS_SETUP_CI) the workflow runs an explicit `brew update` before
# the setup run, so skip the end-of-run refresh here: `brew upgrade` re-pours
# the runner image's outdated preinstalled formulae (pure waste for wiring
# validation) and `brew cleanup` deletes the Homebrew download cache.
if [[ -z "${MACOS_SETUP_CI:-}" ]]; then
    run_safe_retry brew update
    run_safe_retry brew upgrade
    run_safe brew cleanup
fi

if command -v tldr >/dev/null 2>&1; then
    run_safe tldr --update
fi
