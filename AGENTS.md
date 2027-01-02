# AGENTS.md

Repo conventions and invariants for `mhwtx/dotfiles` (chezmoi, **Apple Silicon macOS only**).

## Profiles & scope
- **Apple Silicon (`arm64`) macOS only**, enforced in `.chezmoi.toml.tmpl` and `private_dot_homebrew/Brewfile.tmpl`. Do not add Linux/Windows/Intel logic.
- Two machine profiles in `~/.config/chezmoi/chezmoi.toml` (`.chezmoi.toml.tmpl`):
  - `interactive` — MacBooks / desktops (Touch ID `sudo_local`, desktop-only casks). The fish upstream-update check gates on `status is-interactive`, so it also runs in SSH fish sessions on headless machines.
  - `headless` — Mac minis / Mac Studios (common casks only, `launchd` daily auto-updater `io.willingham.dotfiles-update.plist`).
- `fish` config (`dot_config/fish/`) and `mise` (`dot_config/mise/config.toml`) are identical across profiles and must fail safely when optional apps aren't installed.

## Package boundaries
- **Homebrew (`private_dot_homebrew/Brewfile.tmpl`)**: handles shell/bootstrap (`fish`, `fisher`, `gh`, `mise`), macOS casks/fonts, and macOS-specific formulae. Drift checks must stay non-destructive (`brew bundle cleanup --taps --brews --casks </dev/null`).
- **`mise` (`dot_config/mise/config.toml`)**: must stay plain TOML (never `.tmpl`) with pinned versions so Renovate (`.github/renovate.json`) can update it directly. Keep the `customDatasources` entries in `.github/renovate.json` for `1password-cli`, `grok`, and `tailscale` when editing pins. `chezmoi` itself is `mise`-managed; bootstrap removes `~/.local/bin/chezmoi` once `mise` installs `chezmoi`.

## Bootstrap ordering & script conventions
- `run_*` scripts live in `.chezmoiscripts/`.
- `gh` is installed via Homebrew (`10-`) and authenticated (`15-`) **before** `mise` (`20-`) so GitHub downloads get authenticated rate limits (5,000 req/hr).
- `op`, `tailscale`, and `jq` are installed by `mise` (`20-`), so scripts using them (`25-`, `27-`, `90-`) must run *after* `20-` and load `mise activate bash --shims`.
- Never put unguarded `onepasswordRead` calls in target templates or blocking interactive prompts in non-TTY runs; a brand-new Mac must finish `chezmoi init --apply mhwtx` cleanly without pre-existing auth.
- Shared bash preambles/helpers live in `.chezmoitemplates/` (`brew-shellenv`, `mise-shims`, `op-is-configured`, `tailscale-helpers`); edit there, not per-script copies.

## Permissions, hygiene & exclusions
- Keep `private_` prefixes on `private_dot_homebrew`, `private_dot_ssh`, and `private_Library` so chezmoi matches `0700` directory modes (and `0600` on SSH files).
- Repo-only files (`.github`, `.buildkite`, `AGENTS.md`, `README.md`) must stay in `.chezmoiignore.tmpl` so they never land in `$HOME`.
- Never commit secrets or `openclaw` references.
- Keep `README.md` concise and evergreen (no tool/version lists or numbered script inventories).

## Verification before committing
Run the exact CI checks locally:
```sh
bash .buildkite/scripts/lint.sh && bash .buildkite/scripts/render.sh
```
