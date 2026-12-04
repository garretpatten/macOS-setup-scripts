#!/usr/bin/env bats
# Unit tests for src/scripts/lib/dotfiles-install.sh: standalone-clone
# resolution (with on-demand cloning and test overrides), tilde expansion,
# XDG symlinks and the opencode/ghostty hybrids, manifest link/file/url
# kinds, the tmux shim retirement, and the ~/.machine_work flag prompt.
# Pure filesystem logic, so it runs on Linux; the clone is seeded from
# tests/fixtures/dotfiles so no network access is needed.
# Each @test runs in its own subshell, so per-test mutations are fine.
# The literal "~" arguments are deliberate: tilde expansion is what's tested.
# shellcheck disable=SC2030,SC2031,SC2088

setup() {
    load helpers/setup
    common_setup

    # Model the real machine: dotfiles live in a standalone clone under HOME.
    seed_dotfiles_clone
    export XDG_CONFIG_HOME="$HOME/.config"

    # shellcheck source=../src/scripts/lib/dotfiles-install.sh
    source "$REAL_SCRIPTS_DIR/lib/dotfiles-install.sh"
}

teardown() {
    common_teardown
}

# --- expand_home_path --------------------------------------------------------

@test "expand_home_path expands ~ and ~/ prefixes to \$HOME" {
    run expand_home_path "~"
    assert_output "$HOME"

    run expand_home_path "~/bin"
    assert_output "$HOME/bin"
}

@test "expand_home_path leaves absolute, relative, and ~user paths alone" {
    run expand_home_path "/etc/passwd"
    assert_output "/etc/passwd"

    run expand_home_path "rel/path"
    assert_output "rel/path"

    run expand_home_path "~user"
    assert_output "~user"
}

# --- dotfiles_root / ensure_dotfiles_clone -----------------------------------

@test "dotfiles_root returns the standalone clone at ~/Projects/dotfiles" {
    run dotfiles_root
    assert_success
    assert_output "$HOME/Projects/dotfiles"
}

@test "dotfiles_root clones the dotfiles repo when the clone is missing" {
    rm -rf "$HOME/Projects/dotfiles"
    seed="$SANDBOX/dotfiles-seed"
    cp -a "$TESTS_DIR/fixtures/dotfiles" "$seed"
    # The git stub carries local seed content into the clone.
    DOTFILES_REPO="$seed" run --separate-stderr dotfiles_root
    assert_success
    assert_output "$HOME/Projects/dotfiles"
    assert_file_exists "$HOME/Projects/dotfiles/config/btop/btop.conf"
    assert_file_contains "$STUB_CALL_LOG" "git clone $seed $HOME/Projects/dotfiles"
}

@test "dotfiles_root fails when the clone fails" {
    rm -rf "$HOME/Projects/dotfiles"
    GIT_STUB_CLONE_FAIL=1 run --separate-stderr dotfiles_root
    assert_failure
    assert_dir_not_exists "$HOME/Projects/dotfiles"
}

@test "dotfiles_root honors the DOTFILES_HOME override" {
    DOTFILES_HOME="$SANDBOX/custom-dotfiles"
    export DOTFILES_HOME
    mkdir -p "$DOTFILES_HOME"
    run dotfiles_root
    assert_success
    assert_output "$SANDBOX/custom-dotfiles"
}

@test "ensure_dotfiles_clone records the clone path in ~/.dotfiles_path" {
    run ensure_dotfiles_clone
    assert_success
    assert_file_exists "$HOME/.dotfiles_path"
    assert_file_contains "$HOME/.dotfiles_path" "$HOME/Projects/dotfiles"
}

# --- copy_dotfile_file -------------------------------------------------------

@test "copy_dotfile_file copies a source file and creates its parent dirs" {
    run copy_dotfile_file "home/.npmrc" "~/.npmrc"
    assert_success
    assert_files_equal "$HOME/Projects/dotfiles/home/.npmrc" "$HOME/.npmrc"
}

@test "copy_dotfile_file expands ~ destinations into \$HOME" {
    run copy_dotfile_file "home/.cargo/config.toml" "~/.cargo/config.toml"
    assert_success
    assert_file_exists "$HOME/.cargo/config.toml"
}

