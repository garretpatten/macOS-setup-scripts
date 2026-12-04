#!/bin/bash

expand_home_path() {
    local path="$1"

    if [[ "${path:0:1}" != "~" ]]; then
        printf '%s' "$path"
        return 0
    fi
    if [[ "$path" == "~" ]]; then
        printf '%s' "$HOME"
    elif [[ "${path:1:1}" == "/" ]]; then
        printf '%s/%s' "$HOME" "${path:2}"
    else
        printf '%s' "$path"
    fi
}

# Machine-kind gate shared with the install scripts: is_work_machine lives in
# lib/machine.sh and is sourced here so the provisioning functions below can
# branch on it. On work machines provisioning diverges: the clone's githooks
# are never linked (MDM or company tooling deploys and owns them), the
# opencode/npmrc work variants are linked instead of the personal files, and
# opencode skills link per-entry so machine-local work skills survive.
# shellcheck source=machine.sh
source "$(dirname "${BASH_SOURCE[0]}")/machine.sh"

# dotfiles_root = resolve the checkout that $HOME symlinks must point at: a
# proper clone of the dotfiles repository at ~/Projects/dotfiles. A missing
# clone is created from the canonical repository URL. Overrides are for
# tests: DOTFILES_REPO swaps the source, DOTFILES_HOME the destination.
dotfiles_root() {
    local clone="${DOTFILES_HOME:-$HOME/Projects/dotfiles}"
    local repo="${DOTFILES_REPO:-https://github.com/garretpatten/dotfiles.git}"

    if [[ ! -d "$clone" ]]; then
        mkdir -p "$(dirname "$clone")"
        echo "==> Cloning dotfiles into $clone..." >&2
        git clone "$repo" "$clone" >&2 || return 1
    fi
    printf '%s' "$clone"
}

# ensure_dotfiles_clone = make sure the standalone dotfiles clone exists
# before config steps run, init its pinned submodules (obsidian-skills), and
# record the path in ~/.dotfiles_path for home/.zshrc. Orchestrators call
# this up front so leaf scripts can rely on the clone being present.
ensure_dotfiles_clone() {
    local clone
    clone="$(dotfiles_root)" || return 1
    if ! git -C "$clone" submodule update --init --recursive >/dev/null 2>&1; then
        echo "WARN: could not init dotfiles submodules in $clone" >&2
    fi
    printf '%s\n' "$clone" >"$HOME/.dotfiles_path"
}

copy_dotfile_file() {
    local rel_src="$1"
    local dest root src
    dest="$(expand_home_path "$2")"
    root="$(dotfiles_root)" || return 1
    src="$root/$rel_src"

    [[ -f "$dest" ]] && return 0
    mkdir -p "$(dirname "$dest")"
    cp "$src" "$dest"
}

# link_dotfile_file REL_SRC DEST = symlink a manifest `link` entry from the
# clone so pulls flow straight through to the machine. An existing non-link
# destination is backed up; an already-correct link is left alone.
link_dotfile_file() {
    local rel_src="$1"
    local dest root src
    dest="$(expand_home_path "$2")"
    root="$(dotfiles_root)" || return 1
    src="$root/$rel_src"

    if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]]; then
        return 0
    fi
    if [[ -e "$dest" && ! -L "$dest" ]]; then
        mv "$dest" "${dest}.dotfiles-bak-$(date +%Y%m%d%H%M%S)"
    fi
    mkdir -p "$(dirname "$dest")"
    ln -sfn "$src" "$dest"
}

# Whole-dir symlink targets for state-free config dirs. Hybrid apps (runtime
# state or per-OS entry files) are linked separately: opencode via
# link_opencode_hybrid, ghostty via link_ghostty_hybrid.
XDG_LINK_SKIP_DIRS=(ghostty opencode)

