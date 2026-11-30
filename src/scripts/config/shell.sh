#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# On a real Mac a chsh failure means the login shell was not changed, so it
# must surface as an error; the CI error-log check tolerates it because chsh
# can never succeed non-interactively on a GitHub-hosted runner.
run_safe chsh -s "$(command -v zsh)"
run_safe sudo chsh -s "$(command -v zsh)"