@test "copy_dotfile_file keeps an existing destination" {
    printf 'keep me\n' >"$HOME/.npmrc"
    run copy_dotfile_file "home/.npmrc" "~/.npmrc"
    assert_success
    assert_file_contains "$HOME/.npmrc" "^keep me$"
}

@test "copy_dotfile_file fails on a missing source" {
    run copy_dotfile_file "home/does-not-exist" "~/.npmrc"
    assert_failure
    assert_file_not_exists "$HOME/.npmrc"
}

# --- link_dotfile_file -------------------------------------------------------

@test "link_dotfile_file symlinks from the clone" {
    run link_dotfile_file "home/.zshrc" "~/.zshrc"
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/home/.zshrc" "$HOME/.zshrc"
    assert_file_contains "$HOME/.zshrc" "zshrc fixture"
}

@test "link_dotfile_file backs up an existing file then links" {
    printf 'existing\n' >"$HOME/.zshrc"
    run --separate-stderr link_dotfile_file "home/.zshrc" "~/.zshrc"
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/home/.zshrc" "$HOME/.zshrc"
    local bak
    bak="$(find "$HOME" -maxdepth 1 -name '.zshrc.dotfiles-bak-*')"
    assert_file_contains "$bak" "^existing$"
}

@test "link_dotfile_file is idempotent for a correct link" {
    ln -s "$HOME/Projects/dotfiles/home/.zshrc" "$HOME/.zshrc"
    run link_dotfile_file "home/.zshrc" "~/.zshrc"
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/home/.zshrc" "$HOME/.zshrc"
    # tr: BSD wc pads its count with leading spaces (macOS); GNU wc does not.
    assert_equal "$(find "$HOME" -maxdepth 1 -name '.zshrc*' | wc -l | tr -d '[:space:]')" 1
}

# --- link_dotfiles_xdg_config_dirs -------------------------------------------

@test "link_dotfiles_xdg_config_dirs symlinks every XDG config dir" {
    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/config/pip" "$XDG_CONFIG_HOME/pip"
    assert_symlink_to "$HOME/Projects/dotfiles/config/uv" "$XDG_CONFIG_HOME/uv"
    assert_symlink_to "$HOME/Projects/dotfiles/config/btop" "$XDG_CONFIG_HOME/btop"
}

@test "link_dotfiles_xdg_config_dirs skips the hybrid apps" {
    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_not_exists "$XDG_CONFIG_HOME/ghostty"
    assert_not_exists "$XDG_CONFIG_HOME/opencode"
}

@test "link_dotfiles_xdg_config_dirs is idempotent across repeated runs" {
    link_dotfiles_xdg_config_dirs
    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/config/pip" "$XDG_CONFIG_HOME/pip"
    assert_symlink_to "$HOME/Projects/dotfiles/config/uv" "$XDG_CONFIG_HOME/uv"
}

@test "link_dotfiles_xdg_config_dirs backs up a colliding directory" {
    mkdir -p "$XDG_CONFIG_HOME/pip"
    printf 'user data\n' >"$XDG_CONFIG_HOME/pip/pip.conf"

    run --separate-stderr link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/config/pip" "$XDG_CONFIG_HOME/pip"

    local bak
    bak="$(find "$XDG_CONFIG_HOME" -maxdepth 1 -name 'pip.dotfiles-bak-*')"
    assert_file_contains "$bak/pip.conf" "^user data$"
}

@test "link_dotfiles_xdg_config_dirs replaces a symlink pointing elsewhere" {
    mkdir -p "$XDG_CONFIG_HOME" "$SANDBOX/other/pip"
    ln -s "$SANDBOX/other/pip" "$XDG_CONFIG_HOME/pip"

    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/config/pip" "$XDG_CONFIG_HOME/pip"
}

@test "link_dotfiles_xdg_config_dirs is a no-op without a dotfiles config dir" {
    rm -rf "$HOME/Projects/dotfiles/config"

    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_dir_not_exists "$XDG_CONFIG_HOME/pip"
}

@test "link_dotfiles_xdg_config_dirs links githooks on personal machines" {
    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/config/githooks" "$XDG_CONFIG_HOME/githooks"
}