# Symlink <dotfiles clone>/config/<app>/ → ~/.config/<app>/ for every app
# except the hybrids (replaces dotfiles setup.sh --link-xdg-config).
link_dotfiles_xdg_config_dirs() {
    local root config_dir
    root="$(dotfiles_root)" || return 1
    config_dir="$root/config"
    [[ -d "$config_dir" ]] || return 0

    shopt -s nullglob
    local xdg="${XDG_CONFIG_HOME:-$HOME/.config}"
    mkdir -p "$xdg"

    local dir name src_abs target bak excluded skip failed=0
    for dir in "$config_dir/"*/; do
        [[ -d "$dir" ]] || continue
        name="$(basename "${dir%/}")"
        # Work machines: hooks are deployed and owned by MDM/company tooling;
        # never link the clone's githooks there.
        if [[ "$name" == "githooks" ]] && is_work_machine; then
            continue
        fi
        skip=0
        for excluded in "${XDG_LINK_SKIP_DIRS[@]}"; do
            if [[ "$name" == "$excluded" ]]; then
                skip=1
                break
            fi
        done
        if [[ "$skip" -eq 1 ]]; then
            continue
        fi
        src_abs="$(cd "${dir%/}" && pwd)"
        target="${xdg}/${name}"

        if [[ -e "$target" || -L "$target" ]] && [[ ! -L "$target" ]]; then
            bak="${target}.dotfiles-bak-$(date +%Y%m%d%H%M%S)"
            printf '%s exists; moving to %s\n' "$target" "$bak" >&2
            mv "$target" "$bak" || failed=1
        fi

        if [[ "$(readlink "$target" 2>/dev/null)" == "$src_abs" ]]; then
            continue
        fi

        ln -sfn "$src_abs" "$target"
    done
    shopt -u nullglob
    [[ "$failed" -eq 0 ]]
}

