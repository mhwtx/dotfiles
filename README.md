# dotfiles

My dotfiles, managed with [chezmoi](https://www.chezmoi.io/): **Apple Silicon (`arm64`) macOS** plus a basic **Raspberry Pi OS 64-bit** profile. Built to take a brand-new MacBook or headless Mac mini / Mac Studio from out of the box to ready in one command. Not intended or tested for Windows or other Linux distros.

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

## Setting up a Raspberry Pi

For a Pi running current 64-bit Raspberry Pi OS (Trixie-based, Debian 13), install the basic packages first. Debian packages Helix as `hx`; the fish config accepts either `hx` or `helix` as `EDITOR`:

```sh
sudo apt update && sudo apt install -y fish hx fzf zoxide
sh -c "$(curl -fsLS https://get.chezmoi.io/lb)" -- init --apply mhwtx \
  --promptChoice "Machine profile=pi"
```

Add `eza` too if your release has it (`sudo apt install -y eza`); without it, `ls` falls back to the system `ls`. On older Bookworm-based images, Helix isn't packaged in the default repositories and Fish is 3.6 (the managed `fzf.fish` requires Fish 4.0+) — install Fish 4+ and Helix separately (for example with mise) and make sure `command -v fish` and `fish --version` resolve to Fish 4+ before applying (the bootstrap hooks refuse older Fish on `pi`), or use a Trixie-based image. The `pi` profile installs only the fish and Helix configs (plus `.hushlogin`): no Homebrew, mise, or macOS scripts run, and fish becomes your login shell on first apply. `fisher` and the fish plugins (Tide prompt, `fzf.fish`) bootstrap automatically if `fisher` is missing — on `pi`, `fzf.fish` is pinned to v11.2 because Debian's fzf (0.60) is too old for upstream v12 (needs 0.66+). Enable SSH in Raspberry Pi Imager settings or `raspi-config` if you want to reach the Pi remotely.

## How things are organized

- **Homebrew** handles the shell, macOS apps/fonts, and the bootstrap layer. Edit `private_dot_homebrew/Brewfile.tmpl`.
- **mise** handles language runtimes and CLI dev tools, pinned in `dot_config/mise/config.toml` and kept up to date by Renovate.
- **Shell & editor** configs (`fish`, `ghostty`, `helix`, `git`, `ssh`) are shared across all machines and written to fail safely when an optional app isn't present.

During bootstrap, the scripts install Xcode Command Line Tools, Homebrew, `gh` auth (before `mise` so GitHub downloads don't get rate-limited), global `mise` tools, `fish` + plugins, and guide you through 1Password CLI and Tailscale login if they aren't connected yet.

## Keeping machines up to date

Run `dotfiles-update` on any machine (pass `--no-brew` to skip Homebrew). It runs `chezmoi update`, prunes old `mise` versions, and upgrades Homebrew.

- In **interactive fish shells** (on any profile), `fish` checks upstream in the background once a day with no startup delay and offers to run `dotfiles-update` when new commits are waiting.
- On **headless** Macs, a `launchd` agent runs `dotfiles-update` daily at 4:00 AM and logs to `~/Library/Logs/dotfiles-update.log`.
- On a **Raspberry Pi** (`pi`), run `chezmoi update` manually (and `sudo apt upgrade` for packages); there is no `dotfiles-update` script or scheduled updater on `pi` yet, and the fish update check falls back to `chezmoi update`.

To check for or clean up Homebrew packages installed outside the Brewfile:

```sh
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks
brew bundle cleanup --file=~/.homebrew/Brewfile --taps --brews --casks --force
```