@test "link_dotfiles_xdg_config_dirs skips githooks on work machines" {
    touch "$HOME/.machine_work"
    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_not_exists "$XDG_CONFIG_HOME/githooks"
    assert_symlink_to "$HOME/Projects/dotfiles/config/pip" "$XDG_CONFIG_HOME/pip"
}

# --- hybrids -----------------------------------------------------------------

@test "link_opencode_hybrid links config entries into a real dir" {
    run link_opencode_hybrid
    assert_success
    assert_dir_exists "$XDG_CONFIG_HOME/opencode"
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/AGENTS.md" "$XDG_CONFIG_HOME/opencode/AGENTS.md"
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/commands" "$XDG_CONFIG_HOME/opencode/commands"
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/opencode.jsonc" "$XDG_CONFIG_HOME/opencode/opencode.jsonc"
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/skills" "$XDG_CONFIG_HOME/opencode/skills"
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/cli.json" "$XDG_CONFIG_HOME/opencode/cli.json"
}

@test "link_opencode_hybrid replaces a whole-dir symlink from an earlier layout" {
    mkdir -p "$XDG_CONFIG_HOME"
    ln -s "$HOME/Projects/dotfiles/config/opencode" "$XDG_CONFIG_HOME/opencode"
    run link_opencode_hybrid
    assert_success
    assert_dir_exists "$XDG_CONFIG_HOME/opencode"
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/cli.json" "$XDG_CONFIG_HOME/opencode/cli.json"
}

@test "link_ghostty_hybrid writes a real dir with an entry and themes link" {
    # The entry includes the per-OS variant, so expect the one this host
    # would generate (CI's bats runner is Linux; local runs may be macOS).
    local variant
    case "$(uname -s)" in
    Darwin) variant=macos.conf ;;
    *) variant=linux.conf ;;
    esac
    run link_ghostty_hybrid
    assert_success
    assert_dir_exists "$XDG_CONFIG_HOME/ghostty"
    assert_file_exists "$XDG_CONFIG_HOME/ghostty/config"
    assert_file_contains "$XDG_CONFIG_HOME/ghostty/config" \
        "config-file = $HOME/Projects/dotfiles/config/ghostty/base.conf"
    assert_file_contains "$XDG_CONFIG_HOME/ghostty/config" \
        "config-file = $HOME/Projects/dotfiles/config/ghostty/$variant"
    assert_symlink_to "$HOME/Projects/dotfiles/config/ghostty/themes" "$XDG_CONFIG_HOME/ghostty/themes"
}

@test "link_ghostty_hybrid replaces a whole-dir symlink from an earlier layout" {
    mkdir -p "$XDG_CONFIG_HOME"
    ln -s "$HOME/Projects/dotfiles/config/ghostty" "$XDG_CONFIG_HOME/ghostty"
    run link_ghostty_hybrid
    assert_success
    assert_dir_exists "$XDG_CONFIG_HOME/ghostty"
    assert_file_exists "$XDG_CONFIG_HOME/ghostty/config"
}

@test "link_opencode_hybrid links the work variant on work machines" {
    touch "$HOME/.machine_work"
    run link_opencode_hybrid
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/opencode.work.jsonc" \
        "$XDG_CONFIG_HOME/opencode/opencode.jsonc"
}

@test "link_opencode_hybrid skips opencode.jsonc on a work machine without the variant" {
    touch "$HOME/.machine_work"
    rm "$HOME/Projects/dotfiles/config/opencode/opencode.work.jsonc"
    run --separate-stderr link_opencode_hybrid
    assert_success
    assert_not_exists "$XDG_CONFIG_HOME/opencode/opencode.jsonc"
}

@test "link_opencode_hybrid links skills per-entry on work machines" {
    touch "$HOME/.machine_work"
    mkdir -p "$XDG_CONFIG_HOME/opencode/skills/work-local-skill"
    printf 'local skill\n' >"$XDG_CONFIG_HOME/opencode/skills/work-local-skill/SKILL.md"
    run link_opencode_hybrid
    assert_success
    # The machine-local skill survives and each clone skill links per-entry;
    # skills stays a real directory, not a whole-dir symlink.
    assert_file_exists "$XDG_CONFIG_HOME/opencode/skills/work-local-skill/SKILL.md"
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/skills/test.txt" \
        "$XDG_CONFIG_HOME/opencode/skills/test.txt"
    run readlink "$XDG_CONFIG_HOME/opencode/skills"
    assert_failure
}

