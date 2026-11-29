# dotfiles

Personal dotfiles managed with [chezmoi](https://www.chezmoi.io/).

## Bootstrap a brand-new Mac

```sh
sh -c "$(curl -fsLS https://get.chezmoi.io/lb)" -- init --apply mhwtx
```

During `chezmoi init`, choose the machine profile:

- **`interactive`** — desktop / laptop (e.g. MacBook)
- **`headless`** — headless node (e.g. Mac mini / Mac Studio)

For headless / non-interactive profile selection:

```sh
sh -c "$(curl -fsLS https://get.chezmoi.io/lb)" -- init --apply mhwtx \
  --promptChoice "Machine profile=headless"
```

### Bootstrap order

1. **Prerequisites (`run_once_before_`)**
   - `00-enable-touchid-sudo`: enables Touch ID for `sudo` via `/etc/pam.d/sudo_local` (`interactive` profile only) so subsequent `sudo` prompts can use Touch ID.
   - `10-install-xcode-clt`: installs Xcode Command Line Tools headlessly via `softwareupdate` if missing.
   - `20-install-homebrew`: installs Homebrew non-interactively if missing.
2. **Dotfiles**
   - `~/.hushlogin`, `~/.zprofile` (Homebrew + `~/.local/bin` on `PATH`)
   - `~/.gitconfig` + `~/.config/git/ignore`
   - `~/.ssh/config` (uses 1Password SSH agent when its socket exists, without overriding forwarded SSH agents) and `~/.ssh/authorized_keys` (fetched via `gitHubKeys "mhwtx"`)
   - `~/.homebrew/Brewfile` (profile-aware)
   - `~/.config/mise/config.toml` (plain TOML, identical across profiles, Renovate-tracked via `.github/renovate.json`)
   - `~/.config/fish/config.fish` (identical across profiles, failure-safe) and `~/.config/fish/fish_plugins`
   - `~/.config/ghostty/config.ghostty`, `~/.config/helix/` (`config.toml` + `ayu_dark` theme), `~/.pi/agent/settings.json`
3. **Install & configure (`run_*_after_`)**
   - `10-install-homebrew-packages`: runs `brew bundle install --no-upgrade` and warns on unlisted Homebrew drift without deleting anything.
   - `15-setup-github-auth`: runs `gh auth login` (with `--skip-ssh-key` on `interactive`, HTTPS device flow on `headless`) + `gh auth setup-git` before `mise` so GitHub API calls get authenticated rate limits.
   - `20-install-mise-tools`: runs `mise install --yes` using `gh auth token` when available, and removes bootstrap `~/.local/bin/chezmoi` once `mise`-managed `chezmoi` is installed.
   - `25-setup-op-cli`: if 1Password CLI isn't configured yet, offers to open the 1Password app (for QR sign-in + CLI integration on `interactive`) or run `op account add` (`headless` / manual).
   - `27-setup-tailscale`: checks if logged into the `willingham.io` tailnet (`Running` or `Stopped`); if not, joins via `TS_AUTHKEY` or prompts to run `tailscale up --qr` (scannable from iPhone).
   - `30-setup-fish-shell`: adds Homebrew's `fish` to `/etc/shells` and sets it as the login shell.
   - `40-install-fish-plugins`: syncs `~/.config/fish/fish_plugins` via `fisher update`.
   - `60-reload-launch-agents`: loads `io.willingham.dotfiles-update.plist` on `headless` Macs (runs `dotfiles-update` daily at 04:00, logs to `~/Library/Logs/dotfiles-update.log`).
   - `90-post-install-checklist`: prints a live `[x]` / `[ ]` checklist of remaining manual logins (1Password, SSH agent, `gh`, `pi`).

## Auto-updates

- **Renovate (`.github/renovate.json`):** tracks pinned versions in `dot_config/mise/config.toml` (with a 2-day `minimumReleaseAge`, grouped minor/patch automerge, and manual PRs for major bumps).
- **Manual / shared command:** run `dotfiles-update` (`~/.local/bin/dotfiles-update`, optional `--no-brew`) to run `chezmoi update`, `mise prune --yes`, and `brew update && brew upgrade`.
- **Interactive Macs (fish):** `~/.config/fish/conf.d/dotfiles-update.fish` fetches `origin` asynchronously at most once per 24h (0ms startup lag) and offers to run `dotfiles-update` when new commits are available.
- **Headless Macs (`launchd`):** `~/Library/LaunchAgents/io.willingham.dotfiles-update.plist` runs `dotfiles-update` daily at 04:00 (catches up on wake) and logs to `~/Library/Logs/dotfiles-update.log`.

## Managing packages

- **Homebrew (profile-aware):** edit `.chezmoitemplates/Brewfile` (`common` + `interactive`/`headless` blocks) and run `chezmoi apply`.
- **Global dev tools (`mise`):** edit `dot_config/mise/config.toml` directly (kept as plain TOML so Renovate can update it) and run `chezmoi apply`.

To inspect or prune unlisted Homebrew packages manually:

```sh
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks --force
```

To switch a machine's profile later:

```sh
chezmoi init --prompt && chezmoi apply
```
