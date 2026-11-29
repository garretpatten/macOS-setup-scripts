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
- **Shared helpers**: `src/scripts/utils.sh` — defines `SCRIPTS_DIR` (always `src/scripts/`), `PROJECT_ROOT`, and `ERROR_LOG_FILE`. **`src/scripts/lib/dotfiles-install.sh`** — XDG config symlinks and manifest-driven home file copies.
- Dotfiles live in the `src/dotfiles/` git submodule (do not edit unless the task explicitly requires submodule changes). **`install/*.sh`** installs packages; **`config/*.sh`** applies `defaults`, dotfiles, Git identity, `chsh`, etc. **`config/dotfiles.sh`** symlinks all **`src/dotfiles/config/`** trees into **`~/.config`** and copies home files from **`config/dotfiles.manifest`**. **`config/dev.sh`** invokes dotfiles setup plus Git identity and Colima.
- User-facing docs: `README.md`.
- CI on pull requests:
  - **Quality Checks** (`.github/workflows/quality-checks.yaml`) — markdownlint, Prettier, ShellCheck, yamllint via [garretpatten/quality-checks](https://github.com/garretpatten/quality-checks).
  - **Test Runner** (`.github/workflows/test-runner.yaml`) — `unit-tests` runs ShellCheck on `tests/` and `bats tests/` on `ubuntu-latest`; `test` runs `bash src/scripts/master.sh --ci` on `macos-latest` (skips `install/pre-install.sh`).
- Unit tests: `tests/*.bats` (bats-core with bats-support/assert/file). Run `bats tests/` after changing `utils.sh`, `run-install.sh`, or `master.sh`. Orchestrators keep a `BASH_SOURCE` main guard so tests can source them.

## Layout

```text
src/scripts/
  utils.sh, master.sh, run-install.sh, run-config.sh
  lib/                # dotfiles-install.sh (XDG symlinks, manifest copies)
  install/            # Homebrew, external installers, clones (per category)
  config/             # defaults write, dotfiles, shell tweaks, completion banner
src/dotfiles/         # Submodule — separate repo; excluded from root Prettier runs
src/assets/           # Static assets (e.g. apple.txt)
tests/                # bats unit tests, helpers/, stubs/, fixtures/
.github/workflows/    # GitHub Actions
```

## Dotfiles submodule

`src/dotfiles/` is a **Git submodule** pinned to a commit of
[garretpatten/dotfiles](https://github.com/garretpatten/dotfiles).
Never edit files inside `src/dotfiles/` directly in this repository.

If a dotfiles change is needed:

1. Make the change in the `dotfiles` repository and push it.
2. In this repository, update the submodule:
   `cd src/dotfiles && git pull origin master && cd ../..`
3. Commit the submodule pointer change:
   `git add src/dotfiles && git commit -m "Bump dotfiles submodule"`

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
| Prettier          | `.prettierrc`, `.prettierignore`            | `src/dotfiles/` is ignored at repo root          |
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

Prettier honors `.prettierignore` (including `src/dotfiles/`). Yamllint loads `.yamllint` from the current directory.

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
- [ ] If a linter could not be run, that fact is called out explicitly in the summary

## Commits and pull requests

- Create commits only when the user asks.
- Pull requests are validated by **Quality Checks** and **Test Runner**; local runs above should match CI behavior for the four linters.
- Do not modify `src/dotfiles/` unless the task requires it; submodule changes have their own workflow in that repository.

## GitHub Actions

Whenever a GitHub workflow is added, all GitHub Action pins in that workflow
should be updated to point to the full-length commit SHA of the most recent
release.
