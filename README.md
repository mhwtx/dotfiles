# dotfiles

My **Apple Silicon (`arm64`) macOS-only** dotfiles, managed with [chezmoi](https://www.chezmoi.io/). Built to take a brand-new MacBook or headless Mac mini / Mac Studio from out of the box to ready in one command. Not intended or tested for Linux or Windows.

## Setting up a new Mac

```sh
sh -c "$(curl -fsLS https://get.chezmoi.io/lb)" -- init --apply mhwtx
```

You'll be asked to pick a profile:

- **`interactive`** — MacBooks / desktops (enables Touch ID for `sudo` and installs desktop-only apps)
- **`headless`** — Mac minis / Mac Studios (skips desktop-only casks and sets up a daily `launchd` auto-updater)

Over SSH on a headless node, you can skip the prompt:

```sh
sh -c "$(curl -fsLS https://get.chezmoi.io/lb)" -- init --apply mhwtx \
  --promptChoice "Machine profile=headless"
```

If you want to switch a machine's profile later:

```sh
chezmoi init --prompt && chezmoi apply
```

## How things are organized

- **Homebrew** handles the shell, macOS apps/fonts, and the bootstrap layer. Edit `private_dot_homebrew/Brewfile.tmpl`.
- **mise** handles language runtimes and CLI dev tools, pinned in `dot_config/mise/config.toml` and kept up to date by Renovate.
- **Shell & editor** configs (`fish`, `ghostty`, `helix`, `git`, `ssh`) are shared across all machines and written to fail safely when an optional app isn't present.

During bootstrap, the scripts install Xcode Command Line Tools, Homebrew, `gh` auth (before `mise` so GitHub downloads don't get rate-limited), global `mise` tools, `fish` + plugins, and guide you through 1Password CLI and Tailscale login if they aren't connected yet.

## Keeping machines up to date

Run `dotfiles-update` on any machine (pass `--no-brew` to skip Homebrew). It runs `chezmoi update`, prunes old `mise` versions, and upgrades Homebrew.

- In **interactive fish shells** (on any profile), `fish` checks upstream in the background once a day with no startup delay and offers to run `dotfiles-update` when new commits are waiting.
- On **headless** Macs, a `launchd` agent runs `dotfiles-update` daily at 4:00 AM and logs to `~/Library/Logs/dotfiles-update.log`.

To check for or clean up Homebrew packages installed outside the Brewfile:

```sh
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks --force
```
