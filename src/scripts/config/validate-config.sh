#!/bin/bash

# Assert the dotfiles tier model and the 7-day package supply-chain cooldown
# configs (garretpatten/dotfiles#51): sources in the standalone
# ~/Projects/dotfiles clone, manifest entries so fresh installs provision
# them, and the provisioned symlinks and copies in $HOME resolving into that
# clone (Tier-1 dirs, the opencode/ghostty hybrids, home-file links). Also
# asserts the parity outcomes that provisioning writes directly: the git
# identity always-ensure settings from config/dev.sh, the bundler cooldown,
# the manifest url wallpaper asset, the opencode CLI binary, and the
# daily-sync LaunchAgent (installed and, outside CI, loaded). Reports every
# gap before exiting non-zero.

# shellcheck source=../utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/../utils.sh"
# shellcheck source=../lib/dotfiles-install.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/dotfiles-install.sh"

FAILURES=0

# Every check appends a log_error and bumps FAILURES instead of exiting on the
# first miss, so one run reports the full set of gaps.
check_cooldown_file() {
    local description="$1" path="$2" key="$3"

    if [[ ! -f "$path" ]]; then
        log_error "$description is missing: $path"
        FAILURES=$((FAILURES + 1))
        return 0
    fi
    if ! grep -q -- "$key" "$path"; then
        log_error "$description does not enable the cooldown (no '$key'): $path"
        FAILURES=$((FAILURES + 1))
    fi
}

# The manifest entry is matched as an escaped regex after the kind column.
check_manifest_entry() {
    local kind="$1" rel_src="$2" pattern="$3"

    if ! grep -Eq "^${kind}[[:space:]]+${pattern}[[:space:]]" "$MANIFEST_FILE"; then
        log_error "config/dotfiles.manifest does not $kind $rel_src"
        FAILURES=$((FAILURES + 1))
    fi
}

# Assert a path exists and resolves (through any symlink chain) into the
# dotfiles clone — Tier-1 dirs, hybrid entries, and home links.
check_clone_link() {
    local description="$1" path="$2"
    local resolved

    if [[ ! -e "$path" && ! -L "$path" ]]; then
        log_error "$description is missing: $path"
        FAILURES=$((FAILURES + 1))
        return 0
    fi
    resolved="$(readlink -f "$path" 2>/dev/null)"
    if [[ -z "$resolved" || "$resolved" != "$CLONE_ROOT"* ]]; then
        log_error "$description does not resolve into the dotfiles clone: $path"
        FAILURES=$((FAILURES + 1))
    fi
}

# Standalone dotfiles clone: ~/.dotfiles_path when provisioning wrote it,
# else the canonical ~/Projects/dotfiles.
clone_root() {
    local root
    if [[ -r "$HOME/.dotfiles_path" ]]; then
        root="$(tr -d '[:space:]' <"$HOME/.dotfiles_path")"
        if [[ -n "$root" ]]; then
            printf '%s' "$root"
            return 0
        fi
    fi
    printf '%s' "$HOME/Projects/dotfiles"
}

# The ghostty entry is generated at provision time; assert it contains
# exactly the clone base plus the OS variant and nothing else. Each
# config-file target is resolved before comparison, so a clone under a
# symlinked prefix (sandboxed test homes on macOS: /var -> /private/var)
# still compares equal — link_ghostty_hybrid writes the path exactly as
# dotfiles_root returns it.
check_ghostty_entry() {
    local entry="$XDG_CONFIG_HOME/ghostty/config"
    local content base_target variant_target

    if [[ ! -f "$entry" ]]; then
        log_error "ghostty entry is missing: $entry"
        FAILURES=$((FAILURES + 1))
        return 0
    fi
    content="$(cat "$entry")"
    base_target="$(printf '%s\n' "$content" | sed -n '1s|^config-file = \(.*\)$|\1|p')"
    variant_target="$(printf '%s\n' "$content" | sed -n '2s|^config-file = \(.*\)$|\1|p')"
    # Exactly two well-formed config-file lines, in order, and nothing else.
    if [[ -z "$base_target" || -z "$variant_target" ]] ||
        [[ "$content" != "$(printf 'config-file = %s\nconfig-file = %s' "$base_target" "$variant_target")" ]] ||
        [[ "$(readlink -f "$base_target")" != "$CLONE_ROOT/config/ghostty/base.conf" ]] ||
        [[ "$(readlink -f "$variant_target")" != "$CLONE_ROOT/config/ghostty/$GHOSTTY_VARIANT" ]]; then
        log_error "ghostty entry does not config-file-include base.conf + $GHOSTTY_VARIANT: $entry"
        FAILURES=$((FAILURES + 1))
    fi
}

