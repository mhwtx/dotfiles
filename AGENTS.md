# AGENTS.md

Repo conventions and invariants for `mhwtx/dotfiles` (chezmoi, **macOS-only**).

## Profiles & scope
- **Apple Silicon (`arm64`) macOS only**, enforced fail-fast on the OS: `.chezmoi.toml.tmpl` guards `chezmoi init` and `.chezmoitemplates/Brewfile` guards `chezmoi apply`/rendering (both assert only `.chezmoi.os == "darwin"`); `.buildkite/scripts/render.sh` proves a simulated non-`darwin` render fails. Do not add Linux/Windows-only logic or bloat.
- Two machine profiles in `~/.config/chezmoi/chezmoi.toml` (`.chezmoi.toml.tmpl`):
  - `interactive` — MacBooks / desktops (Touch ID `sudo_local`, desktop-only casks). The fish upstream-update check gates on interactive *shells* (`status is-interactive`), not on this profile, so it also runs in SSH fish sessions on headless machines.
  - `headless` — Mac minis / Mac Studios (common casks only, `launchd` daily auto-updater `io.willingham.dotfiles-update.plist`).
- `fish` config (`dot_config/fish/`) and `mise` (`dot_config/mise/config.toml`) are **identical across all profiles** and must be failure-safe when optional apps aren't installed.

## Package boundaries
- **Homebrew (`.chezmoitemplates/Brewfile`)**: direct profile-aware Brewfile template (no YAML generator). Handles shell/bootstrap (`fish`, `fisher`, `gh`, `mise`), macOS casks/fonts, and macOS-specific formulae. Drift checks must stay non-destructive (`brew bundle cleanup --taps --brews --casks </dev/null`).
- **`mise` (`dot_config/mise/config.toml`)**: **must stay plain TOML (never `.tmpl`) with pinned versions** so Renovate (`.github/renovate.json`) can update it directly. `1password-cli` and `grok` are pinned like everything else but have no GitHub releases, so Renovate looks them up via `customDatasources` in `.github/renovate.json` (1Password release-history HTML; x.ai plain-text latest version) — keep those entries when editing pins. `chezmoi` itself is `mise`-managed; bootstrap removes `~/.local/bin/chezmoi` once `mise` installs `chezmoi`.

## Bootstrap ordering invariants
- `gh` is installed via Homebrew (`10-`) and authenticated (`15-`) **before** `mise` (`20-`) so GitHub downloads get authenticated rate limits (5,000 req/hr).
- `op` (`1password-cli`), `tailscale`, and `jq` are installed by `mise` (`20-`), so scripts using them (`25-`, `27-`, `90-`) must run *after* `20-` and load `mise activate bash --shims`.
- Never put unguarded `onepasswordRead` calls in target templates or blocking interactive prompts in non-TTY runs; a brand-new Mac must finish `chezmoi init --apply mhwtx` cleanly without pre-existing auth.
- Shared bash preambles/helpers for `run_*` scripts live in `.chezmoitemplates/` partials (`brew-shellenv`, `mise-shims`, `fish-bin`, `op-is-configured`, `tailscale-bin`, `tailscale-status`); edit there, not per-script copies. The plain-file scripts that keep bespoke detection (e.g. `run_onchange_after_10-` Brewfile sync) stay standalone.

## Permissions, hygiene & exclusions
- Keep `private_` prefixes on `private_dot_homebrew`, `private_dot_ssh`, and `private_Library` so chezmoi matches `0700` directory modes (and `0600` on SSH files).
- Repo-only files (`.github`, `.buildkite`, `AGENTS.md`, `README.md`) must stay in `.chezmoiignore.tmpl` so they never land in `$HOME`.
- Never commit secrets or `openclaw` references.
- Keep `README.md` concise and evergreen (no tool/version lists or numbered script inventories).

## Verification before committing
- Render templates for **both** `interactive` and `headless` profiles.
- Run `bash -n` and `shellcheck` on rendered `run_*.sh.tmpl` scripts and `dot_local/bin/executable_dotfiles-update.tmpl` (CI in `.buildkite/pipeline.yml` with `.buildkite/scripts/` enforces all of these steps).
- Run `fish -n` on fish configs, `plutil -lint` on rendered plists, and `jq empty` on JSON files.
