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
- **Work machines**: when **`~/.machine_work`** exists (offered on interactive runs by the dotfiles phase), `src/scripts/lib/machine.sh` skips personal apps at install time — Brave Browser, DuckDuckGo, Spotify, Balena Etcher, Google Gemini, Notion, Proton Drive, Proton Mail, Raycast, Postman, Proton Pass, Proton VPN, and Signal — while keeping the dev, pentest, and work-safe tooling. Nothing is uninstalled, and there is no override: the flag file alone decides.
- **CI**: GitHub Actions runs `master.sh --ci --smoke` (smoke profile) on `macos-latest` for every push/PR, and the full `master.sh --ci` provision weekly and on demand (skips `install/pre-install.sh` in both cases).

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

2. **Install Node dev deps** (needed for `npm run`)

   ```bash
   npm ci
   ```

3. **Make scripts executable**

   ```bash
   chmod +x src/scripts/*.sh \
     src/scripts/install/*.sh \
     src/scripts/config/*.sh
   ```

4. **Run setup**

   ```bash
   npm run all
   # or: bash src/scripts/master.sh
   ```

### Work machines

A machine is treated as a work machine when **`~/.machine_work`** exists (the dotfiles phase offers to create it on interactive runs; see [Dotfiles integration notes](#dotfiles-integration-notes)). On a work machine, `src/scripts/lib/machine.sh`'s central skip list (`brave-browser`, `duckduckgo`, `spotify`, `balenaetcher`, `google-gemini`, `notion`, `proton-drive`, `proton-mail`, `raycast`, `postman`, `proton-pass`, `protonvpn`, `signal`) is filtered out of the `brew install` lines in `install/media.sh`, `install/productivity.sh`, `install/dev.sh`, and `install/security.sh`, plus the Proton Pass CLI install script in `install/security.sh` (same `proton-pass` identifier) and the official Proton Drive CLI in `install/security.sh` (same `proton-drive` identifier as the desktop cask), and each skipped app logs a plain `Skipping <app> (work machine)` line. Skipped apps are never uninstalled, and a machine without the flag file installs everything as before.

### npm scripts

| Command            | Runs                                                                                                                                                                                               |
| ------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `npm run all`      | Full provisioning (`master.sh`): interleaved installs and configuration (same order as the historical single `master.sh`; see [Execution flow](#execution-flow-mastersh)).                         |
| `npm run installs` | Install bundle only (`run-install.sh`): Homebrew, external installers, and security repo clones—no `defaults write` or dotfiles.                                                                   |
| `npm run config`   | Configuration bundle only (`run-config.sh`): macOS defaults, home layout, dotfiles (the `~/Projects/dotfiles` clone is cloned on demand if missing), Git identity, login shell, completion banner. |

Use **`npm run config`** on machines that already have packages but should pick up the latest `defaults` or re-link dotfiles from the clone.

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
│   └── test-runner.yaml      # CI: bats unit tests + smoke profile (--ci --smoke) per PR, full master.sh --ci weekly/dispatch
├── src/
│   ├── scripts/
│   │   ├── utils.sh           # Paths, logging, safe copy/download helpers
│   │   ├── lib/
│   │   │   ├── dotfiles-install.sh  # Clone resolution, XDG symlinks, hybrids, home links, work gates
│   │   │   └── projects.sh         # Clone all garretpatten repos via system-scripts clone-all.sh
│   │   ├── master.sh          # Full run: installs + config (interleaved; see below)
│   │   ├── run-install.sh     # Install bundle only (--ci/--smoke skips pre-install)
│   │   ├── run-config.sh      # Configuration bundle only
│   │   ├── install/
│   │   │   ├── pre-install.sh # Homebrew bootstrap, Xcode CLT, softwareupdate
│   │   │   ├── cli.sh         # CLI formulas
│   │   │   ├── media.sh       # Media casks
│   │   │   ├── productivity.sh
│   │   │   ├── dev.sh         # Dev formulas/casks, NVM, opencode CLI, clone-all
│   │   │   ├── security.sh    # Security packages, Proton Pass installer, clones
│   │   │   ├── shell.sh       # Terminal fonts, Ghostty, tmux, Oh My Posh, etc.
│   │   │   └── post-install.sh# brew update / upgrade / cleanup
│   │   └── config/
│   │       ├── system-config.sh  # defaults write, firewall, pmset; restarts services
│   │       ├── organizeHome.sh   # Home directory layout
│   │       ├── dotfiles.sh       # Symlink/links from the ~/Projects/dotfiles clone
│   │       ├── dotfiles-sync.sh  # Daily launchd job: ff-only pull → submodules → relink → nvim restore
│   │       ├── dotfiles.manifest # Home-directory link entries, copy-if-missing files, and pinned url downloads
│   │       ├── dev.sh            # Dotfiles, global git config, colima start
│   │       ├── validate-config.sh # Assert the dotfiles tier model + cooldown configs
│   │       ├── shell.sh          # Default login shell (chsh)
│   │       └── completion.sh     # Banner + next steps
│   └── assets/                # Completion banner (e.g. apple.txt)
├── tests/                     # bats unit tests (see Testing)
├── setup_errors.log           # Created at repo root when scripts run (gitignored)
└── LICENSE
```

Dotfiles are **not stored in this repository**: provisioning keeps a standalone clone of [garretpatten/dotfiles](https://github.com/garretpatten/dotfiles) at **`~/Projects/dotfiles`** (cloned on demand) and links every configuration back to it.

## Execution flow (`master.sh`)

`master.sh` keeps the historical **interleaved** ordering so macOS preferences run before long Homebrew work, development dotfiles apply immediately after dev packages, and shell dotfiles run after `install/post-install.sh`:

1. `install/pre-install.sh` — Homebrew bootstrap, Xcode Command Line Tools, `softwareupdate` (skipped with `master.sh --ci` and `--smoke`)
2. `config/system-config.sh` — macOS preferences and security-related system settings
3. `config/organizeHome.sh` — home directory layout
4. `install/cli.sh`, `install/media.sh`, `install/productivity.sh` — category installs
5. `install/dev.sh` — development Homebrew stack, NVM, opencode CLI, clone-all (every garretpatten repo into `~/Projects`)
6. `config/dev.sh` — dotfiles (XDG symlinks + home-file links from the clone + the daily-sync LaunchAgent), global Git settings (always-ensure parity writes), desktop picture, `colima start`
7. `config/validate-config.sh` — assert the dotfiles tier model, package supply-chain cooldown configs, git identity parity, the manifest url wallpaper, and the daily-sync LaunchAgent are provisioned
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
- **Daily-sync log**: `~/.local/state/dotfiles-sync.log` (see **Daily sync** under [Dotfiles integration notes](#dotfiles-integration-notes)) records every scheduled sync run.

## Testing

Tests come in two layers:

- **Unit tests** (`tests/*.bats`, [bats-core](https://github.com/bats-core/bats-core)): fast, pure Bash and filesystem checks for `utils.sh` helpers, `lib/dotfiles-install.sh` and `lib/projects.sh` (against a sandboxed `~/Projects/dotfiles` clone seeded from `tests/fixtures/dotfiles` — no network), the `run-install.sh` / `run-config.sh` / `master.sh` orchestration (step order, `--ci`, `--smoke`, clone ensuring, error logging), the leaf install scripts' CORE/HEAVY `--smoke` tiers (`smoke-mode.bats`), the work-machine gate (`machine.bats`), and the daily dotfiles-sync job (`dotfiles-sync.bats`, exercising pull/dirty/diverged semantics against a real local git origin — no network). Each test runs in a `mktemp -d` sandbox with `HOME` pointed into it, fake binaries from `tests/stubs/` (`brew`, `git`, `curl`, `defaults`, `sudo`, `pmset`, `osascript`, `launchctl`, `nvim`, `tldr`, …), and a sandbox `src/scripts` tree whose child scripts only record that they ran. Nothing touches Homebrew or `defaults`, so they run on Linux or macOS.
- **Smoke profile** (`master.sh --ci --smoke` on `macos-latest`, every push/PR): each install script's CORE tier only — one formula pour, one cask per category, both third-party taps (`src-cli`, `oh-my-posh`), two `curl | bash` installers (nvm, opencode CLI) — plus the entire config side. ~5–7 min of in-job time instead of the ~27 min full provision.
- **Full provision** (`master.sh --ci` on `macos-latest`, weekly schedule + `workflow_dispatch`): the complete workstation provision, which is the only coverage for the heavy brew side effects; the workflow judges the run from the structured `[ERROR]` lines in `setup_errors.log` and checks a per-category sample of installed packages.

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

On push/PR to `master`, **Test Runner** (`.github/workflows/test-runner.yaml`) runs both layers; the full provision runs on a weekly schedule (Mondays 06:00 UTC) and via `workflow_dispatch`:

- `unit-tests` (ubuntu-latest): ShellCheck on `tests/`, then `bats tests/`.
- `smoke` (macos-latest, in parallel — no `needs`): `bash src/scripts/master.sh --ci --smoke`. That skips `install/pre-install.sh` and keeps only each install script's CORE tier; the workflow fails the job on any `[ERROR]` line in `setup_errors.log` (except steps impossible on a runner: `chsh`; `colima start` and the `post-install.sh` brew refresh are skipped outright in CI via `MACOS_SETUP_CI`/`SMOKE_MODE`) and verifies a per-category package sample. Docs-only and `.github`-only diffs skip the workflow via `paths-ignore`.
- `test` (macos-latest, scheduled/dispatch only): the full `bash src/scripts/master.sh --ci` provision, with a Homebrew download cache and batched package verification.

Both macOS jobs share a `concurrency` group with `cancel-in-progress`, so a new push cancels the superseded run instead of queueing behind it.

Layout:

```text
tests/
├── utils.bats             # utils.sh helpers
├── dotfiles-install.bats  # lib/dotfiles-install.sh (clone, symlinks, hybrids, machine flag, sync agent)
├── dotfiles-sync.bats     # config/dotfiles-sync.sh (daily job: pull, dirty, diverged) + dotfiles.sh wiring
├── projects.bats          # lib/projects.sh (clone-all delegation)
├── validate-config.bats   # config/validate-config.sh (tier model, cooldowns, sync agent)
├── run-install.bats        # run-install.sh (--ci/--smoke, order, error log)
├── run-config.bats         # run-config.sh (order, OS guard, clone ensuring)
├── master.bats             # master.sh orchestration
├── smoke-mode.bats         # leaf-script CORE/HEAVY --smoke tiers
├── dev-config.bats         # config/dev.sh (git config branching, CI colima guard)
├── tmux-plugins.bats       # config/tmux-plugins.sh (plugin parsing)
├── system-config.bats      # config/system-config.sh (defaults writes)
├── helpers/setup.bash      # sandbox setup, fixture tree builder
├── stubs/                  # fake brew, curl, zsh, git, sudo, defaults, pmset, osascript, launchctl, nvim, tldr
└── fixtures/              # recording child script, dotfiles clone fixture, sample files
```

## What gets installed and configured

Illustrative list; see each script under `src/scripts/install/` and `src/scripts/config/` for exact commands.

### Install bundle (`install/`)

#### Pre-install (`install/pre-install.sh`)

- Homebrew (install if missing), `brew update`, `brew upgrade`, `brew cleanup`, analytics off
- Xcode Command Line Tools and system software updates (`softwareupdate`)

#### CLI tools (`install/cli.sh`)

bat, age, btop, curl, eza, fastfetch, fd, ffmpeg-full, fzf, git, htop, imagemagick-full, jq, lazygit, poppler, resvg, ripgrep, sevenzip, vim, wget, yazi, zoxide — **fd** and **ripgrep** also support Neovim Telescope — then `brew link ffmpeg-full imagemagick-full -f --overwrite` so the `-full` kegs’ binaries are linked

#### Media (`install/media.sh`)

Brave Browser, DuckDuckGo, Spotify, VLC

#### Productivity (`install/productivity.sh`)

- **Homebrew casks**: Balena Etcher, Bruno, Google Chrome,
  Google Gemini (desktop), Grok Bot, KeepassXC, Notion, Obsidian, Proton
  Drive, Proton Mail, Standard Notes, Steam, Zoom
- **Homebrew formula**: Raycast

#### Development (`install/dev.sh`)

- **Homebrew formulas**: Node, Python 3.12, Ruby, Go, Colima, Docker, Docker Compose, GitHub CLI (`gh`), Neovim, Podman, Semgrep, ShellCheck, Tree-sitter, Tree-sitter CLI, Angular CLI
- **Homebrew casks**: Postman, Visual Studio Code
- **Other Homebrew**: Sourcegraph CLI (`src-cli` from `sourcegraph/src-cli`)
- **Also**: NVM (official install script), the **opencode CLI** (official `curl | bash` installer, skipped when `~/.opencode/bin/opencode` already exists; PATH arrives via the dotfiles `.zshrc`), and project cloning — every non-archived [garretpatten](https://github.com/garretpatten) repository (dotfiles included) is cloned into `~/Projects` by delegating to [`git-scripts/clone-all.sh`](https://github.com/garretpatten/system-scripts) (bootstrapped on demand), skipping what already exists; `GITHUB_TOKEN` (when exported) unlocks private repositories
- **Neovim / Mason host runtimes** (also used outside the editor): **Node** and **Python 3.12** for npm- and pip-based Mason tools; **Ruby** (keg-only Homebrew Ruby for `gem install`, e.g. Solargraph); **Go** for Go-based Mason tools (`gopls`, `shfmt`, etc.); **Tree-sitter CLI** to compile Treesitter parsers from source (distinct from the `tree-sitter` library formula). **fd** and **ripgrep** for Telescope are installed in `install/cli.sh`.

#### Security (`install/security.sh`)

- **Homebrew casks**: 1Password, 1Password CLI, Tailscale (`tailscale-app`, the standalone GUI; installed on work machines too; sign in yourself from the app or with `tailscale up` after CLI integration is enabled), Proton VPN, Signal, Burp Suite, OWASP ZAP
- **Homebrew formulas**: OpenVPN, ExifTool, Nmap
- **Also**: Proton Pass CLI (install script; also skipped on work machines under the `proton-pass` identifier), official Proton Drive CLI (binary from [proton.me/download/drive/cli](https://proton.me/download/drive/cli/index.html), SHA-512 verified, installed to `/usr/local/bin`; skipped on work machines under the `proton-drive` identifier; sign in yourself with `proton-drive auth login`), clones **PayloadsAllTheThings** and **SecLists** into `~/Hacking/` (directory created if needed)

#### Shell and terminal (`install/shell.sh`)

- **Homebrew formulas**: Oh My Posh (`jandedobbeleer/oh-my-posh/oh-my-posh`), Ghostty, Zsh, tmux, zsh-autosuggestions, zsh-syntax-highlighting
- **Homebrew casks**: Font Awesome Terminal Fonts, Fira Code, Meslo LG Nerd Font, Powerline Symbols, Symbols Only Nerd Font (for terminal icons such as **Yazi**)

#### Post-install (`install/post-install.sh`)

`brew` update, upgrade, and cleanup

### Configuration bundle (`config/`)

#### System defaults (`config/system-config.sh`)

- Firewall, stealth mode, guest account, Software Update and `pmset` behavior (`displaysleep 0`: the display never auto-sleeps, mirroring ubuntu's `idle-delay 0`)

#### Home layout (`config/organizeHome.sh`)

Creates `~/Books`, `~/Games`, `~/Hacking`, `~/Projects`; removes empty `~/Templates` if present

#### Dotfiles (`config/dotfiles.sh`)

Dotfiles live once, as a standalone clone at **`~/Projects/dotfiles`** (cloned on demand by `master.sh` / `run-config.sh`). `config/dotfiles.sh` symlinks each clone **`config/<app>/`** tree into **`~/.config/`**, keeps real dirs with linked entries for the **`opencode`** (runtime writes) and **`ghostty`** (generated per-OS entry) hybrids, links/copies home files from `config/dotfiles.manifest`, backs up a stale **`~/.tmux.conf`** shim, installs the daily-sync LaunchAgent (**`com.garretpatten.dotfiles-sync`**, see **Daily sync** under [Dotfiles integration notes](#dotfiles-integration-notes)), and — on interactive runs — asks whether to create the **`~/.machine_work`** work-machine flag (CI never creates it). On work machines the pass also links the **`opencode.work.jsonc`** and **`home/.npmrc.work`** variants instead of the personal files, links opencode skills per-entry so machine-local work skills survive, and never links the clone's **`githooks`** (MDM/company tooling deploys and owns hooks there)

#### Development (`config/dev.sh`)

Runs `config/dotfiles.sh`, then always-ensure global Git settings (idempotent writes so machines with an existing `~/.gitconfig` converge — `osxkeychain` base helper, `init.defaultBranch master`, GPG signing with `user.signingkey 64E5152761C10A3B`, and per-URL `gh auth git-credential` helpers for github.com/gist with `useHttpPath`), sets the desktop picture from the manifest wallpaper asset when it exists (skipped in CI), and `colima start`

#### Config validation (`config/validate-config.sh`)

Asserts the dotfiles tier model (Tier-1 `~/.config` symlinks, the `opencode`/`ghostty` hybrid entries, home-file links — all resolving into the `~/Projects/dotfiles` clone) and the 7-day package supply-chain cooldown configs (npm, pip, uv, cargo, bundler) present in the clone, declared in `config/dotfiles.manifest`, and provisioned into `$HOME` — accepting the work-machine targets (work npmrc/opencode variants, per-entry opencode skills, no githooks link) where **`~/.machine_work`** exists — plus the direct provisioning outcomes: the git identity parity settings, the manifest url wallpaper asset, the opencode CLI binary, and the daily-sync LaunchAgent (installed, and — outside CI, where the `launchctl` bootstrap is skipped — loaded). Exits non-zero and logs to `setup_errors.log` when anything is missing

#### Shell and terminal (`config/shell.sh`)

- Sets default login shell to Zsh (`chsh`)

#### Completion (`config/completion.sh`)

Prints completion notes and `src/assets/apple.txt` when present ([Fastfetch macOS ASCII logo](https://github.com/fastfetch-cli/fastfetch/blob/dev/src/logo/ascii/macos.txt), with color placeholders removed for plain `cat` output)

### Assets

Static assets under `src/assets/` (completion banner); dotfiles are consumed from the standalone `~/Projects/dotfiles` clone, never stored here.

## Troubleshooting

- **Permissions**: Some steps need `sudo`; you may be prompted once per `sudo` invocation (grouped in `config/system-config.sh` where possible).
- **Homebrew**: `install/pre-install.sh` expects to install or use Homebrew if missing.
- **Logs**: Inspect `setup_errors.log` at the repo root after a run.

```bash
tail -n 50 setup_errors.log
```

## Customization

- **New Homebrew items**: Add formulas or casks to the matching file under `src/scripts/install/`, then run `npm run installs` (or `bash src/scripts/run-install.sh`) or the single category script.
- **macOS defaults or dotfiles**: substantive configs belong upstream in the [dotfiles](https://github.com/garretpatten/dotfiles) repository — land the change there, pull the `~/Projects/dotfiles` clone, and re-run **`npm run config`**. Edit `src/scripts/config/` for provisioning tweaks, and run **`npm run config`** / **`bash src/scripts/run-config.sh`** (or `master.sh`) to apply configuration without reinstalling packages.

## Dotfiles integration notes

- **Source of truth**: dotfiles are consumed read-only from the standalone clone at **`~/Projects/dotfiles`** (canonical URL, cloned on demand; the path is recorded in `~/.dotfiles_path` for `home/.zshrc`). **`config/dotfiles.sh`** symlinks each clone **`config/<app>/`** tree to **`~/.config/<app>/`**; existing real directories at a target path are moved aside with a timestamped backup before linking.
- **Daily sync (owned here)**: machines converge by pulling the clone — **never by re-provisioning**. `config/dotfiles.sh` installs a user-level LaunchAgent, **`~/Library/LaunchAgents/com.garretpatten.dotfiles-sync.plist`**, and (re)loads it via `launchctl bootstrap`; it runs **`config/dotfiles-sync.sh`** daily at 12:00 (a Mac asleep at the interval runs the job on wake). The job, in order: fast-forward-only `git pull` of the clone → pinned `git submodule update --init --recursive` (never `--remote`, so obsidian-skills stays at its recorded commit) → the idempotent relink pass (newly added apps plus the `opencode`/`ghostty` hybrids) → `nvim --headless "+Lazy! restore" +qa` so plugins match `lazy-lock.json`. A dirty, diverged, or unreachable clone is **skipped and reported**: the job logs to **`~/.local/state/dotfiles-sync.log`**, sends at most one desktop notification naming the failure, exits 0, and retries the next day — it never stashes, resets, or forces, never prompts, and never restarts running apps. Notifications fire only on failure; suppress them per machine with **`DOTFILES_SYNC_NOTIFY=0`** in **`~/.local_extras`** (the same variable as the ubuntu-setup-scripts systemd job, so one line quiets every OS). CI skips the `launchctl` bootstrap (`MACOS_SETUP_CI`, like `colima start`), and `config/validate-config.sh` then asserts the installed plist only.
- **Hybrid apps**: **`opencode`** keeps a real **`~/.config/opencode/`** with `AGENTS.md`, `commands`, `opencode.jsonc`, `skills`, and `cli.json` linked into the clone (a whole-dir symlink would leak OpenCode's runtime writes back into the clone). **`ghostty`** keeps a real dir with a generated entry that `config-file`-includes the clone's `base.conf` plus `macos.conf` on Darwin (`linux.conf` elsewhere) and a `themes` symlink — Ghostty has no conditional includes, so per-OS selection happens at provision time.
- **Home files link, not copy**: `config/dotfiles.manifest` **`link`** entries (`~/.zshrc`, `~/.zshenv`, `~/.vimrc`, `~/.npmrc`, `~/.cargo/config.toml`) symlink into the clone so pulls flow straight through; an existing non-link destination is backed up as `<dest>.dotfiles-bak-<ts>`. **`file`** entries stay copy-if-missing (`~/.bashrc`, `~/.bundle/config`, VS Code settings). **Never symlink the whole `.cargo` tree** — rustup owns `~/.cargo/bin`, `env`, and the registry.
- **Package supply-chain cooldowns**: the dotfiles clone carries 7-day publish-age cooldowns for npm (`home/.npmrc`), pip (`config/pip/pip.conf`), uv (`config/uv/uv.toml`), and cargo (`home/.cargo/config.toml`). pip and uv arrive via the XDG symlink pass; npm and cargo are per-file manifest links. `config/validate-config.sh` asserts all of this (symlink-aware) after provisioning.
- **Work machines**: `home/.zshrc` sources the synced `config/zsh/work.zsh` layer only where **`~/.machine_work`** exists. Provisioning asks once on interactive runs (default: not a work machine) and refreshes an existing flag without asking; CI and other non-interactive runs never create it. The same flag gates the link pass: **`opencode.work.jsonc`** links as `~/.config/opencode/opencode.jsonc`, **`home/.npmrc.work`** links as `~/.npmrc` (manifest `link-personal`/`link-work` kinds), opencode skills link per-entry into a real `~/.config/opencode/skills/` so machine-local work skills survive, and the clone's **`config/githooks`** is never linked — MDM/company tooling deploys and owns hooks on work machines. The install side consumes the same flag through `src/scripts/lib/machine.sh` to skip personal apps at install time. Secrets stay in `~/.local_extras`, never in the clone.
- **tmux**: tmux reads **`~/.config/tmux/tmux.conf`** via the XDG symlink pass; a stale **`~/.tmux.conf`** shim is backed up out of the way so it cannot shadow the real config.
- **Upstream workflow**: the daily-sync LaunchAgent pulls the clone and reconciles links automatically, so machines converge without re-provisioning. Re-running **`npm run config`** (or `master.sh`) stays the tool for manifest/home-file changes, a fresh machine, or after editing provisioning itself.

## Maintainers

[@garretpatten](https://github.com/garretpatten/)

For questions, bug reports, or feature requests, open an issue on this repository.

## License

This project is licensed under the [MIT License](./LICENSE).