CLONE_ROOT="$(clone_root)"
MANIFEST_FILE="$SCRIPT_DIR/config/dotfiles.manifest"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

case "$(uname -s)" in
Darwin) GHOSTTY_VARIANT=macos.conf ;;
*) GHOSTTY_VARIANT=linux.conf ;;
esac

# Every later check reads from the clone; a missing clone is fatal on its own.
# Resolve the root itself so a ~/.dotfiles_path entry that is a symlink (or
# otherwise non-canonical) still compares equal to the resolved link targets.
if [[ ! -d "$CLONE_ROOT" ]]; then
    log_error "dotfiles clone is missing: $CLONE_ROOT (master.sh and run-config.sh clone it on demand)"
    exit 1
fi
CLONE_ROOT="$(readlink -f "$CLONE_ROOT")"

# Git identity parity (config/dev.sh always-ensure writes). mode=exact
# compares the whole value; mode=contains matches one value inside a
# multi-valued key (the per-URL helper lists).
check_git_config() {
    local description="$1" key="$2" expected="$3" mode="${4:-exact}"
    local actual

    actual="$(git config --global --get-all "$key" 2>/dev/null || true)"
    if [[ -z "$actual" ]]; then
        log_error "$description is not set (git config --global $key)"
        FAILURES=$((FAILURES + 1))
        return 0
    fi
    if [[ "$mode" == "contains" ]]; then
        [[ "$actual" == *"$expected"* ]] && return 0
    else
        [[ "$actual" == "$expected" ]] && return 0
    fi
    log_error "$description does not match the parity value ($key: '$actual')"
    FAILURES=$((FAILURES + 1))
}

# Sources in the standalone dotfiles clone.
check_cooldown_file "npm cooldown config in the dotfiles clone" "$CLONE_ROOT/home/.npmrc" "min-release-age"
check_cooldown_file "cargo cooldown config in the dotfiles clone" "$CLONE_ROOT/home/.cargo/config.toml" "global-min-publish-age"
check_cooldown_file "pip cooldown config in the dotfiles clone" "$CLONE_ROOT/config/pip/pip.conf" "uploaded-prior-to"
check_cooldown_file "uv cooldown config in the dotfiles clone" "$CLONE_ROOT/config/uv/uv.toml" "exclude-newer"

# Manifest entries so fresh installs provision the home-file links. The npm
# cooldown link is machine-typed: the personal base, or the work variant
# (home/.npmrc.work) on ~/.machine_work machines.
if is_work_machine; then
    check_manifest_entry link-work "home/.npmrc.work" "home/\.npmrc\.work"
else
    check_manifest_entry link-personal "home/.npmrc" "home/\.npmrc"
fi
check_manifest_entry link "home/.cargo/config.toml" "home/\.cargo/config\.toml"
check_manifest_entry link "home/.zshenv" "home/\.zshenv"
check_manifest_entry file "home/.bundle/config" "home/\.bundle/config"
check_manifest_entry url "wallpaper asset" \
    "https://raw\.githubusercontent\.com/garretpatten/wallpapers/[^[:space:]]+"

# Provisioned state. ~/.cargo must be a real directory (rustup owns
# ~/.cargo/bin, env, and the registry) — only config.toml is linked per file.
if [[ -L "$HOME/.cargo" ]]; then
    log_error "$HOME/.cargo is a symlink; rustup owns its bin, env, and registry — link config.toml per file"
    FAILURES=$((FAILURES + 1))
