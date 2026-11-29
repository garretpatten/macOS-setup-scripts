<!-- markdownlint-disable MD033 MD041 -->

<p align="center">
    <img src="https://img.shields.io/badge/macOS%20setup-scripts-000000?style=for-the-badge&logo=apple&logoColor=white&labelColor=1d1d1f" alt="Apple-style badge: macOS setup scripts project" />
  </a>
</p>

<h1 align="center">macOS Setup Scripts</h1>

<p align="center"><strong>Bash automation for a development-ready Mac.</strong></p>

<p align="center">
Homebrew installs, shell and Terminal setup, optional dotfiles, and opinionated<br />
<code style="padding: 0.15rem 0.4rem;">defaults write</code> tuning for Apple Silicon and Intel.
</p>

<p align="center">
  <a href="./LICENSE"><img src="https://img.shields.io/github/license/garretpatten/macOS-setup-scripts?style=flat-square" alt="License" /></a>
  <img src="https://img.shields.io/badge/platform-macOS-0071e3?style=flat-square&logo=apple&logoColor=white" alt="Runs on macOS" />
</p>

<p align="center">
  <a href="https://github.com/garretpatten/macOS-setup-scripts/actions/workflows/test-runner.yaml"
      ><img src="https://img.shields.io/github/actions/workflow/status/garretpatten/macOS-setup-scripts/test-runner.yaml?branch=master&label=macOS%20CI&logo=github&style=flat-square" alt="Test runner workflow status"
  /></a>
  <a href="https://github.com/garretpatten/macOS-setup-scripts/actions/workflows/quality-checks.yaml"
      ><img src="https://img.shields.io/github/actions/workflow/status/garretpatten/macOS-setup-scripts/quality-checks.yaml?branch=master&label=quality&logo=github&style=flat-square" alt="Quality checks workflow status"
  /></a>
  <a href="https://github.com/garretpatten/macOS-setup-scripts/actions/workflows/security-guardrails.yaml"
      ><img src="https://img.shields.io/github/actions/workflow/status/garretpatten/macOS-setup-scripts/security-guardrails.yaml?branch=master&label=security&logo=github&style=flat-square" alt="Security guardrails workflow status"
  /></a>
</p>

<!-- markdownlint-enable MD033 MD041 -->

---

## Overview

Structured automation for provisioning a polished, development-focused macOS environment:
Homebrew formulas and casks, system-wide defaults, and repeatability you can trust in CI.

## Features

