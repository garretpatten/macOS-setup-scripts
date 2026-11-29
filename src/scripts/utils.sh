#!/bin/bash

# This file always lives at src/scripts/utils.sh (do not move without updating paths below).

_UTIL_SH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$_UTIL_SH"
SCRIPT_DIR="$SCRIPTS_DIR"
PROJECT_ROOT="$(cd "$SCRIPTS_DIR/../.." && pwd)"
ERROR_LOG_FILE="${PROJECT_ROOT}/setup_errors.log"

mkdir -p "$(dirname "$ERROR_LOG_FILE")"

log_error() {
    local message="$1"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "\033[0;31m[ERROR]\033[0m $message" >&2
    echo "[$timestamp] [ERROR] $message" >>"$ERROR_LOG_FILE"
}

# Run a best-effort command: append its stderr to the error log and record an
# [ERROR] line when it fails, but always return success so the setup run
# continues with the next step. Every leaf-script command that used to end in
# `2>>"$ERROR_LOG_FILE" || true` goes through this wrapper instead, so a
# failure is visible in the log (and to the CI error-log check) without
# aborting the script.
run_safe() {
    if "$@" 2>>"$ERROR_LOG_FILE"; then
        return 0
    fi
    log_error "Command failed: $*"
    return 0
}

# Like run_safe, but retries the command once after a short pause. For
# download-heavy steps (brew installs) that occasionally fail transiently on
# flaky networks; a persistent failure still logs [ERROR] and never aborts.
run_safe_retry() {
    if "$@" 2>>"$ERROR_LOG_FILE"; then
        return 0
    fi
    sleep 5
    if "$@" 2>>"$ERROR_LOG_FILE"; then
        return 0
    fi
    log_error "Command failed (after retry): $*"
    return 0
}

ensure_directory() {
    local dir="$1"
    mkdir -p "$dir" 2>>"$ERROR_LOG_FILE" || true
}

copy_file_safe() {
    local source="$1"
    local destination="$2"

    if [[ ! -f "$source" ]] || [[ -f "$destination" ]]; then
        return 0
    fi

    local dest_dir
    dest_dir=$(dirname "$destination")
    ensure_directory "$dest_dir"

    cp "$source" "$destination" 2>>"$ERROR_LOG_FILE" || true
}

copy_directory_safe() {
    local source="$1"
    local destination="$2"

    if [[ ! -d "$source" ]] || [[ -d "$destination" ]]; then
        return 0
    fi

    local dest_dir
    dest_dir=$(dirname "$destination")
    ensure_directory "$dest_dir"

    cp -r "$source" "$destination" 2>>"$ERROR_LOG_FILE" || true
}

download_file_safe() {
    local url="$1"
    local destination="$2"

    # Idempotent like the copy helpers: keep a non-empty file that already exists.
    if [[ -s "$destination" ]]; then
        return 0
    fi

    curl -sSL --connect-timeout 30 --max-time 300 --fail --show-error "$url" -o "$destination" || {
        log_error "Failed to download $url"
        rm -f "$destination" 2>/dev/null || true
        return 1
    }

    if [[ ! -f "$destination" ]] || [[ ! -s "$destination" ]]; then
        log_error "Downloaded file is empty or missing: $destination"
        rm -f "$destination" 2>/dev/null || true
        return 1
    fi
}

export SCRIPT_DIR SCRIPTS_DIR PROJECT_ROOT ERROR_LOG_FILE
# export -f is bash-only (zsh sources this file too and errors on it).
if [[ -n "${BASH_VERSION:-}" ]]; then
    export -f log_error run_safe run_safe_retry ensure_directory copy_file_safe \
        copy_directory_safe download_file_safe
fi
