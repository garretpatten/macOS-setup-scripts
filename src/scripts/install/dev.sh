#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# shellcheck source=../lib/machine.sh
source "$(dirname "$0")/../lib/machine.sh"

# Smoke profile: keep one formula line, one cask, the src-cli tap, and the
# nvm curl|bash installer so every install mechanism stays exercised; the
# heavy language runtimes, containers, and extra tooling run only in full
# mode. The opencode curl|bash installer below also runs in smoke mode:
# validate-config.sh hard-checks its binary.
if [[ -n "${SMOKE_MODE:-}" ]]; then
    run_safe_retry brew install node gh neovim shellcheck
    run_safe_retry brew install --cask visual-studio-code
else
    run_safe_retry brew install node python@3.12 ruby go colima docker docker-compose gh neovim podman \
        semgrep shellcheck tree-sitter tree-sitter-cli angular-cli \
        bash-language-server lua-language-server pyright typescript-language-server yaml-language-server \
        php composer lua luarocks openjdk julia containerd lazydocker
    # Per-package work-machine gate (src/scripts/lib/machine.sh): skipped apps
    # are dropped from the brew line instead of skipping whole lines.
    dev_casks=(ollama postman visual-studio-code)
    installable=()
    for app in "${dev_casks[@]}"; do
        if should_install_app "$app"; then
            installable+=("$app")
        fi
    done
    if ((${#installable[@]} > 0)); then
        run_safe_retry brew install --cask "${installable[@]}"
    fi
fi
# The sourcegraph/app tap and the homebrew-core src-cli formula are gone;
# sourcegraph/src-cli/src-cli is Sourcegraph's documented tap.
run_safe_retry brew install sourcegraph/src-cli/src-cli

if [[ -z "${SMOKE_MODE:-}" ]]; then
    if [[ ! -e /Library/Java/JavaVirtualMachines/openjdk.jdk ]]; then
        run_safe sudo ln -sfn "$(brew --prefix openjdk)/libexec/openjdk.jdk" /Library/Java/JavaVirtualMachines/openjdk.jdk
    fi
fi

run_safe bash -c 'curl -sSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash'

if [[ -z "${SMOKE_MODE:-}" ]]; then
    run_safe npm install -g @vue/cli

    if [[ ! -f "$HOME/.cargo/env" ]]; then
        run_safe bash -c 'curl --proto =https --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y'
    fi

    if ! command -v cursor >/dev/null 2>&1; then
        run_safe bash -c 'curl -fsSL https://cursor.com/install | bash'
    fi

    if command -v gem >/dev/null 2>&1; then
        run_safe gem install --user-install solargraph
    fi
fi

# opencode CLI (curl|bash installer; PATH arrives via the dotfiles .zshrc
# once the clone link is in place). Runs in every profile — validate-config.sh
# hard-checks the binary, so smoke CI provisions it too. Skipped when the
# binary is already present: the installer is a plain network fetch, and the
# CLI manages its own upgrades.
if [[ ! -x "$HOME/.opencode/bin/opencode" ]]; then
    run_safe bash -c 'curl -fsSL https://opencode.ai/install | bash'
fi

# Clone every non-archived garretpatten repository (dotfiles included) into
# ~/Projects by delegating to git-scripts/clone-all.sh from system-scripts,
# bootstrapped on demand, so this repo never maintains a repository list.
# The wrapper pins GITHUB_USERNAME so provisioning never blocks on a
# prompt; an exported GITHUB_TOKEN unlocks private repositories. Best-effort
# like the other installs: clone-all logs per-repo failures itself, so a
# failed run (hosted runners have no credentials for private repos) is
# reported without aborting the rest of provisioning. Skipped in smoke mode:
# hosted runners have no credentials, so it is a guaranteed tolerated-failure
# path that would burn smoke minutes and API rate limits.
if [[ -z "${SMOKE_MODE:-}" ]]; then
    # shellcheck source=../lib/projects.sh
    source "$(dirname "$0")/../lib/projects.sh"
    run_safe run_clone_all
fi
