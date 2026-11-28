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
   - `~/.ssh/config` (uses 1Password SSH agent when its socket exists, without overriding forwarded SSH agents) and `~/.ssh/authorized_keys` (fetched via `gitHubKeys "mhwtx"`)
   - `~/.homebrew/Brewfile` (profile-aware)
   - `~/.config/mise/config.toml` (identical across profiles)
   - `~/.config/fish/config.fish` (identical across profiles, failure-safe) and `~/.config/fish/fish_plugins`
3. **Install & configure (`run_*_after_`)**
   - `10-install-homebrew-packages`: runs `brew bundle install --no-upgrade`, removes bootstrap `~/.local/bin/chezmoi` once Homebrew's `chezmoi` is installed, and warns on unlisted Homebrew drift without deleting anything.
   - `15-setup-github-auth`: runs `gh auth login` (with `--skip-ssh-key` on `interactive`, HTTPS device flow on `headless`) + `gh auth setup-git` before `mise` so GitHub API calls get authenticated rate limits.
   - `20-install-mise-tools`: runs `mise install --yes` using `gh auth token` when available.
   - `30-setup-fish-shell`: adds Homebrew's `fish` to `/etc/shells` and sets it as the login shell.
   - `40-install-fish-plugins`: syncs `~/.config/fish/fish_plugins` via `fisher update`.
   - `90-post-install-checklist`: prints a live `[x]` / `[ ]` checklist of remaining manual logins (1Password, SSH agent, `gh`, `pi`).

## Managing packages

Edit `.chezmoidata/packages.yaml` and run `chezmoi apply`:

- `packages.homebrew.common` — taps, formulae, and casks installed on every machine
- `packages.homebrew.interactive` — added when `profile == "interactive"`
- `packages.homebrew.headless` — added when `profile == "headless"`
- `packages.mise.tools` — global runtimes and dev CLIs installed identically on every machine

To inspect or prune unlisted Homebrew packages manually:

```sh
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks --force
```

To switch a machine's profile later:

```sh
chezmoi init --prompt && chezmoi apply
```
