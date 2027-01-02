#!/bin/bash
# Render templates for both profiles and validate outputs (CI master + local verification).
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

for profile in interactive headless; do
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
