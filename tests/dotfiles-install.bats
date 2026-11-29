#!/usr/bin/env bats
# Unit tests for src/scripts/lib/dotfiles-install.sh: tilde expansion,
# backup-before-replace of existing ~/.config entries, symlink reuse,
# and manifest parsing. Pure filesystem logic, so it runs on Linux.
# Each @test runs in its own subshell, so per-test mutations are fine.
# The literal "~" arguments are deliberate: tilde expansion is what's tested.
# shellcheck disable=SC2030,SC2031,SC2088

setup() {
    load helpers/setup
    common_setup

    # Sandbox dotfiles source tree; the lib resolves $PROJECT_ROOT/src/dotfiles
    # at call time, so point PROJECT_ROOT at the sandbox project.
    DOTFILES_DIR="$SANDBOX/project/src/dotfiles"
    mkdir -p "$DOTFILES_DIR/config/pip" "$DOTFILES_DIR/config/uv" "$DOTFILES_DIR/home/.cargo"
    printf '[global]\nuploaded-prior-to = P7D\n' >"$DOTFILES_DIR/config/pip/pip.conf"
    printf 'exclude-newer = "7 days"\n' >"$DOTFILES_DIR/config/uv/uv.toml"
    printf 'min-release-age=7\n' >"$DOTFILES_DIR/home/.npmrc"
    printf '[registry]\n' >"$DOTFILES_DIR/home/.cargo/config.toml"

    PROJECT_ROOT="$SANDBOX/project"
    export PROJECT_ROOT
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

# --- copy_dotfile_file -------------------------------------------------------

@test "copy_dotfile_file copies a source file and creates its parent dirs" {
    run copy_dotfile_file "home/.npmrc" "~/.npmrc"
    assert_success
    assert_files_equal "$DOTFILES_DIR/home/.npmrc" "$HOME/.npmrc"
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

# --- link_dotfiles_xdg_config_dirs -------------------------------------------

@test "link_dotfiles_xdg_config_dirs symlinks every XDG config dir" {
    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$DOTFILES_DIR/config/pip" "$HOME/.config/pip"
    assert_symlink_to "$DOTFILES_DIR/config/uv" "$HOME/.config/uv"
}

@test "link_dotfiles_xdg_config_dirs is idempotent across repeated runs" {
    link_dotfiles_xdg_config_dirs
    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$DOTFILES_DIR/config/pip" "$HOME/.config/pip"
    assert_symlink_to "$DOTFILES_DIR/config/uv" "$HOME/.config/uv"
}

@test "link_dotfiles_xdg_config_dirs backs up a colliding directory" {
    mkdir -p "$HOME/.config/pip"
    printf 'user data\n' >"$HOME/.config/pip/pip.conf"

    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$DOTFILES_DIR/config/pip" "$HOME/.config/pip"

    local bak
    bak="$(find "$HOME/.config" -maxdepth 1 -name 'pip.dotfiles-bak-*')"
    assert_file_contains "$bak/pip.conf" "^user data$"
}

@test "link_dotfiles_xdg_config_dirs replaces a symlink pointing elsewhere" {
    mkdir -p "$HOME/.config" "$SANDBOX/other/pip"
    ln -s "$SANDBOX/other/pip" "$HOME/.config/pip"

    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_symlink_to "$DOTFILES_DIR/config/pip" "$HOME/.config/pip"
}

@test "link_dotfiles_xdg_config_dirs is a no-op without a dotfiles config dir" {
    PROJECT_ROOT="$SANDBOX/empty-project"
    mkdir -p "$PROJECT_ROOT"

    run link_dotfiles_xdg_config_dirs
    assert_success
    assert_dir_not_exists "$HOME/.config"
}

# --- install_dotfiles_from_manifest ------------------------------------------

@test "install_dotfiles_from_manifest copies every file entry" {
    local manifest="$SANDBOX/dotfiles.manifest"
    cat >"$manifest" <<'MANIFEST'
file home/.npmrc ~/.npmrc
file home/.cargo/config.toml ~/.cargo/config.toml
MANIFEST

    run install_dotfiles_from_manifest "$manifest"
    assert_success
    assert_files_equal "$DOTFILES_DIR/home/.npmrc" "$HOME/.npmrc"
    assert_files_equal "$DOTFILES_DIR/home/.cargo/config.toml" "$HOME/.cargo/config.toml"
}

@test "install_dotfiles_from_manifest ignores comments, blanks, and non-file kinds" {
    local manifest="$SANDBOX/dotfiles.manifest"
    cat >"$manifest" <<'MANIFEST'
# A comment line

file home/.npmrc ~/.npmrc
link home/.vimrc ~/.vimrc
MANIFEST

    run install_dotfiles_from_manifest "$manifest"
    assert_success
    assert_file_exists "$HOME/.npmrc"
    # Only `file` entries copy: no ~/.vimrc, and nothing was created for the
    # blank line.
    assert_file_not_exists "$HOME/.vimrc"
    assert_equal "$(find "$HOME" -mindepth 1 -maxdepth 1 | wc -l)" 1
}
