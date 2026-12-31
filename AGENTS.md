# AGENTS.md

Repo conventions and invariants for `mhwtx/dotfiles` (chezmoi, **Apple Silicon (`arm64`) macOS + Raspberry Pi (`pi`, linux/arm64)**).

## Profiles & scope
- macOS profiles are **Apple Silicon (`arm64`) darwin only**, gated OS-only in `.chezmoi.toml.tmpl` and `private_dot_homebrew/Brewfile.tmpl` — do not add an `arm64` assertion for Intel Mac compatibility. The only Linux support is the `pi` profile, gated strictly on `linux` + `arm64`; no Windows/Intel/other-Linux logic.
- Three machine profiles in `~/.config/chezmoi/chezmoi.toml` (`.chezmoi.toml.tmpl`):
  - `interactive` — MacBooks / desktops (Touch ID `sudo_local`, desktop-only casks). The fish upstream-update check gates on `status is-interactive`, so it also runs in SSH fish sessions on headless machines.
  - `headless` — Mac minis / Mac Studios (common casks only, `launchd` daily auto-updater `io.willingham.dotfiles-update.plist`).
  - `pi` — Raspberry Pi OS 64-bit (Debian): fish + Helix configs and `.hushlogin` only. Homebrew, mise, launchd, 1Password, and Tailscale setup are all skipped; every macOS `run_*` script must no-op on `pi`.
- `fish` config (`dot_config/fish/`) is shared across all profiles (including `pi`) and must fail safely when optional apps aren't installed. `mise` (`dot_config/mise/config.toml`) is macOS-only in practice (ignored on `pi`).

## Package boundaries
- **Homebrew (`private_dot_homebrew/Brewfile.tmpl`)**: handles shell/bootstrap (`fish`, `fisher`, `gh`, `mise`), macOS casks/fonts, and macOS-specific formulae. Drift checks must stay non-destructive (`brew bundle cleanup --taps --brews --casks </dev/null`).
- **`mise` (`dot_config/mise/config.toml`)**: must stay plain TOML (never `.tmpl`) with pinned versions so Renovate (`.github/renovate.json`) can update it directly. Keep the `customDatasources` entries in `.github/renovate.json` for `1password-cli`, `grok`, and `tailscale` when editing pins. `chezmoi` itself is `mise`-managed; bootstrap removes `~/.local/bin/chezmoi` once `mise` installs `chezmoi`.
- **Raspberry Pi (`pi`)**: packages come from Debian `apt`, installed by `run_onchange_after_05-install-pi-packages.sh.tmpl` (pi-only; `after_` phase so an apt failure never blocks the fish/Helix configs from being written, but still runs before the `30-`/`40-` fish hooks): `fish`/`hx`/`fzf`/`zoxide` plus `eza` when available, with clear precheck failures when `hx` or Fish 4+ is unavailable (Bookworm doesn't package Helix and ships Fish 3.6, below fzf.fish's Fish 4.0+ requirement — pi fish hooks also exit 1 if the fish on PATH is older than 4). Fish config accepts either `hx` or `helix` as `EDITOR`, and `fzf.fish` is pinned to v11.2 on `pi` (Debian fzf 0.60 < upstream v12's 0.66+ requirement). The only other auto-bootstrap on `pi` is `fisher` in `run_onchange_after_40-install-fish-plugins.sh.tmpl` when missing (pinned commit + sha256-verified download).

## Bootstrap ordering & script conventions
- `run_*` scripts live in `.chezmoiscripts/`.
- `gh` is installed via Homebrew (`10-`) and authenticated (`15-`) **before** `mise` (`20-`) so GitHub downloads get authenticated rate limits (5,000 req/hr).
- `op`, `tailscale`, and `jq` are installed by `mise` (`20-`), so scripts using them (`25-`, `27-`, `90-`) must run *after* `20-` and load `mise activate bash --shims`.
- Never put unguarded `onepasswordRead` calls in target templates or blocking interactive prompts in non-TTY runs; a brand-new Mac must finish `chezmoi init --apply mhwtx` cleanly without pre-existing auth.
- Shared bash preambles/helpers live in `.chezmoitemplates/` (`brew-shellenv`, `mise-shims`, `op-is-configured`, `tailscale-helpers`); edit there, not per-script copies.
- On `pi`, macOS-only `run_*` scripts must render to a no-op; scripts with real Pi work (`05-` apt packages, `30-` fish shell, `40-` fish plugins) must `exit 1` when their prerequisites are missing so chezmoi retries them on the next apply — never `exit 0`-skip, which would be recorded as handled. `dotfiles-update` is not installed on `pi` (the fish update check falls back to `chezmoi update`); do not port the shared Mac script for `pi` without re-checking its `lockf` semantics.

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
