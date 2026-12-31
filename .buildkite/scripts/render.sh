#!/bin/bash
# Render templates for all profiles and validate outputs (CI master + local verification).
set -euo pipefail

missing=()
for cmd in chezmoi shellcheck; do
  command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if [ "${#missing[@]}" -gt 0 ]; then
  if [ -n "${BUILDKITE:-}" ]; then
    NONINTERACTIVE=1 brew install "${missing[@]}"
  else
    printf 'Missing required tools: %s\n' "${missing[*]}" >&2
    exit 1
  fi
fi

chezmoi_bin="$(mise which chezmoi 2>/dev/null || command -v chezmoi)"
unset GITHUB_TOKEN GH_TOKEN
repo_root="${BUILDKITE_BUILD_CHECKOUT_PATH:-$PWD}"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

rendered_dir="$work_dir/rendered"
src_copy="$work_dir/src"
mkdir -p "$rendered_dir" "$src_copy"

# Exclude .git and authorized_keys (gitHubKeys makes an unauthenticated GitHub API call).
cp -a "$repo_root"/. "$src_copy"/
rm -rf "$src_copy/.git" "$src_copy/private_dot_ssh/private_authorized_keys.tmpl"

for profile in interactive headless pi; do
  cfg="$work_dir/chezmoi-$profile.toml"
  dest="$work_dir/dest-$profile"
  mkdir -p "$dest"
  printf '[data]\nprofile = "%s"\n' "$profile" > "$cfg"

  HOME="$dest" "$chezmoi_bin" apply --exclude scripts,externals \
    --source "$src_copy" --destination "$dest" --config "$cfg"

  plist_path="$dest/Library/LaunchAgents/io.willingham.dotfiles-update.plist"
  if [ "$profile" = headless ]; then
    test -f "$plist_path"
  else
    test ! -e "$plist_path"
  fi

  if [ "$profile" = pi ]; then
    # Raspberry Pi profile: basic fish + Helix only, no macOS/Homebrew/mise targets.
    test -f "$dest/.config/fish/config.fish"
    test -f "$dest/.config/helix/config.toml"
    test -f "$dest/.hushlogin"
    test ! -e "$dest/.gitconfig"
    test ! -e "$dest/.ssh"
    test ! -e "$dest/.homebrew"
    test ! -e "$dest/.config/mise"
    test ! -e "$dest/.config/ghostty"
    test ! -e "$dest/.grok"
    test ! -e "$dest/.zprofile"
    test ! -e "$dest/.local/bin/dotfiles-update"
  fi

  for script in "$src_copy"/.chezmoiscripts/run_*.sh.tmpl "$src_copy"/dot_local/bin/executable_dotfiles-update.tmpl; do
    rendered="$rendered_dir/$profile-$(basename "$script")"
    "$chezmoi_bin" execute-template --source "$src_copy" --config "$cfg" < "$script" > "$rendered"
    bash -n "$rendered"
    shellcheck "$rendered"
  done

  "$chezmoi_bin" execute-template --source "$src_copy" --config "$cfg" \
    < "$src_copy/private_Library/LaunchAgents/io.willingham.dotfiles-update.plist.tmpl" \
    > "$rendered_dir/plist-$profile.plist"
  plutil -lint "$rendered_dir/plist-$profile.plist"
done

# Simulated Raspberry Pi renders (linux/arm64) on this darwin host: catches OS/arch guards
# the darwin-host apply above cannot. Note: `include` in execute-template returns raw source
# text, so included-template fail()s are covered by the pi-gated include in the Homebrew
# script itself plus the apply assertions above, not by this pass.
linux_override='{"chezmoi":{"os":"linux","arch":"arm64"}}'
pi_cfg="$work_dir/chezmoi-pi.toml"
# promptChoiceOnce returns a stored profile without prompting, so the init simulations
# below must use a config with no profile data to exercise the prompt/validation paths.
empty_cfg="$work_dir/chezmoi-empty.toml"
: > "$empty_cfg"

"$chezmoi_bin" execute-template --init --source "$src_copy" --config "$empty_cfg" \
  --override-data "$linux_override" --promptChoice 'Machine profile=pi' \
  < "$src_copy/.chezmoi.toml.tmpl" > "$rendered_dir/pi-init.toml"
grep -q 'profile = "pi"' "$rendered_dir/pi-init.toml"