fi
check_clone_link "npm cooldown config (~/.npmrc)" "$HOME/.npmrc"
check_cooldown_file "npm cooldown config (~/.npmrc)" "$HOME/.npmrc" "min-release-age"
check_clone_link "cargo cooldown config (~/.cargo/config.toml)" "$HOME/.cargo/config.toml"
check_cooldown_file "cargo cooldown config (~/.cargo/config.toml)" "$HOME/.cargo/config.toml" "global-min-publish-age"
check_clone_link "pip cooldown config (~/.config/pip/pip.conf)" "$XDG_CONFIG_HOME/pip/pip.conf"
check_cooldown_file "pip cooldown config (~/.config/pip/pip.conf)" "$XDG_CONFIG_HOME/pip/pip.conf" "uploaded-prior-to"
check_clone_link "uv cooldown config (~/.config/uv/uv.toml)" "$XDG_CONFIG_HOME/uv/uv.toml"
check_cooldown_file "uv cooldown config (~/.config/uv/uv.toml)" "$XDG_CONFIG_HOME/uv/uv.toml" "exclude-newer"

# Tier-1: every config app except the hybrid pair resolves into the clone.
# githooks is machine-typed: linked on personal machines, machine-local on
# work machines (MDM/company tooling deploys and owns them there).
for dir in "$CLONE_ROOT/config/"*/; do
    [[ -d "$dir" ]] || continue
    name="$(basename "${dir%/}")"
    if [[ "$name" == "ghostty" || "$name" == "opencode" ]]; then
        continue
    fi
    if [[ "$name" == "githooks" ]]; then
        if is_work_machine; then
            if [[ -e "$XDG_CONFIG_HOME/githooks" || -L "$XDG_CONFIG_HOME/githooks" ]]; then
                log_error "githooks must stay machine-local on work machines (MDM-owned): $XDG_CONFIG_HOME/githooks should not exist"
                FAILURES=$((FAILURES + 1))
            fi
        else
            check_clone_link "dotfiles githooks config (~/.config/githooks)" "$XDG_CONFIG_HOME/githooks"
        fi
        continue
    fi
    check_clone_link "dotfiles $name config (~/.config/$name)" "$XDG_CONFIG_HOME/$name"
done

# Hybrids: real dirs with entries linked into the clone. On work machines
# opencode.jsonc must link the work variant, and skills keeps a real dir
# with each clone skill linked per-entry (personal machines symlink the
# whole skills dir).
for name in AGENTS.md commands opencode.jsonc cli.json; do
    check_clone_link "opencode hybrid entry ($name)" "$XDG_CONFIG_HOME/opencode/$name"
