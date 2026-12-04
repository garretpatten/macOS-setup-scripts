#!/bin/bash

# Daily dotfiles convergence job, run by the launchd LaunchAgent
# com.garretpatten.dotfiles-sync (installed into ~/Library/LaunchAgents by
# config/dotfiles.sh via install_dotfiles_sync_agent). Machines converge by
# pulling the standalone ~/Projects/dotfiles clone — never by
# re-provisioning. Steps, in order:
#   1. fast-forward-only pull (a dirty clone is skipped up front),
#   2. pinned submodule update (never --remote),
#   3. idempotent relink pass (newly added apps + the opencode/ghostty
#      hybrids — the ghostty entry selects macos.conf on Darwin),
#   4. nvim plugin restore so plugins match the clone's lazy-lock.json.
# The job is quiet: no prompts, no app restarts, and at most one desktop
# notification per run, only when something failed (suppress per machine
# with DOTFILES_SYNC_NOTIFY=0 in ~/.local_extras). A dirty, diverged, or
# unreachable clone is skipped without touching local state — never stash,
# never reset, never force — and the job always exits 0 so launchd sees a
# clean run and the next day retries. Logs append to
# ${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-sync.log.

# shellcheck source=../lib/dotfiles-install.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/dotfiles-install.sh"

# launchd runs user agents with a minimal PATH; append the Homebrew
# prefixes so nvim (and a brew git) still resolve. Appending keeps any
# user- or test-provided PATH entries first; git and osascript live in
# the system paths launchd always provides.
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

SYNC_LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
SYNC_LOG="$SYNC_LOG_DIR/dotfiles-sync.log"

mkdir -p "$SYNC_LOG_DIR"

# sync_log MESSAGE = append one timestamped line to the state log.
sync_log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$SYNC_LOG"
}

# A run collects failed steps and notifies once at the end, so a bad day
# never spams the desktop with one message per failure.
SYNC_FAILURES=()

# sync_fail MESSAGE = record a failed step (logged immediately; the single
# summary notification goes out via sync_notify at the end of the run).
sync_fail() {
    sync_log "ERROR: $*"
    SYNC_FAILURES+=("$*")
}

# Notifications are suppressed per machine with DOTFILES_SYNC_NOTIFY=0 in
# ~/.local_extras (the same variable as the ubuntu-setup-scripts systemd
# job, so one machine-local line quiets every OS).
sync_notify_suppressed() {
    [[ -f "$HOME/.local_extras" ]] &&
        grep -Eq '^[[:space:]]*(export[[:space:]]+)?DOTFILES_SYNC_NOTIFY=0' "$HOME/.local_extras"
}

# sync_notify = one unobtrusive desktop notification naming the first
# failure. A missing osascript (manual runs off macOS) or a headless
# session just logs instead of failing anything.
sync_notify() {
    if sync_notify_suppressed; then
        sync_log "notification suppressed (DOTFILES_SYNC_NOTIFY=0 in ~/.local_extras)"
        return 0
    fi
    if ! command -v osascript >/dev/null 2>&1; then
        sync_log "notification skipped (osascript not found)"
        return 0
    fi
    osascript -e \
        "display notification \"${SYNC_FAILURES[0]} (log: $SYNC_LOG)\" with title \"dotfiles sync\"" \
        >/dev/null 2>>"$SYNC_LOG" || sync_log "notification failed"
}

main() {
    sync_log "dotfiles sync run started"

    local clone
    if ! clone="$(dotfiles_root 2>>"$SYNC_LOG")"; then
        sync_fail "cannot resolve the dotfiles clone"
        sync_notify
        return 0
    fi

    # A dirty clone is skipped before anything runs: the job never touches
    # local state, and the next run retries.
    if [[ -n "$(git -C "$clone" status --porcelain 2>/dev/null)" ]]; then
        sync_fail "clone is dirty; skipping until it is cleaned up"
        sync_notify
        return 0
    fi

    # Fast-forward-only pull: local commits (diverged) and a failed fetch
    # (offline) both skip the run — never stash, reset, or force.
    if ! git -C "$clone" pull --ff-only >>"$SYNC_LOG" 2>&1; then
        sync_fail "pull failed (diverged or offline); skipping"
        sync_notify
        return 0
    fi

    # Pinned submodule update keeps obsidian-skills at the recorded
    # commits; --remote would float the pin, so it is never used.
    if ! git -C "$clone" submodule update --init --recursive >>"$SYNC_LOG" 2>&1; then
        sync_fail "submodule update failed"
    fi

    # Idempotent relink pass (the #66 linkers): newly added apps get their
    # Tier-1 symlink, and the opencode/ghostty hybrid entries re-link —
    # ghostty regenerates its per-OS entry, and the work-machine gates
    # (githooks skip, per-entry skills) apply via ~/.machine_work.
    if ! link_dotfiles_xdg_config_dirs >>"$SYNC_LOG" 2>&1; then
        sync_fail "XDG config relink failed"
    fi
    if ! link_opencode_hybrid >>"$SYNC_LOG" 2>&1; then
        sync_fail "opencode hybrid relink failed"
    fi
    if ! link_ghostty_hybrid >>"$SYNC_LOG" 2>&1; then
        sync_fail "ghostty hybrid relink failed"
    fi

    # Plugin restore pins nvim plugins to the clone's lazy-lock.json; the
    # running app is never restarted, lazy restores on next launch.
    if ! command -v nvim >/dev/null 2>&1; then
        sync_fail "nvim not found; plugin restore skipped"
    elif ! nvim --headless "+Lazy! restore" +qa >>"$SYNC_LOG" 2>&1; then
        sync_fail "nvim plugin restore failed"
    fi

    if [[ "${#SYNC_FAILURES[@]}" -gt 0 ]]; then
        sync_log "dotfiles sync finished with ${#SYNC_FAILURES[@]} failure(s)"
        sync_notify
    else
        sync_log "dotfiles sync complete"
    fi
    return 0
}

# Only run when executed directly (launchd invokes this file via
# /bin/bash), so tests can source it safely.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
