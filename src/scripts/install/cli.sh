#!/bin/bash

# shellcheck source=../utils.sh
source "$(dirname "$0")/../utils.sh"

if ! command -v tldr >/dev/null 2>&1; then
    run_safe_retry brew install tealdeer
fi

if [[ -z "${SMOKE_MODE:-}" ]]; then
    run_safe_retry brew install age bat btop curl eza fastfetch fd git htop jq lazygit ripgrep vim wget \
        yazi ffmpeg-full sevenzip poppler fzf zoxide resvg imagemagick-full \
        whois make unzip gcc pkgconf gstreamer
    run_safe brew link ffmpeg-full imagemagick-full -f --overwrite
else
    # Smoke profile: keep one real formula line so the pour mechanism stays
    # exercised without the heavy media/compilers. gstreamer stays in the
    # HEAVY tier: the first smoke run's timing log showed it dominates this
    # script's pour time and nothing config-side depends on it.
    run_safe_retry brew install bat ripgrep jq fzf
fi