@test "link_opencode_hybrid replaces a whole-dir skills symlink on work machines" {
    touch "$HOME/.machine_work"
    mkdir -p "$XDG_CONFIG_HOME/opencode"
    ln -s "$HOME/Projects/dotfiles/config/opencode/skills" "$XDG_CONFIG_HOME/opencode/skills"
    run link_opencode_hybrid
    assert_success
    run readlink "$XDG_CONFIG_HOME/opencode/skills"
    assert_failure
    assert_symlink_to "$HOME/Projects/dotfiles/config/opencode/skills/test.txt" \
        "$XDG_CONFIG_HOME/opencode/skills/test.txt"
}

# --- remove_tmux_shim --------------------------------------------------------

@test "remove_tmux_shim backs up a stale ~/.tmux.conf" {
    printf 'source-file old\n' >"$HOME/.tmux.conf"
    run --separate-stderr remove_tmux_shim
    assert_success
    assert_not_exists "$HOME/.tmux.conf"
    local bak
    bak="$(find "$HOME" -maxdepth 1 -name '.tmux.conf.dotfiles-bak-*')"
    assert_file_contains "$bak" "source-file old"
}

@test "remove_tmux_shim no-ops without a shim" {
    run remove_tmux_shim
    assert_success
    assert_not_exists "$HOME/.tmux.conf"
}

# --- ensure_machine_work_flag -----------------------------------------------

@test "ensure_machine_work_flag no-ops when stdin is not interactive" {
    run bash -c 'source "$1"; ensure_machine_work_flag' \
        _ "$REAL_SCRIPTS_DIR/lib/dotfiles-install.sh" </dev/null
    assert_success
    assert_not_exists "$HOME/.machine_work"
}

@test "ensure_machine_work_flag refreshes an existing flag without prompting" {
    touch "$HOME/.machine_work"
    run bash -c 'source "$1"; ensure_machine_work_flag' \
        _ "$REAL_SCRIPTS_DIR/lib/dotfiles-install.sh" </dev/null
    assert_success
    assert_file_exists "$HOME/.machine_work"
}

@test "apply_machine_work_answer creates the flag for an affirmative answer" {
    run apply_machine_work_answer y
    assert_success
    assert_file_exists "$HOME/.machine_work"
    rm "$HOME/.machine_work"
    run apply_machine_work_answer Yes
    assert_success
    assert_file_exists "$HOME/.machine_work"
}

@test "apply_machine_work_answer leaves other answers untouched" {
    run apply_machine_work_answer n
    assert_success
    assert_not_exists "$HOME/.machine_work"

    run apply_machine_work_answer ""
    assert_success
    assert_not_exists "$HOME/.machine_work"
}

# --- install_dotfiles_from_manifest ------------------------------------------

@test "install_dotfiles_from_manifest links link entries and copies file entries" {
    local manifest="$SANDBOX/dotfiles.manifest"
    cat >"$manifest" <<'MANIFEST'
# A comment line

link home/.zshrc ~/.zshrc
link home/.cargo/config.toml ~/.cargo/config.toml
file home/.npmrc ~/.npmrc
MANIFEST

    run install_dotfiles_from_manifest "$manifest"
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/home/.zshrc" "$HOME/.zshrc"
    assert_symlink_to "$HOME/Projects/dotfiles/home/.cargo/config.toml" "$HOME/.cargo/config.toml"
    assert_files_equal "$HOME/Projects/dotfiles/home/.npmrc" "$HOME/.npmrc"
}

@test "install_dotfiles_from_manifest ignores comments, blanks, and unknown kinds" {
    local manifest="$SANDBOX/dotfiles.manifest"
    cat >"$manifest" <<'MANIFEST'
# A comment line

file home/.npmrc ~/.npmrc
unknown home/.vimrc ~/.vimrc
MANIFEST

    run install_dotfiles_from_manifest "$manifest"
    assert_success
    assert_file_exists "$HOME/.npmrc"
    # Only the `file` entry ran: nothing was created for the unknown kind
    # or the blank line.
    assert_file_not_exists "$HOME/.vimrc"
}

