# AGENTS.md

Guidance for coding agents working in **macOS-setup-scripts**.

## Repository standards

[garretpatten/github-standards](https://github.com/garretpatten/github-standards) is the
**canonical source of truth** for how every `garretpatten` repository must be structured
and maintained: license, security policy, contributing, community files, README
branding, CODEOWNERS, branch protection, pull requests, signed commits, Dependabot,
dependency hygiene, secret hygiene, workflow permissions, action pinning, repository
metadata, CI and quality, and exceptions.

- **Before starting any task**, read the current standards from the source of truth
  rather than from memory or a cached copy — they change over time. The standards index
  is at <https://github.com/garretpatten/github-standards#standards-files>; fetch raw
  files from
  `https://raw.githubusercontent.com/garretpatten/github-standards/master/<standard>.md`
  (via web fetch, `curl`, or `gh api`) and read every standard relevant to the task.
- **While working**, apply the standards to every change: workflows, dependency files,
  community files, repository metadata, and commit practices must conform to the
  standards as they exist at the time of the change.
- **When you detect drift** — this repository lagging behind a standard that changed —
  bring the repository back in line as part of normal work and call it out in your
  summary. If an update would be large or ambiguous, propose it instead of applying it
  silently.
- **Before finishing**, confirm the work satisfies the
  [verification](https://github.com/garretpatten/github-standards/blob/master/verification.md)
  standard and that local checks pass.
- For a full compliance review, use the `github-audit` skill, which audits a repository
  against these standards and reports numbered findings.

## Repository summary

- Bash automation for provisioning a development-focused macOS environment (Homebrew, dotfiles, `defaults write`, and related setup).
- **Orchestrators**: `src/scripts/master.sh` (full run, **interleaved** install + config order), `src/scripts/run-install.sh` (packages only), `src/scripts/run-config.sh` (`defaults`, dotfiles, shell hooks). **npm**: `npm run all` / `installs` / `config` (see `package.json` and `README.md`).
- **Shared helpers**: `src/scripts/utils.sh` — defines `SCRIPTS_DIR` (always `src/scripts/`), `PROJECT_ROOT`, and `ERROR_LOG_FILE`. **`src/scripts/lib/dotfiles-install.sh`** — `dotfiles_root`/`ensure_dotfiles_clone` (standalone clone at `~/Projects/dotfiles`, cloned on demand), XDG symlinks, the opencode/ghostty hybrids, manifest-driven home-file links/copies, the daily-sync LaunchAgent installer, the `~/.machine_work` prompt, and the work-machine provisioning gates (work variant links for opencode/npmrc, per-entry opencode skills, and no githooks link; the `is_work_machine` gate comes from `lib/machine.sh`). **`src/scripts/lib/machine.sh`** — `is_work_machine`/`should_install_app` plus the central work-skip list that drops personal apps from the `brew install` lines on work machines. **`src/scripts/lib/projects.sh`** — `run_clone_all`, which clones every garretpatten repo into `~/Projects` via system-scripts `clone-all.sh`.
- Dotfiles are consumed read-only from the standalone clone at **`~/Projects/dotfiles`** (never a nested copy inside this repository). **`install/*.sh`** installs packages; **`config/*.sh`** applies `defaults`, dotfiles, Git identity, `chsh`, etc. **`config/dotfiles.sh`** symlinks clone **`config/<app>/`** trees into **`~/.config`** (real dirs with linked entries for the `opencode`/`ghostty` hybrids), links home files from **`config/dotfiles.manifest`** `link` entries (copies `file` entries), retires a stale `~/.tmux.conf` shim, installs the daily-sync LaunchAgent, and prompts for the `~/.machine_work` work gate. **`config/dev.sh`** invokes dotfiles setup plus Git identity and Colima.
- **Daily dotfiles sync (owned here)**: `config/dotfiles.sh` installs the user-level LaunchAgent **`com.garretpatten.dotfiles-sync`** (`install_dotfiles_sync_agent`, `~/Library/LaunchAgents`, daily `StartCalendarInterval` at 12:00, `launchctl` bootout + bootstrap). Its job, **`config/dotfiles-sync.sh`**, converges machines without re-provisioning: fast-forward-only `git pull` of the clone → pinned `submodule update --init --recursive` → the #66 relink pass (newly added apps + the opencode/ghostty hybrids) → `nvim --headless "+Lazy! restore" +qa`. A dirty, diverged, or unreachable clone is **skipped and notified** (exit 0; never stash/reset/force; retry next run). Notifications fire only on failure — at most one per run, via `osascript` — and are suppressed per machine with `DOTFILES_SYNC_NOTIFY=0` in `~/.local_extras` (same variable as ubuntu-setup-scripts' systemd job). The log is `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-sync.log`. CI skips the launchctl bootstrap (`MACOS_SETUP_CI`, like `colima start`), and `config/validate-config.sh` asserts the installed plist always and the loaded agent outside CI.
- User-facing docs: `README.md`.
- CI on pull requests:
  - **Quality Checks** (`.github/workflows/quality-checks.yaml`) — markdownlint, Prettier, ShellCheck, yamllint via [garretpatten/quality-checks](https://github.com/garretpatten/quality-checks).
  - **Test Runner** (`.github/workflows/test-runner.yaml`) — `unit-tests` runs ShellCheck on `tests/` and `bats tests/` on `ubuntu-latest`; `test` runs `bash src/scripts/master.sh --ci` on `macos-latest` (skips `install/pre-install.sh`).
- Unit tests: `tests/*.bats` (bats-core with bats-support/assert/file). Run `bats tests/` after changing `utils.sh`, `run-install.sh`, or `master.sh`. Orchestrators keep a `BASH_SOURCE` main guard so tests can source them.

## Layout

```text
src/scripts/
  utils.sh, master.sh, run-install.sh, run-config.sh
  lib/                # dotfiles-install.sh (clone resolution, symlinks,
                      # hybrids, sync-agent install, machine flag),
                      # projects.sh (clone-all),
                      # machine.sh (work-machine install gate)
  install/            # Homebrew, external installers, clones (per category)
  config/             # defaults write, dotfiles, the daily dotfiles-sync
                      # launchd job, shell tweaks, completion banner
src/assets/           # Static assets (e.g. apple.txt)
tests/                # bats unit tests, helpers/, stubs/, fixtures/
.github/workflows/    # GitHub Actions
```

## Dotfiles standalone clone

Machines keep one persistent clone of
[garretpatten/dotfiles](https://github.com/garretpatten/dotfiles) at
**`~/Projects/dotfiles`**; configuration symlinks and home-file links point
into it, and `dotfiles_root()` clones it on demand from the canonical URL.
`~/.config` symlinks and home links must target that clone — **never** a
nested copy of the dotfiles files inside this repository. `master.sh` and
`run-config.sh` call `ensure_dotfiles_clone` before any config step (it also
inits the clone's pinned submodules and records the path in
`~/.dotfiles_path` for `home/.zshrc`).

Machines **converge by pulling the clone daily, never by re-provisioning**:
the LaunchAgent `config/dotfiles.sh` installs (see the summary above) runs
`config/dotfiles-sync.sh` once a day — ff-only pull, pinned submodules, the
relink pass, and the nvim plugin restore — with skip-and-notify semantics
for dirty or diverged clones. Re-running provisioning stays for manifest
changes, fresh machines, and provisioning edits.

If a dotfiles change is needed, land it in the `dotfiles` repository; the
daily sync job pulls the clone and relinks on the next scheduled run, and
re-running `npm run config` forces it immediately — provisioning never
edits inside the clone.

The `~/.machine_work` flag (work-machine gate for the synced
`config/zsh/work.zsh` layer) is created only by an interactive prompt in the
dotfiles phase: an existing flag is refreshed, a missing one asks (default:
not a work machine), and CI or any non-interactive run never creates it.
Nothing ever removes it. The same flag gates the dotfiles link pass: the
clone's `config/githooks` is never linked (MDM/company tooling deploys and
owns hooks on work machines), `config/opencode/opencode.work.jsonc` links as
`~/.config/opencode/opencode.jsonc`, `home/.npmrc.work` links as `~/.npmrc`
(manifest `link-personal`/`link-work` kinds), and opencode skills link
per-entry so machine-local work skills survive. The install side consumes
the same flag through `src/scripts/lib/machine.sh`: on a work machine
`should_install_app` filters the personal apps on the central skip list out
of the `brew install` lines (and the Proton Pass CLI install script in
`install/security.sh`, gated by the same `proton-pass` identifier, and the
official Proton Drive CLI in `install/security.sh`, gated by the same
`proton-drive` identifier as the desktop cask) —
install-time only, nothing is uninstalled, no CLI/env override — logging
each skip as a plain
`Skipping <app> (work machine)` line that must never carry an `[ERROR]`
prefix, so the CI error-log judging is unaffected.

## Shell script conventions

- Use `#!/bin/bash` and `set` behavior consistent with neighboring scripts.
- Shell files are formatted with **shfmt** (CI runs bare `shfmt -d`, which reads
  `.editorconfig`): 4-space indent, no space after redirects, binary operators
  at end of line. Run `shfmt -d` before finalizing; `shfmt -w` fixes.
- Source shared code with a ShellCheck hint. Scripts in **`install/`** or **`config/`**:

  ```bash
  # shellcheck source=../utils.sh
  source "$(dirname "$0")/../utils.sh"
  ```

  Top-level scripts next to **`utils.sh`** may use `# shellcheck source=utils.sh` and `source "$(dirname "$0")/utils.sh"`.

- Prefer `utils.sh` helpers (`log_error`, `ensure_directory`, `copy_file_safe`, and so on) over duplicating logic.
- Append recoverable command failures with `2>>"$ERROR_LOG_FILE" || true` where other scripts already do.
- Keep changes scoped to the requested task; avoid unrelated refactors or drive-by formatting outside touched files.

## Linter configuration

| Tool              | Config                                      | Notes                                            |
| ----------------- | ------------------------------------------- | ------------------------------------------------ |
| markdownlint-cli2 | `.markdownlint.yaml`, `.markdownlintignore` | MD013 (line length) is off                       |
| Prettier          | `.prettierrc`, `.prettierignore`            | Build/tooling output is ignored at repo root     |
| ShellCheck        | `.shellcheckrc`                             | `external-sources=true`, `source-path=SCRIPTDIR` |
| shfmt             | `.editorconfig`                             | Reads EditorConfig; 4-space shell indent         |
| yamllint          | `.yamllint`                                 | Line length max 80; `document-start` disabled    |

## Required quality gate

**Before you finalize any change** (end of task, commit, or PR), you **must** run all
five linters below on every file you added or modified (and on any new files you
created). Do not skip this step.

1. Fix reported issues (use auto-fix flags where noted).
2. Re-run checks until all five pass.
3. In your final message, state that the linters passed or list anything you
   could not run and why.

The shared [garretpatten/quality-checks](https://github.com/garretpatten/quality-checks)
workflow auto-enables additional tools from the PR diff (shfmt, editorconfig,
typos, and others — see the [CI and quality
standard](https://github.com/garretpatten/github-standards/blob/master/ci-and-quality.md)).
The five local checks cover the common failures; when adding file types beyond
shell/YAML/Markdown/JSON, check the standard for the matching tool before
opening a PR.

If a tool is missing locally, install it (see [Prerequisites](#prerequisites))
or use the `npx` / `pip3` invocations below. Do not mark work complete while
known lint failures remain in changed paths.

## Prerequisites

From the repository root:

```bash
npm ci
```

Install CLI tools if needed (macOS examples):

```bash
brew install shellcheck shfmt
pip3 install yamllint
npm install -g markdownlint-cli2   # optional; npx works without global install
```

Prettier is provided by this repo’s `package.json` after `npm ci`.

## Running linters

Run commands from the **repository root** so config files are discovered.

### Changed files only (typical)

Set a diff base (adjust branch name if needed):

```bash
BASE_REF="${BASE_REF:-origin/master}"
git fetch origin master 2>/dev/null || true
```

Collect paths you changed:

```bash
mapfile -t MD_FILES < <(git diff --name-only --diff-filter=ACMR "${BASE_REF}"...HEAD | grep -E '\.(md|markdown)$' || true)
mapfile -t SH_FILES < <(git diff --name-only --diff-filter=ACMR "${BASE_REF}"...HEAD | grep -E '\.(sh|bash|zsh)$' || true)
# CI also shfmts changed extensionless files with a shell shebang (test stubs).
mapfile -t SH_STUBS < <(git diff --name-only --diff-filter=ACMR "${BASE_REF}"...HEAD | grep -E '^tests/stubs/' || true)
mapfile -t YAML_FILES < <(git diff --name-only --diff-filter=ACMR "${BASE_REF}"...HEAD | grep -E '\.(yml|yaml)$' || true)
mapfile -t PRETTIER_FILES < <(git diff --name-only --diff-filter=ACMR "${BASE_REF}"...HEAD | grep -E '\.(js|jsx|ts|tsx|json|css|scss|md|yml|yaml)$' || true)
```

Then run (skip a tool when its file list is empty):

```bash
# markdownlint — check
[[ ${#MD_FILES[@]} -gt 0 ]] && markdownlint-cli2 "${MD_FILES[@]}"

# markdownlint — fix, then re-check
[[ ${#MD_FILES[@]} -gt 0 ]] && markdownlint-cli2 --fix "${MD_FILES[@]}"

# Prettier — check (matches CI)
[[ ${#PRETTIER_FILES[@]} -gt 0 ]] && npx prettier --no-error-on-unmatched-pattern --check "${PRETTIER_FILES[@]}"

# Prettier — write, then re-check
[[ ${#PRETTIER_FILES[@]} -gt 0 ]] && npx prettier --no-error-on-unmatched-pattern --write "${PRETTIER_FILES[@]}"

# ShellCheck
[[ ${#SH_FILES[@]} -gt 0 ]] && shellcheck "${SH_FILES[@]}" tests/stubs/*

# shfmt — check (mirrors CI: bare `shfmt -d` on *.sh/*.bash/*.zsh plus any
# changed extensionless file with a shell shebang, e.g. tests/stubs/*; the
# [tests/stubs/*] section in .editorconfig pins their 4-space style)
[[ ${#SH_FILES[@]} -gt 0 || ${#SH_STUBS[@]} -gt 0 ]] && shfmt -d "${SH_FILES[@]}" "${SH_STUBS[@]}"

# shfmt — write, then re-check
[[ ${#SH_FILES[@]} -gt 0 || ${#SH_STUBS[@]} -gt 0 ]] && shfmt -w "${SH_FILES[@]}" "${SH_STUBS[@]}" && shfmt -d "${SH_FILES[@]}" "${SH_STUBS[@]}"

# yamllint
[[ ${#YAML_FILES[@]} -gt 0 ]] && yamllint "${YAML_FILES[@]}"
```

Without a global `markdownlint-cli2`:

```bash
npx --yes markdownlint-cli2 "${MD_FILES[@]}"
npx --yes markdownlint-cli2 --fix "${MD_FILES[@]}"
```

### Full-repo checks (when unsure what changed)

Use when you touched many paths or want parity with a broad local sweep:

```bash
npx --yes markdownlint-cli2 "**/*.md"
npx prettier --no-error-on-unmatched-pattern --check .
shellcheck src/scripts/utils.sh \
  src/scripts/master.sh \
  src/scripts/run-install.sh \
  src/scripts/run-config.sh \
  src/scripts/install/*.sh \
  src/scripts/config/*.sh \
  tests/*.bats tests/helpers/*.bash tests/stubs/* tests/fixtures/*.sh
# Extensionless files (tests/stubs/*) are excluded: CI classifies shell files
# by extension (*.sh/*.bash/*.zsh), so shfmt never runs on them.
shfmt -d src/scripts/*.sh \
  src/scripts/install/*.sh \
  src/scripts/config/*.sh \
  src/scripts/lib/*.sh \
  tests/helpers/*.bash tests/fixtures/*.sh
yamllint .github .yamllint .markdownlint.yaml
```

Prettier honors `.prettierignore`. Yamllint loads `.yamllint` from the current directory.

## Typical validation order

1. **Shell** (`utils.sh`, orchestrators, `install/*.sh`, `config/*.sh`): `shellcheck`, then `shfmt -d`
2. **YAML** (`.github/`, root `*.yaml` / `*.yml`): `yamllint`
3. **Markdown**: `markdownlint-cli2` (fix with `--fix` if needed)
4. **Prettier** (JSON, Markdown, YAML, and other supported types in scope): `prettier --check` after any `--write`

## Before finishing (checklist)

- [ ] `markdownlint-cli2` passed on all changed Markdown files
- [ ] `npx prettier --check` passed on all changed files Prettier handles (respecting `.prettierignore`)
- [ ] `shellcheck` passed on all changed shell scripts
- [ ] `shfmt -d` passed on all changed `*.sh`/`*.bash`/`*.zsh` files (style pinned by `.editorconfig`)
- [ ] `yamllint` passed on all changed YAML files
- [ ] No unrelated files were reformatted or lint-fixed outside the task scope
- [ ] Dotfiles changes land in the standalone clone (or upstream in the
      `dotfiles` repository), never as a nested copy here
- [ ] If a linter could not be run, that fact is called out explicitly in the summary

## Commits and pull requests

- Create commits only when the user asks.
- Pull requests are validated by **Quality Checks** and **Test Runner**; local runs above should match CI behavior for the four linters.
- Dotfiles changes land in the `dotfiles` repository (or the machine's `~/Projects/dotfiles` clone), never as a nested copy here; provisioning edits belong in `src/scripts/config/`.

## GitHub Actions

Whenever a GitHub workflow is added, all GitHub Action pins in that workflow
should be updated to point to the full-length commit SHA of the most recent
release.