done
if is_work_machine; then
    if [[ "$(readlink "$XDG_CONFIG_HOME/opencode/opencode.jsonc" 2>/dev/null)" != *"config/opencode/opencode.work.jsonc" ]]; then
        log_error "work machine opencode.jsonc must link the work variant: $XDG_CONFIG_HOME/opencode/opencode.jsonc"
        FAILURES=$((FAILURES + 1))
    fi
    for entry in "$CLONE_ROOT/config/opencode/skills"/*; do
        [[ -e "$entry" ]] || continue
        name="$(basename "$entry")"
        check_clone_link "opencode work skill entry ($name)" "$XDG_CONFIG_HOME/opencode/skills/$name"
    done
else
    check_clone_link "opencode hybrid entry (skills)" "$XDG_CONFIG_HOME/opencode/skills"
fi
check_ghostty_entry
check_clone_link "ghostty themes link" "$XDG_CONFIG_HOME/ghostty/themes"

# Home shell files linked from the clone.
check_clone_link "zshrc (~/.zshrc)" "$HOME/.zshrc"
check_clone_link "zshenv (~/.zshenv)" "$HOME/.zshenv"
check_clone_link "vimrc (~/.vimrc)" "$HOME/.vimrc"

# Bundler cooldown: present in the clone and copied into $HOME (a real file,
# never a link — the cooldown value is machine-local per the manifest).
check_cooldown_file "bundle cooldown config in the dotfiles clone" \
    "$CLONE_ROOT/home/.bundle/config" "BUNDLE_COOLDOWN"
check_cooldown_file "bundle cooldown config (~/.bundle/config)" \
    "$HOME/.bundle/config" "BUNDLE_COOLDOWN"

# Wallpaper asset downloaded from garretpatten/wallpapers by the manifest
# url entry (the pinned checksum itself is enforced at download time).
WALLPAPER="$HOME/.local/share/backgrounds/2026-06-05-20-22-40-trees-and-greenery-forest.png"
if [[ ! -f "$WALLPAPER" ]]; then
    log_error "wallpaper asset is missing: $WALLPAPER"
    FAILURES=$((FAILURES + 1))
fi

# opencode CLI provisioned by the curl|bash installer in install/dev.sh.
if [[ ! -x "$HOME/.opencode/bin/opencode" ]]; then
    log_error "opencode CLI is missing or not executable: $HOME/.opencode/bin/opencode"
    FAILURES=$((FAILURES + 1))
fi

# Git identity parity (written by config/dev.sh; every call is an
# always-ensure idempotent write, so a missing key is real drift).
check_git_config "git credential.helper (Keychain)" "credential.helper" "osxkeychain"
check_git_config "git init.defaultBranch" "init.defaultBranch" "master"
check_git_config "git user.signingkey" "user.signingkey" "64E5152761C10A3B"
check_git_config "git commit.gpgsign" "commit.gpgsign" "true"
check_git_config "github credential useHttpPath" \
    "credential.https://github.com.useHttpPath" "true"
check_git_config "github credential gh helper" \
    "credential.https://github.com.helper" "auth git-credential" contains
check_git_config "gist credential gh helper" \
    "credential.https://gist.github.com.helper" "auth git-credential" contains
check_git_config "core.hooksPath" "core.hooksPath" "$HOME/.config/githooks"

# tmux reads ~/.config/tmux/tmux.conf via the Tier-1 symlink; a leftover
# ~/.tmux.conf shim would shadow it.
if [[ -e "$HOME/.tmux.conf" ]]; then
    log_error "$HOME/.tmux.conf should not exist; tmux reads ~/.config/tmux/tmux.conf (remove_tmux_shim backs a stale shim up)"
    FAILURES=$((FAILURES + 1))
fi

# Daily dotfiles sync (macOS-setup-scripts#68): machines converge by
# pulling the clone with the launchd agent config/dotfiles.sh installs —
# never by re-provisioning. The plist must exist and run this checkout's
# config/dotfiles-sync.sh on a daily calendar interval; the loaded check
# needs a live per-user launchd session, so CI (which skips the bootstrap
# like colima start) asserts the installed file only.
SYNC_PLIST="$HOME/Library/LaunchAgents/$DOTFILES_SYNC_LABEL.plist"
SYNC_SCRIPT="$SCRIPT_DIR/config/dotfiles-sync.sh"
if [[ ! -f "$SYNC_PLIST" ]]; then
    log_error "dotfiles sync LaunchAgent is missing: $SYNC_PLIST"
    FAILURES=$((FAILURES + 1))
else
    if ! grep -qF "<string>$SYNC_SCRIPT</string>" "$SYNC_PLIST"; then
        log_error "dotfiles sync LaunchAgent does not run $SYNC_SCRIPT: $SYNC_PLIST"
        FAILURES=$((FAILURES + 1))
    fi
    if ! grep -q '<key>StartCalendarInterval</key>' "$SYNC_PLIST"; then
        log_error "dotfiles sync LaunchAgent has no StartCalendarInterval: $SYNC_PLIST"
        FAILURES=$((FAILURES + 1))
    fi
    if [[ -z "${MACOS_SETUP_CI:-}" ]] &&
        ! launchctl print "gui/$(id -u)/$DOTFILES_SYNC_LABEL" >/dev/null 2>&1; then
        log_error "dotfiles sync LaunchAgent is not loaded (launchctl bootstrap gui/$(id -u) $SYNC_PLIST)"
        FAILURES=$((FAILURES + 1))
    fi
fi

if [[ "$FAILURES" -gt 0 ]]; then
    log_error "Dotfiles tier and cooldown validation failed ($FAILURES check(s))"
    exit 1
fi