"$chezmoi_bin" execute-template --source "$src_copy" --config "$pi_cfg" \
  --override-data "$linux_override" \
  < "$src_copy/private_dot_homebrew/Brewfile.tmpl" > "$rendered_dir/pi-Brewfile"
if grep -q '^brew ' "$rendered_dir/pi-Brewfile" || grep -q '^cask ' "$rendered_dir/pi-Brewfile"; then
  printf 'Expected pi Brewfile render (linux/arm64) to contain no brew/cask entries.\n' >&2
  exit 1
fi

"$chezmoi_bin" execute-template --source "$src_copy" --config "$pi_cfg" \
  --override-data "$linux_override" \
  < "$src_copy/.chezmoiexternal.toml.tmpl" > "$rendered_dir/pi-externals.toml"
if grep -q 'ghostty' "$rendered_dir/pi-externals.toml"; then
  printf 'Expected pi externals render (linux/arm64) to contain no Ghostty icon.\n' >&2
  exit 1
fi

for script in "$src_copy"/.chezmoiscripts/run_*.sh.tmpl "$src_copy"/dot_local/bin/executable_dotfiles-update.tmpl; do
  rendered="$rendered_dir/linux-arm64-$(basename "$script")"
  "$chezmoi_bin" execute-template --source "$src_copy" --config "$pi_cfg" \
    --override-data "$linux_override" < "$script" > "$rendered"
  bash -n "$rendered"
  shellcheck "$rendered"
done

# Regression test: the pi apt bootstrap runs in the after_ phase, so its failure
# must not block config files. Stub sudo/apt-get/apt-cache (and fish/curl) to
# fail, apply with scripts enabled under simulated linux/arm64, and assert the
# fish/Helix configs and .hushlogin landed despite the non-zero exit. The
# restricted PATH also keeps host-only tools (e.g. orbctl) out of the apply.
stub_bin="$work_dir/stub-bin"
mkdir -p "$stub_bin"
for stub in sudo apt-get apt-cache curl fish; do
  printf '#!/bin/sh\nexit 1\n' > "$stub_bin/$stub"
  chmod +x "$stub_bin/$stub"
done
apt_failure_dest="$work_dir/dest-pi-apt-failure"
mkdir -p "$apt_failure_dest"
if HOME="$apt_failure_dest" PATH="$stub_bin:/usr/bin:/bin" "$chezmoi_bin" apply \
     --source "$src_copy" --destination "$apt_failure_dest" --config "$pi_cfg" \
     --override-data "$linux_override" </dev/null >"$work_dir/pi-apt-failure.log" 2>&1; then
  printf 'Expected pi apply with failing apt stubs to exit non-zero.\n' >&2
  exit 1
fi
test -f "$apt_failure_dest/.config/fish/config.fish"
test -f "$apt_failure_dest/.config/helix/config.toml"
test -f "$apt_failure_dest/.hushlogin"
printf 'Pi apt-failure regression test passed: configs written despite apt bootstrap failure.\n'

# Invalid (os, arch, profile) combinations must fail cleanly.
if "$chezmoi_bin" execute-template --init --source "$src_copy" --config "$empty_cfg" \
     --override-data '{"chezmoi":{"os":"linux","arch":"amd64"}}' \
     --promptChoice 'Machine profile=pi' \
     < "$src_copy/.chezmoi.toml.tmpl" > /dev/null 2>&1; then
  printf 'Expected linux/amd64 + pi init to fail.\n' >&2
  exit 1
fi

if "$chezmoi_bin" execute-template --init --source "$src_copy" --config "$empty_cfg" \
     --override-data "$linux_override" \
     --promptChoice 'Machine profile=interactive' \
     < "$src_copy/.chezmoi.toml.tmpl" > /dev/null 2>&1; then
  printf 'Expected linux/arm64 + interactive init to fail.\n' >&2
  exit 1
fi

if "$chezmoi_bin" execute-template --init --source "$src_copy" --config "$empty_cfg" \
     --override-data '{"chezmoi":{"os":"darwin","arch":"arm64"}}' \
     --promptChoice 'Machine profile=pi' \
     < "$src_copy/.chezmoi.toml.tmpl" > /dev/null 2>&1; then
  printf 'Expected darwin + pi init to fail.\n' >&2
  exit 1
fi