@test "install_dotfiles_from_manifest reports a failed entry" {
    local manifest="$SANDBOX/dotfiles.manifest"
    printf 'file home/does-not-exist ~/.nope\n' >"$manifest"

    run install_dotfiles_from_manifest "$manifest"
    assert_failure
}

@test "install_dotfiles_from_manifest applies link-personal only off work machines" {
    local manifest="$SANDBOX/dotfiles.manifest"
    cat >"$manifest" <<'MANIFEST'
link-personal home/.npmrc ~/.npmrc
link-work home/.npmrc.work ~/.npmrc
MANIFEST

    run install_dotfiles_from_manifest "$manifest"
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/home/.npmrc" "$HOME/.npmrc"
}

@test "install_dotfiles_from_manifest applies link-work only on work machines" {
    touch "$HOME/.machine_work"
    local manifest="$SANDBOX/dotfiles.manifest"
    cat >"$manifest" <<'MANIFEST'
link-personal home/.npmrc ~/.npmrc
link-work home/.npmrc.work ~/.npmrc
MANIFEST

    run install_dotfiles_from_manifest "$manifest"
    assert_success
    assert_symlink_to "$HOME/Projects/dotfiles/home/.npmrc.work" "$HOME/.npmrc"
}

# --- download_dotfile_url ----------------------------------------------------

@test "download_dotfile_url downloads and verifies the pinned checksum" {
    local expected
    printf 'stub body\n' >"$SANDBOX/reference.png"
    expected="$(sha256sum "$SANDBOX/reference.png" | awk '{print $1}')"

    run --separate-stderr download_dotfile_url \
        "https://example.com/images/wall.png" "$expected" \
        "~/.local/share/backgrounds/wall.png"
    assert_success
    assert_files_equal "$SANDBOX/reference.png" \
        "$HOME/.local/share/backgrounds/wall.png"
    assert_file_contains "$STUB_CALL_LOG" \
        "curl -fsSL .* https://example.com/images/wall.png"
}

@test "download_dotfile_url keeps a destination that already matches" {
    local expected
    mkdir -p "$HOME/.local/share/backgrounds"
    printf 'pinned\n' >"$HOME/.local/share/backgrounds/wall.png"
    expected="$(sha256sum "$HOME/.local/share/backgrounds/wall.png" | awk '{print $1}')"
    # The stub log only exists after the first stubbed curl; count with awk
    # (grep -c exits 1 on a zero count, which fails the test body).
    : >"$STUB_CALL_LOG"
    local curl_calls_before
    curl_calls_before="$(awk '/^curl /{n++} END{print n+0}' "$STUB_CALL_LOG")"

    run download_dotfile_url "https://example.com/images/wall.png" "$expected" \
        "~/.local/share/backgrounds/wall.png"
    assert_success
    assert_equal "$(awk '/^curl /{n++} END{print n+0}' "$STUB_CALL_LOG")" "$curl_calls_before"
    assert_file_contains "$HOME/.local/share/backgrounds/wall.png" "^pinned$"
}

@test "download_dotfile_url re-downloads a corrupted destination" {
    local expected
    printf 'stub body\n' >"$SANDBOX/reference.png"
    expected="$(sha256sum "$SANDBOX/reference.png" | awk '{print $1}')"
    mkdir -p "$HOME/.local/share/backgrounds"
    printf 'corrupted\n' >"$HOME/.local/share/backgrounds/wall.png"

    run --separate-stderr download_dotfile_url \
        "https://example.com/images/wall.png" "$expected" \
        "~/.local/share/backgrounds/wall.png"
    assert_success
    assert_files_equal "$SANDBOX/reference.png" \
        "$HOME/.local/share/backgrounds/wall.png"
}