# opencode writes runtime state (cli.json updates, package files) into its
# config dir, so the dir stays real and only config entries link into the
# clone. A whole-dir symlink from an earlier layout is removed first.
# Work machines (~/.machine_work) link the opencode.work.jsonc variant as
# opencode.jsonc (never falling back to the personal config when the variant
# is missing) and keep a real skills dir with each clone skill linked
# per-entry, so machine-local work skills survive; personal machines symlink
# the whole skills dir.
link_opencode_hybrid() {
    local root xdg name src target entry failed=0
    root="$(dotfiles_root)" || return 1
    xdg="${XDG_CONFIG_HOME:-$HOME/.config}"

    if [[ -L "$xdg/opencode" ]]; then
        rm "$xdg/opencode"
    fi
    mkdir -p "$xdg/opencode"
    for name in AGENTS.md commands opencode.jsonc cli.json; do
        src="$root/config/opencode/$name"
        if [[ "$name" == "opencode.jsonc" ]] && is_work_machine; then
            if [[ -e "$root/config/opencode/opencode.work.jsonc" ]]; then
                src="$root/config/opencode/opencode.work.jsonc"
            else
                echo "WARN: work machine without $root/config/opencode/opencode.work.jsonc; leaving $xdg/opencode/opencode.jsonc untouched" >&2
                continue
            fi
        fi
        target="$xdg/opencode/$name"
        if [[ ! -e "$src" ]]; then
            echo "WARN: missing $src; skipping" >&2
            continue
        fi
        if [[ -L "$target" && "$(readlink "$target")" == "$src" ]]; then
            continue
        fi
        if [[ -e "$target" && ! -L "$target" ]]; then
            mv "$target" "${target}.dotfiles-bak-$(date +%Y%m%d%H%M%S)"
        fi
        ln -sfn "$src" "$target" || failed=1
    done

    if is_work_machine; then
        # Real skills dir: machine-local work skills stay put and each clone
        # skill links in individually.
        if [[ -L "$xdg/opencode/skills" ]]; then
            rm "$xdg/opencode/skills"
        fi
        mkdir -p "$xdg/opencode/skills"
        for entry in "$root/config/opencode/skills"/*; do
            [[ -e "$entry" ]] || continue
            name="$(basename "$entry")"
            target="$xdg/opencode/skills/$name"
            if [[ -L "$target" && "$(readlink "$target")" == "$entry" ]]; then
                continue
            fi
            if [[ -e "$target" && ! -L "$target" ]]; then
                mv "$target" "${target}.dotfiles-bak-$(date +%Y%m%d%H%M%S)"
            fi
            ln -sfn "$entry" "$target" || failed=1
        done
    else
        src="$root/config/opencode/skills"
        target="$xdg/opencode/skills"
        if [[ ! -e "$src" ]]; then
            echo "WARN: missing $src; skipping" >&2
        elif [[ ! (-L "$target" && "$(readlink "$target")" == "$src") ]]; then
            if [[ -e "$target" && ! -L "$target" ]]; then
                mv "$target" "${target}.dotfiles-bak-$(date +%Y%m%d%H%M%S)"
            fi
            ln -sfn "$src" "$target" || failed=1
        fi
    fi
    return "$failed"
}

# ghostty has no conditional includes and the dotfiles clone ships no config
# entry file (base.conf + per-OS variants only), so per-OS selection happens
# here: keep a real dir with a generated entry that config-file-includes
# base.conf plus the OS variant, and a themes symlink for the custom palette.
link_ghostty_hybrid() {
    local root xdg variant src failed=0
    root="$(dotfiles_root)" || return 1
    xdg="${XDG_CONFIG_HOME:-$HOME/.config}"

    case "$(uname -s)" in
    Darwin) variant=macos.conf ;;
    *) variant=linux.conf ;;
    esac

    if [[ -L "$xdg/ghostty" ]]; then
        rm "$xdg/ghostty"
    fi
    mkdir -p "$xdg/ghostty"
    printf 'config-file = %s/config/ghostty/base.conf\nconfig-file = %s/config/ghostty/%s\n' \
        "$root" "$root" "$variant" >"$xdg/ghostty/config" || failed=1

    src="$root/config/ghostty/themes"
    if [[ -L "$xdg/ghostty/themes" && "$(readlink "$xdg/ghostty/themes")" == "$src" ]]; then
        return "$failed"
    fi
    if [[ -e "$xdg/ghostty/themes" && ! -L "$xdg/ghostty/themes" ]]; then
        mv "$xdg/ghostty/themes" "$xdg/ghostty/themes.dotfiles-bak-$(date +%Y%m%d%H%M%S)"
    fi
    ln -sfn "$src" "$xdg/ghostty/themes" || failed=1
    return "$failed"
}

# tmux reads ~/.config/tmux/tmux.conf via the Tier-1 symlink. A ~/.tmux.conf
# shim from an earlier layout would shadow it, so back it up out of the way
# when present.
remove_tmux_shim() {
    local shim="$HOME/.tmux.conf"
    if [[ -f "$shim" && ! -L "$shim" ]]; then
        mv "$shim" "${shim}.dotfiles-bak-$(date +%Y%m%d%H%M%S)"
    fi
}

# ~/.machine_work gates the synced work layer (config/zsh/work.zsh): the
# dotfiles home/.zshrc sources it only where the flag exists. Machine
# identity is machine-local, so provisioning asks rather than guessing: an
# existing flag is refreshed (touch) without prompting, a missing one
# prompts on interactive runs (default: not a work machine), and CI or any
# other non-interactive run never creates it. Nothing ever removes it.
ensure_machine_work_flag() {
    local flag="$HOME/.machine_work"
    if [[ -e "$flag" ]]; then
        touch "$flag"
        return 0
    fi
    # The prompt and the answer use /dev/tty so the 2>> redirection used by
    # the calling scripts cannot swallow the question.
    if [[ ! -t 0 ]]; then
        return 0
    fi
    local answer
    printf 'Is this the work machine? (creates ~/.machine_work) [y/N] ' >/dev/tty 2>/dev/null || return 0
    read -r answer </dev/tty 2>/dev/null || return 0
    apply_machine_work_answer "$answer"
}

# apply_machine_work_answer ANSWER = create ~/.machine_work for an
# affirmative answer; any other answer leaves the machine untouched.
apply_machine_work_answer() {
    case "$1" in
    y | Y | yes | Yes) touch "$HOME/.machine_work" ;;
    esac
}

# checksum_sha256 FILE = print the file's sha256 digest. macOS hosts ship
# shasum but not sha256sum; Linux hosts (and the bats runners) the reverse.
checksum_sha256() {
    if command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        sha256sum "$1" | awk '{print $1}'
    fi
}

# download_dotfile_url URL SHA256 DEST = download a manifest `url` entry into
# DEST (after ~ expansion), verifying its sha256. A matching destination is
# left untouched; a missing or corrupted one is replaced with the pinned
# content so provisioning stays reproducible. Used for assets that live in
# their own repository (garretpatten/wallpapers) instead of the dotfiles
# clone.
download_dotfile_url() {
    local url="$1"
    local expected="$2"
    local dest actual tmp
    dest="$(expand_home_path "$3")"

    if [[ -f "$dest" ]]; then
        actual="$(checksum_sha256 "$dest")"
        if [[ "$actual" == "$expected" ]]; then
            return 0
        fi
        echo "WARN: $dest does not match the pinned checksum; re-downloading" >&2
    fi

    mkdir -p "$(dirname "$dest")"
    tmp="$(mktemp "${TMPDIR:-/tmp}/dotfiles-url.XXXXXX")"
    if ! curl -fsSL --retry 5 --retry-delay 2 --retry-max-time 30 --retry-all-errors "$url" -o "$tmp"; then
        rm -f "$tmp"
        echo "ERROR: download of $url failed" >&2
        return 1
    fi
    actual="$(checksum_sha256 "$tmp")"
    if [[ "$actual" != "$expected" ]]; then
        rm -f "$tmp"
        echo "ERROR: download of $url failed checksum verification" >&2
        return 1
    fi
    mv "$tmp" "$dest"
    chmod 644 "$dest"
}

install_dotfiles_from_manifest() {
    local manifest="$1"
    local line kind arg1 arg2 arg3
    local failed=0

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ -z "${line// /}" ]] && continue

        read -r kind arg1 arg2 arg3 <<<"$line"
        case "$kind" in
        file)
            copy_dotfile_file "$arg1" "$arg2" || failed=1
            ;;
        link)
            link_dotfile_file "$arg1" "$arg2" || failed=1
            ;;
        url)
            download_dotfile_url "$arg1" "$arg2" "$arg3" || failed=1
            ;;
        link-personal)
            if ! is_work_machine; then
                link_dotfile_file "$arg1" "$arg2" || failed=1
            fi
            ;;
        link-work)
            if is_work_machine; then
                link_dotfile_file "$arg1" "$arg2" || failed=1
            fi
            ;;
        esac
    done <"$manifest"

    [[ "$failed" -eq 0 ]]
}

# Daily dotfiles sync: machines converge by pulling the standalone clone
# with a per-OS user-level scheduler owned by this repository — never by
# re-provisioning. The LaunchAgent label is also used by the sync job and
# by validate-config.sh's installed/loaded assertions.
DOTFILES_SYNC_LABEL="com.garretpatten.dotfiles-sync"

# install_dotfiles_sync_agent = write the daily-sync LaunchAgent plist
# (com.garretpatten.dotfiles-sync) into ~/Library/LaunchAgents and (re)load
# it via launchctl bootstrap, so a plain `git pull` of the clone keeps the
# machine current. The plist runs the config/dotfiles-sync.sh job that
# lives next to this library and points launchd's captured output at the
# same state log the job writes. Idempotent: re-running rewrites the plist
# and reloads the agent. CI skips the launchctl calls (MACOS_SETUP_CI,
# like colima start): hosted runners cannot rely on a user GUI session, so
# only the plist file is asserted there.
install_dotfiles_sync_agent() {
    local script log_dir log_file plist uid
    script="$(cd "$(dirname "${BASH_SOURCE[0]}")/../config" 2>/dev/null && pwd)/dotfiles-sync.sh"
    if [[ ! -f "$script" ]]; then
        echo "WARN: missing $script; the daily dotfiles sync agent is not installed" >&2
        return 1
    fi
    log_dir="${XDG_STATE_HOME:-$HOME/.local/state}"
    log_file="$log_dir/dotfiles-sync.log"
    if ! mkdir -p "$HOME/Library/LaunchAgents" "$log_dir"; then
        echo "WARN: cannot create $HOME/Library/LaunchAgents" >&2
        return 1
    fi
    plist="$HOME/Library/LaunchAgents/$DOTFILES_SYNC_LABEL.plist"

    printf '%s\n' \
        '<?xml version="1.0" encoding="UTF-8"?>' \
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
        '<plist version="1.0">' \
        '<dict>' \
        '    <key>Label</key>' \
        "    <string>$DOTFILES_SYNC_LABEL</string>" \
        '    <key>ProgramArguments</key>' \
        '    <array>' \
        '        <string>/bin/bash</string>' \
        "        <string>$script</string>" \
        '    </array>' \
        '    <key>StartCalendarInterval</key>' \
        '    <dict>' \
        '        <key>Hour</key>' \
        '        <integer>12</integer>' \
        '        <key>Minute</key>' \
        '        <integer>0</integer>' \
        '    </dict>' \
        '    <key>StandardOutPath</key>' \
        "    <string>$log_file</string>" \
        '    <key>StandardErrorPath</key>' \
        "    <string>$log_file</string>" \
        '</dict>' \
        '</plist>' >"$plist"

    if [[ -n "${MACOS_SETUP_CI:-}" ]]; then
        return 0
    fi
    uid="$(id -u)"
    # bootout first so an updated plist reloads cleanly; failing because
    # the agent is not loaded yet is expected and ignored.
    launchctl bootout "gui/$uid/$DOTFILES_SYNC_LABEL" >/dev/null 2>&1 || true
    if ! launchctl bootstrap "gui/$uid" "$plist"; then
        echo "WARN: launchctl bootstrap failed for $plist" >&2
        return 1
    fi
    return 0
}
