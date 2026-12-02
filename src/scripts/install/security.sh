#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

# shellcheck source=../lib/machine.sh
source "$(dirname "$0")/../lib/machine.sh"

# Official Proton Drive CLI release pins. Bump PROTON_DRIVE_CLI_VERSION and
# both SHA-512 sums together from:
# https://proton.me/download/drive/cli/index.html
PROTON_DRIVE_CLI_VERSION="0.9.0"
PROTON_DRIVE_CLI_SHA512_DARWIN_ARM64="3f4125de5e41dcc7f4e0e07e8d60737aa18f35c6ecc1ba3fce47ea97b331857eefaf88e74671135af57122d4cb5439b817ec528f8df383550ac7810aeaf0217b"
PROTON_DRIVE_CLI_SHA512_DARWIN_X64="a9fc830f38b680ef537fd92db75e1d6e345374f977efa523b145ccc7ec98570756f6ca32378d1bad6a84c9542f24ef43a63c6ec956e5dda9ca731b60b001a6e6"

# SHA-512 of a file as a bare hex digest. macOS provides shasum; Linux CI
# unit-test stubs and some hosts provide sha512sum as a fallback.
file_sha512() {
    local file="$1"

    if command -v shasum >/dev/null 2>&1; then
        shasum -a 512 "$file" | awk '{print $1}'
    elif command -v sha512sum >/dev/null 2>&1; then
        sha512sum "$file" | awk '{print $1}'
    else
        return 1
    fi
}

# Download the official macOS proton-drive binary, verify its published
# SHA-512, and install it onto PATH. Never runs `proton-drive auth login`;
# sign-in is left to the user. Idempotent: a dest whose digest already
# matches the pin is left in place. PROTON_DRIVE_INSTALL_DIR overrides the
# destination directory (unit tests use a sandbox path).
install_proton_drive_cli() {
    local arch checksum url tmp dest_dir dest actual

    case "$(uname -m)" in
    arm64 | aarch64)
        arch="darwin-arm64"
        checksum="$PROTON_DRIVE_CLI_SHA512_DARWIN_ARM64"
        ;;
    x86_64 | amd64)
        arch="darwin-x64"
        checksum="$PROTON_DRIVE_CLI_SHA512_DARWIN_X64"
        ;;
    *)
        log_error "Unsupported architecture for Proton Drive CLI: $(uname -m)"
        return 0
        ;;
    esac

    dest_dir="${PROTON_DRIVE_INSTALL_DIR:-/usr/local/bin}"
    dest="$dest_dir/proton-drive"

    if [[ -x "$dest" ]]; then
        actual="$(file_sha512 "$dest" || true)"
        if [[ -n "$actual" && "$actual" == "$checksum" ]]; then
            echo "Proton Drive CLI ${PROTON_DRIVE_CLI_VERSION} already installed at $dest"
            echo "Sign in later with: proton-drive auth login"
            return 0
        fi
    fi

    tmp="$(mktemp)"
    url="https://proton.me/download/drive/cli/${PROTON_DRIVE_CLI_VERSION}/${arch}/proton-drive"
    if ! curl -fsSL "$url" -o "$tmp"; then
        log_error "Failed to download Proton Drive CLI from $url"
        rm -f "$tmp"
        return 0
    fi

    actual="$(file_sha512 "$tmp" || true)"
    if [[ -z "$actual" ]]; then
        log_error "Neither shasum nor sha512sum is available to verify Proton Drive CLI"
        rm -f "$tmp"
        return 0
    fi
    if [[ "$actual" != "$checksum" ]]; then
        log_error "SHA-512 mismatch for Proton Drive CLI ${PROTON_DRIVE_CLI_VERSION} ($arch)"
        rm -f "$tmp"
        return 0
    fi

    chmod +x "$tmp"
    ensure_directory "$dest_dir"
    if ! sudo install -m 755 "$tmp" "$dest"; then
        log_error "Failed to install Proton Drive CLI to $dest"
        rm -f "$tmp"
        return 0
    fi
    rm -f "$tmp"

    echo "Installed Proton Drive CLI ${PROTON_DRIVE_CLI_VERSION} to $dest"
    echo "Sign in later with: proton-drive auth login"
}

if [[ -n "${SMOKE_MODE:-}" ]]; then
    # Smoke profile: one formula and one cask keep the pour mechanisms
    # exercised without the heavy security suites; the ~/Hacking clones are
    # multi-GB (SecLists alone is ~3.6 GB).
    run_safe_retry brew install nmap
    if should_install_app signal; then
        run_safe_retry brew install --cask signal
    fi
else
    run_safe_retry brew install --cask 1password 1password-cli
    run_safe_retry brew install openvpn
    # Standalone Tailscale GUI (tailscale-app). Do not use the CLI-only
    # formula `tailscale` or the retired cask name `tailscale`. Installed
    # unconditionally, including on work machines; leave login to the user
    # (the app, or `tailscale up` after CLI integration is enabled).
    run_safe_retry brew install --cask tailscale-app
    # Per-package work-machine gate (src/scripts/lib/machine.sh): skipped apps
    # are dropped from the brew line instead of skipping whole lines.
    consumer_casks=(proton-pass protonvpn signal)
    installable=()
    for app in "${consumer_casks[@]}"; do
        if should_install_app "$app"; then
            installable+=("$app")
        fi
    done
    if ((${#installable[@]} > 0)); then
        run_safe_retry brew install --cask "${installable[@]}"
    fi
    run_safe_retry brew install exiftool nmap
    run_safe_retry brew install --cask burp-suite
    # The zap cask (Zed Attack Proxy) was disabled upstream on 2026-09-01 — it
    # does not pass the macOS Gatekeeper check, so brew refuses to install it.
    # Re-add a direct download from https://github.com/zaproxy/zaproxy/releases
    # if the cask is not resurrected.

    # The Proton Pass CLI install script is gated by the same proton-pass
    # identifier as the cask: skipped on work machines (licensing/policy).
    if should_install_app proton-pass; then
        run_safe bash -c 'curl -fsSL https://proton.me/download/pass-cli/install.sh | bash'
    fi

    # Official Proton Drive CLI (not the proton-drive desktop-app cask).
    # Gated by the existing proton-drive identifier, the same work-machine
    # skip already used for the desktop app in install/productivity.sh.
    if should_install_app proton-drive; then
        install_proton_drive_cli
    fi

    ensure_directory "$HOME/Hacking"

    # Shallow, single-branch clones with GIT_TERMINAL_PROMPT=0 (the pattern
    # config/tmux-plugins.sh uses): SecLists alone is a ~3.6 GB repository,
    # so a full-history clone wastes minutes on every run.
    if [[ ! -d "$HOME/Hacking/PayloadsAllTheThings" ]]; then
        run_safe env GIT_TERMINAL_PROMPT=0 git clone --depth 1 --single-branch https://github.com/swisskyrepo/PayloadsAllTheThings "$HOME/Hacking/PayloadsAllTheThings"
    fi

    if [[ ! -d "$HOME/Hacking/SecLists" ]]; then
        run_safe env GIT_TERMINAL_PROMPT=0 git clone --depth 1 --single-branch https://github.com/danielmiessler/SecLists "$HOME/Hacking/SecLists"
    fi
fi