@test "download_dotfile_url fails on a checksum mismatch" {
    # The stub serves a different body than the pinned checksum.
    local expected
    expected="$(printf 'not the stub body\n' | sha256sum | awk '{print $1}')"

    run --separate-stderr download_dotfile_url \
        "https://example.com/images/wall.png" "$expected" \
        "~/.local/share/backgrounds/wall.png"
    assert_failure
    assert_file_not_exists "$HOME/.local/share/backgrounds/wall.png"
}

@test "download_dotfile_url fails when the download fails" {
    CURL_STUB_MODE=fail run --separate-stderr download_dotfile_url \
        "https://example.com/images/wall.png" \
        "588834e4bbd7dc3727ad81b4e2309c963ff375d62cbde7c7eceb70bce5698bf2" \
        "~/.local/share/backgrounds/wall.png"
    assert_failure
    assert_file_not_exists "$HOME/.local/share/backgrounds/wall.png"
}

@test "install_dotfiles_from_manifest downloads url entries" {
    local expected
    printf 'stub body\n' >"$SANDBOX/reference.png"
    expected="$(sha256sum "$SANDBOX/reference.png" | awk '{print $1}')"
    local manifest="$SANDBOX/dotfiles.manifest"
    cat >"$manifest" <<MANIFEST
url https://example.com/images/wall.png $expected ~/.local/share/backgrounds/wall.png
MANIFEST

    run install_dotfiles_from_manifest "$manifest"
    assert_success
    assert_files_equal "$SANDBOX/reference.png" \
        "$HOME/.local/share/backgrounds/wall.png"
}

@test "install_dotfiles_from_manifest reports a failed url entry" {
    local manifest="$SANDBOX/dotfiles.manifest"
    printf 'url https://example.com/images/wall.png deadbeef ~/.local/share/backgrounds/wall.png\n' \
        >"$manifest"

    run install_dotfiles_from_manifest "$manifest"
    assert_failure
}

# --- install_dotfiles_sync_agent ----------------------------------------------

@test "install_dotfiles_sync_agent writes and loads the LaunchAgent" {
    run --separate-stderr install_dotfiles_sync_agent
    assert_success

    local plist="$HOME/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist"
    assert_file_exists "$plist"
    assert_file_contains "$plist" "<string>com.garretpatten.dotfiles-sync</string>"
    assert_file_contains "$plist" \
        "<string>$REAL_SCRIPTS_DIR/config/dotfiles-sync.sh</string>"
    assert_file_contains "$plist" "<key>StartCalendarInterval</key>"
    assert_file_contains "$plist" \
        "<string>$HOME/.local/state/dotfiles-sync.log</string>"
    assert_file_contains "$STUB_CALL_LOG" \
        "^launchctl bootstrap gui/$(id -u) $plist$"
}

@test "install_dotfiles_sync_agent skips launchctl in CI" {
    export MACOS_SETUP_CI=1
    # The stub log must exist for assert_file_not_contains; the CI path
    # makes no launchctl call at all.
    : >"$STUB_CALL_LOG"
    run --separate-stderr install_dotfiles_sync_agent
    assert_success

    # The plist is still written; only the live launchd calls are skipped
    # (hosted CI runners cannot rely on a user GUI session).
    assert_file_exists "$HOME/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist"
    assert_file_not_contains "$STUB_CALL_LOG" "launchctl"
}

@test "install_dotfiles_sync_agent reports a failed bootstrap" {
    export LAUNCHCTL_STUB_FAIL=1
    run install_dotfiles_sync_agent
    assert_failure
    assert_output --partial "WARN: launchctl bootstrap failed"

    # The plist is still installed, so the validator's loaded check is the
    # signal that the agent is not active.
    assert_file_exists "$HOME/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist"
}

@test "install_dotfiles_sync_agent warns when the job script is missing" {
    local orphan="$SANDBOX/orphan-lib"
    mkdir -p "$orphan/lib"
    cp "$REAL_SCRIPTS_DIR/lib/dotfiles-install.sh" "$orphan/lib/"
    cp "$REAL_SCRIPTS_DIR/lib/machine.sh" "$orphan/lib/"

    run bash -c \
        'source "$1/lib/dotfiles-install.sh"; install_dotfiles_sync_agent' \
        _ "$orphan"
    assert_failure
    assert_output --partial "WARN: missing"
    assert_file_not_exists "$HOME/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist"
}