- **Install vs configuration**: Category scripts are split under `src/scripts/install/` (Homebrew, installers, clones) and `src/scripts/config/` (`defaults write`, dotfiles, Git identity, login shell). Orchestrators run one bundle or both.
- **npm entrypoints**: After `npm ci`, use `npm run installs`, `npm run config`, or `npm run all` (see [npm scripts](#npm-scripts)).
- **Shared helpers**: `utils.sh` centralizes repo paths, `log_error`, safe copy/download helpers, and a single error log path.
- **System defaults**: `config/system-config.sh` applies appearance, input, Finder, Dock, Spotlight, menu bar (clock/battery), Night Shift, security-related settings, and Apple Silicon–friendly `pmset` tuning (see below).
- **CI**: GitHub Actions runs `master.sh --ci` on `macos-latest` (skips `install/pre-install.sh` for speed).

## Quick start

### Prerequisites

- macOS (recent versions; scripts assume Darwin)
- Network access for Homebrew and downloads
- Administrator privileges when `sudo` is required (for example firewall, guest account, system Software Update plist, and `pmset` in `config/system-config.sh`)

### Installation

1. **Clone the repository**

   ```bash
   git clone https://github.com/garretpatten/macOS-setup-scripts
   cd macOS-setup-scripts
   ```

2. **Update submodules** (for dotfiles)

   ```bash
   git submodule update --init --remote --recursive src/dotfiles/
   ```

3. **Install Node dev deps** (needed for `npm run`)

   ```bash
   npm ci
   ```

4. **Make scripts executable**

   ```bash
   chmod +x src/scripts/*.sh \
     src/scripts/install/*.sh \
     src/scripts/config/*.sh
   ```

5. **Run setup**

   ```bash
   npm run all
   # or: bash src/scripts/master.sh
   ```

### npm scripts

| Command            | Runs                                                                                                                                                                       |
| ------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `npm run all`      | Full provisioning (`master.sh`): interleaved installs and configuration (same order as the historical single `master.sh`; see [Execution flow](#execution-flow-mastersh)). |
| `npm run installs` | Install bundle only (`run-install.sh`): Homebrew, external installers, and security repo clones—no `defaults write` or dotfiles.                                           |
| `npm run config`   | Configuration bundle only (`run-config.sh`): macOS defaults, home layout, dotfiles, Git identity, login shell, completion banner.                                          |

Use **`npm run config`** on machines that already have packages but should pick up the latest `defaults`, dotfiles copies, or shell tweaks from this repo.

Bash equivalents:

```bash
bash src/scripts/run-install.sh
bash src/scripts/run-config.sh
bash src/scripts/master.sh
```

### Granular scripts

Run a single category (paths are relative to the repo root):

```bash
bash src/scripts/install/cli.sh
bash src/scripts/config/system-config.sh    # macOS defaults only
bash src/scripts/config/organizeHome.sh
```

`config/shell.sh` is normally invoked by `run-config.sh` / `master.sh` with **`zsh`** (login-shell parity with the prior setup).

## Project structure

```text
macOS-setup-scripts/
├── .github/workflows/
│   └── test-runner.yaml      # CI: bats unit tests + master.sh --ci on macOS runners
├── src/
│   ├── scripts/
│   │   ├── utils.sh           # Paths, logging, safe copy/download helpers
│   │   ├── lib/
│   │   │   └── dotfiles-install.sh  # XDG symlinks and manifest file copies
│   │   ├── master.sh          # Full run: installs + config (interleaved; see below)
│   │   ├── run-install.sh     # Install bundle only (--ci skips pre-install)
│   │   ├── run-config.sh      # Configuration bundle only
│   │   ├── install/
│   │   │   ├── pre-install.sh # Homebrew bootstrap, Xcode CLT, softwareupdate
│   │   │   ├── cli.sh         # CLI formulas
│   │   │   ├── media.sh       # Media casks
│   │   │   ├── productivity.sh
│   │   │   ├── dev.sh         # Dev formulas/casks, NVM, packer.nvim
│   │   │   ├── security.sh    # Security packages, Proton Pass installer, clones
│   │   │   ├── shell.sh       # Terminal fonts, Ghostty, tmux, Oh My Posh, etc.
│   │   │   └── post-install.sh# brew update / upgrade / cleanup
│   │   └── config/
│   │       ├── system-config.sh  # defaults write, firewall, pmset; restarts services
│   │       ├── organizeHome.sh   # Home directory layout
│   │       ├── dotfiles.sh       # Symlink config/ trees; copy home files from manifest
│   │       ├── dotfiles.manifest # Home-directory file copies (VS Code, .zshrc, etc.)
│   │       ├── dev.sh            # Dotfiles, global git config, colima start
│   │       ├── validate-config.sh # Assert package supply-chain cooldown configs
│   │       ├── shell.sh          # Default login shell (chsh)
│   │       └── completion.sh     # Banner + next steps
│   ├── dotfiles/              # Submodule
│   └── assets/                # Completion banner (e.g. apple.txt)
├── tests/                     # bats unit tests (see Testing)
├── setup_errors.log           # Created at repo root when scripts run (gitignored)
└── LICENSE
```

## Execution flow (`master.sh`)

`master.sh` keeps the historical **interleaved** ordering so macOS preferences run before long Homebrew work, development dotfiles apply immediately after dev packages, and shell dotfiles run after `install/post-install.sh`:

1. `install/pre-install.sh` — Homebrew bootstrap, Xcode Command Line Tools, `softwareupdate` (skipped with `master.sh --ci`)
2. `config/system-config.sh` — macOS preferences and security-related system settings
3. `config/organizeHome.sh` — home directory layout
4. `install/cli.sh`, `install/media.sh`, `install/productivity.sh` — category installs
5. `install/dev.sh` — development Homebrew stack, NVM, `packer.nvim`
6. `config/dev.sh` — dotfiles (XDG symlinks + manifest copies), global Git settings, `colima start`
7. `config/validate-config.sh` — assert the package supply-chain cooldown configs are provisioned
8. `install/security.sh` — security packages, Proton Pass installer, `~/Hacking` clones
9. `install/shell.sh` — shell/terminal Homebrew packages
10. `install/post-install.sh` — `brew` maintenance
11. `config/shell.sh` — default login shell (via **`zsh`**)
12. `config/completion.sh` — completion banner

**`run-install.sh`** runs steps **1** (optional) and **4–5**, **8–10** only (no `defaults` or dotfiles). **`run-config.sh`** runs **2**, **3**, **6–7**, **11–12** in order (full configuration pass without installing packages).

## `config/system-config.sh` (macOS defaults)

This script writes user and system preferences and ends by restarting **Dock**, **Finder**, **ControlCenter**, **SystemUIServer**, and **mds** so changes take effect. Highlights:

- **Appearance & UI**: Dark mode, small sidebar icons, reduced window animation for snappier feedback
- **Input**: Classic scrolling, fast key repeat, full keyboard access (Tab through all controls), three-finger drag
- **Security (single `sudo` session)**: Application Firewall on, stealth mode, guest account off, automatic macOS updates via `/Library/Preferences/com.apple.SoftwareUpdate`, plus `pmset` options suited to Apple Silicon (lid wake, TCP keepalive, Power Nap)
- **Hardening & updates**: `.DS_Store` suppression on network/USB volumes, security-related Software Update toggles, Launch Services quarantine prompt off, Crash Reporter dialog off, disk “not ejected properly” notification off, screen-lock password settings
- **Finder & screenshots**: Show extensions and hidden files, path bar, column view, search scoped to the current folder, POSIX path in the title bar, spring-loading for folders, screenshots under `~/Pictures/Screenshots` (directory created before setting the path)
- **Dock & Spotlight**: Autohide, minimize into app icon, no recent apps, faster Dock animations; Spotlight category ordering
- **Menu bar**: Custom clock format; battery percentage hidden (`com.apple.menuextra.battery` and `com.apple.controlcenter` for newer Control Center behavior)
- **Night Shift**: Enabled with sunset–sunrise-style schedule (strength and schedule keys as in the script)

Adjust `config/system-config.sh` if you prefer stricter security (for example keeping quarantine prompts) or different power-management values.

## Helpers (`utils.sh`)

- `log_error` — stderr plus append to `setup_errors.log`
- `run_safe` — run a best-effort command: stderr goes to `setup_errors.log`, a failure logs an `[ERROR]` line but never stops the run
- `run_safe_retry` — `run_safe` with one retry after a short pause, for download-heavy brew steps that can fail transiently on flaky networks
- `ensure_directory` — `mkdir -p` with errors logged
- `copy_file_safe` / `copy_directory_safe` — copy only when source exists and destination is missing
- `download_file_safe` — `curl` with timeouts and validation

## Logging

- **Error log**: `setup_errors.log` at the repository root (see `ERROR_LOG_FILE` in `utils.sh`). The file is gitignored (`*.log`).

## Testing

Tests come in two layers:

- **Unit tests** (`tests/*.bats`, [bats-core](https://github.com/bats-core/bats-core)): fast, pure Bash and filesystem checks for `utils.sh` helpers, `lib/dotfiles-install.sh`, and the `run-install.sh` / `run-config.sh` / `master.sh` orchestration (step order, `--ci`, error logging), plus the leaf `config/dev.sh`, `config/tmux-plugins.sh`, and `config/system-config.sh` logic with fake `git`/`defaults`/`sudo`/`pmset` binaries. Each test runs in a `mktemp -d` sandbox with `HOME` pointed into it, fake `curl`/`zsh` binaries from `tests/stubs/`, and a sandbox `src/scripts` tree whose child scripts only record that they ran. Nothing touches Homebrew or `defaults`, so they run on Linux or macOS.
- **End-to-end** (`master.sh --ci` on `macos-latest`): the full provisioning run, which is the only coverage for the `brew`/`defaults` side effects; the workflow judges the run from the structured `[ERROR]` lines in `setup_errors.log` and checks a per-category sample of installed packages.

Run the unit tests locally (`npm test`, or `bats tests/` directly):

```bash
# macOS
brew install bats-core
brew tap bats-core/bats-core
brew install bats-support bats-assert bats-file
bats tests/
```

```bash
# Debian/Ubuntu (bats, bats-file, bats-assert, bats-support packages)
sudo apt-get install bats bats-file bats-assert bats-support
npm test
```

`tests/helpers/setup.bash` looks for the helper libraries in `$BATS_LIB_PATH`, `/usr/lib`, `/usr/local/lib`, and `/opt/homebrew/lib`.

On push/PR to `master`, **Test Runner** (`.github/workflows/test-runner.yaml`) runs both layers:

- `unit-tests` (ubuntu-latest): ShellCheck on `tests/`, then `bats tests/`.
- `test` (macos-latest, `needs: unit-tests`): `bash src/scripts/master.sh --ci`. That skips `install/pre-install.sh` to avoid long Xcode/OS update steps; the workflow fails the job on any `[ERROR]` line in `setup_errors.log` (except steps impossible on a runner: `chsh`, `colima start`) and verifies a per-category package sample. Docs-only and `.github`-only diffs skip the workflow via `paths-ignore`.

Layout:

```text
tests/
├── utils.bats             # utils.sh helpers
├── dotfiles-install.bats  # lib/dotfiles-install.sh (symlinks, manifest)
├── run-install.bats       # run-install.sh (--ci, order, error log)
├── run-config.bats        # run-config.sh (order, OS guard, error log)
├── master.bats            # master.sh orchestration
├── dev-config.bats        # config/dev.sh (git config branching)
├── tmux-plugins.bats      # config/tmux-plugins.sh (plugin parsing)
├── system-config.bats     # config/system-config.sh (defaults writes)
├── helpers/setup.bash     # sandbox setup, fixture tree builder
├── stubs/                 # fake curl, zsh, git, sudo, defaults, pmset
└── fixtures/              # recording child script, sample files
```

## What gets installed and configured

Illustrative list; see each script under `src/scripts/install/` and `src/scripts/config/` for exact commands.

### Install bundle (`install/`)

#### Pre-install (`install/pre-install.sh`)

- Homebrew (install if missing), `brew update`, `brew upgrade`, `brew cleanup`, analytics off
- Xcode Command Line Tools and system software updates (`softwareupdate`)

#### CLI tools (`install/cli.sh`)

bat, btop, curl, eza, fastfetch, fd, ffmpeg-full, fzf, git, htop, imagemagick-full, jq, lazygit, poppler, resvg, ripgrep, sevenzip, vim, wget, yazi, zoxide — **fd** and **ripgrep** also support Neovim Telescope — then `brew link ffmpeg-full imagemagick-full -f --overwrite` so the `-full` kegs’ binaries are linked

#### Media (`install/media.sh`)

Brave Browser, DuckDuckGo, Spotify, VLC

#### Productivity (`install/productivity.sh`)

- **Homebrew casks**: Balena Etcher, Bruno, Google Chrome,
  Google Gemini (desktop), Notion, Proton Drive, Proton Mail, Zoom
- **Homebrew formula**: Raycast

#### Development (`install/dev.sh`)

- **Homebrew formulas**: Node, Python 3.12, Ruby, Go, Colima, Docker, Docker Compose, GitHub CLI (`gh`), Neovim, Podman, Semgrep, ShellCheck, Tree-sitter, Tree-sitter CLI, Angular CLI
- **Homebrew casks**: Postman, Visual Studio Code
- **Other Homebrew**: Sourcegraph app (from `sourcegraph/app` tap), Sourcegraph CLI (`src-cli`)
- **Also**: NVM (official install script), `packer.nvim` clone for Neovim
- **Neovim / Mason host runtimes** (also used outside the editor): **Node** and **Python 3.12** for npm- and pip-based Mason tools; **Ruby** (keg-only Homebrew Ruby for `gem install`, e.g. Solargraph); **Go** for Go-based Mason tools (`gopls`, `shfmt`, etc.); **Tree-sitter CLI** to compile Treesitter parsers from source (distinct from the `tree-sitter` library formula). **fd** and **ripgrep** for Telescope are installed in `install/cli.sh`.

#### Security (`install/security.sh`)

- **Homebrew casks**: 1Password, 1Password CLI, Proton VPN, Signal, Burp Suite, OWASP ZAP
- **Homebrew formulas**: OpenVPN, ExifTool, Nmap
- **Also**: Proton Pass CLI (install script), clones **PayloadsAllTheThings** and **SecLists** into `~/Hacking/` (directory created if needed)

#### Shell and terminal (`install/shell.sh`)

- **Homebrew formulas**: Oh My Posh (`jandedobbeleer/oh-my-posh/oh-my-posh`), Ghostty, Zsh, tmux, zsh-autosuggestions, zsh-syntax-highlighting
- **Homebrew casks**: Font Awesome Terminal Fonts, Fira Code, Meslo LG Nerd Font, Powerline Symbols, Symbols Only Nerd Font (for terminal icons such as **Yazi**)

#### Post-install (`install/post-install.sh`)

`brew` update, upgrade, and cleanup

### Configuration bundle (`config/`)

#### System defaults (`config/system-config.sh`)

- Firewall, stealth mode, guest account, Software Update and `pmset` behavior (no Homebrew packages)

#### Home layout (`config/organizeHome.sh`)

Creates `~/Books`, `~/Games`, `~/Hacking`, `~/Projects`; removes empty `~/Templates` if present

#### Dotfiles (`config/dotfiles.sh`)

Symlinks all `src/dotfiles/config/` trees into `~/.config/`, then copies home files from `config/dotfiles.manifest` when the destination is missing

#### Development (`config/dev.sh`)

Runs `config/dotfiles.sh`, seeds global Git settings when `~/.gitconfig` is absent, `colima start`

#### Config validation (`config/validate-config.sh`)

Asserts the 7-day package supply-chain cooldown configs (npm, pip, uv, cargo) are present: in the pinned `src/dotfiles` submodule, declared in `config/dotfiles.manifest`, and provisioned into `$HOME`. Exits non-zero and logs to `setup_errors.log` when anything is missing

#### Shell and terminal (`config/shell.sh`)

- Sets default login shell to Zsh (`chsh`)

#### Completion (`config/completion.sh`)

Prints completion notes and `src/assets/apple.txt` when present ([Fastfetch macOS ASCII logo](https://github.com/fastfetch-cli/fastfetch/blob/dev/src/logo/ascii/macos.txt), with color placeholders removed for plain `cat` output)

### Assets

Dotfiles and assets under `src/dotfiles/` and `src/assets/` as copied or referenced by the configuration scripts.

## Troubleshooting

- **Permissions**: Some steps need `sudo`; you may be prompted once per `sudo` invocation (grouped in `config/system-config.sh` where possible).
- **Homebrew**: `install/pre-install.sh` expects to install or use Homebrew if missing.
- **Logs**: Inspect `setup_errors.log` at the repo root after a run.

```bash
tail -n 50 setup_errors.log
```

## Customization

- **New Homebrew items**: Add formulas or casks to the matching file under `src/scripts/install/`, then run `npm run installs` (or `bash src/scripts/run-install.sh`) or the single category script.
- **macOS defaults or dotfiles**: Develop changes in the [dotfiles](https://github.com/garretpatten/dotfiles) repository when editing the submodule; bump this repo’s **`src/dotfiles`** submodule to that commit. Edit `src/scripts/config/` for provisioning tweaks. Run **`npm run config`** / **`bash src/scripts/run-config.sh`** (or `master.sh`) to apply configuration without reinstalling packages.

## Dotfiles integration notes

- **`config/dotfiles.sh`**: Symlinks every **`src/dotfiles/config/<app>/`** tree to **`~/.config/<app>/`**, then copies home-directory files listed in **`config/dotfiles.manifest`** (`.zshrc`, `.vimrc`, VS Code settings). Existing real directories at a target path are moved aside with a timestamped backup before linking.
- **Package supply-chain cooldowns**: The pinned **`src/dotfiles`** carries 7-day publish-age cooldowns for npm (`home/.npmrc`), pip (`config/pip/pip.conf`), uv (`config/uv/uv.toml`), and cargo (`home/.cargo/config.toml`). pip and uv arrive via the XDG symlink pass; npm and cargo are per-file manifest copies. **Never symlink the whole `.cargo` tree** — rustup owns `~/.cargo/bin`, `env`, and the registry. `config/validate-config.sh` asserts all of this after provisioning.
- **OS-specific zsh**: Snippets under **`config/zsh/`** (for example **`darwin.zsh`**) are picked up automatically once **`~/.config/zsh`** is symlinked; no repo-path cache file is required.
- **tmux**: Config lives at **`~/.config/tmux/tmux.conf`** via the XDG symlink pass (no separate **`~/.tmux.conf`** copy).
- **Upstream workflow**: After updating the submodule, run **`npm run config`** (or `master.sh`) to consume changes on this machine.

## Maintainers

[@garretpatten](https://github.com/garretpatten/)

For questions, bug reports, or feature requests, open an issue on this repository.

## License

This project is licensed under the [MIT License](./LICENSE).
