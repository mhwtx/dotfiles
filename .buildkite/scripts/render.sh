#!/bin/bash
# Render both profiles and validate outputs. Master pushes only (see the
# step condition in pipeline.yml): templates can run arbitrary commands,
# so PR code is never rendered. Kept as a script file (not inline pipeline
# YAML) so Buildkite's upload-time variable interpolation cannot mangle
# $variables or $(...) substitutions.
set -euo pipefail

brew install chezmoi shellcheck fish jq

unset GITHUB_TOKEN GH_TOKEN
rendered_dir="$(mktemp -d)"

# Copy without .git, and without private_authorized_keys.tmpl
# whose gitHubKeys template makes an unauthenticated GitHub API
# call that rate-limits (403) from shared runner IPs.
src_copy="$(mktemp -d)/src"
mkdir "$src_copy"
cp -a "$BUILDKITE_BUILD_CHECKOUT_PATH"/. "$src_copy"/
rm -rf "$src_copy/.git" "$src_copy/private_dot_ssh/private_authorized_keys.tmpl"

for profile in interactive headless; do
  cfg_dir="$(mktemp -d)"
  cfg="$cfg_dir/chezmoi.toml"
  printf '[data]\nprofile = "%s"\n' "$profile" > "$cfg"
  dest="$(mktemp -d)"

  HOME="$dest" chezmoi apply --exclude scripts,externals \
    --source "$src_copy" --destination "$dest" --config "$cfg"

  # Profile gating: the daily-update LaunchAgent plist must exist
  # only on headless (it is .chezmoiignore'd on interactive).
  plist_path="$dest/Library/LaunchAgents/io.willingham.dotfiles-update.plist"
  if [ "$profile" = headless ]; then
    test -f "$plist_path"
  else
    test ! -e "$plist_path"
  fi

  for script in run_*.sh.tmpl dot_local/bin/executable_dotfiles-update.tmpl; do
    rendered="$rendered_dir/$profile-$(basename "$script")"
    chezmoi execute-template --source "$src_copy" --config "$cfg" < "$script" > "$rendered"
    bash -n "$rendered"
    if grep -q '[^[:space:]]' "$rendered"; then
      shellcheck "$rendered"
    fi
  done

  chezmoi execute-template --source "$src_copy" --config "$cfg" \
    < private_Library/LaunchAgents/io.willingham.dotfiles-update.plist.tmpl \
    > "$rendered_dir/plist-$profile.plist"
  plutil -lint "$rendered_dir/plist-$profile.plist"

  fish -n "$src_copy/dot_config/fish/config.fish" \
    "$src_copy/dot_config/fish/conf.d/aliases.fish" \
    "$src_copy/dot_config/fish/conf.d/dotfiles-update.fish"

  for toml in dot_config/mise/config.toml dot_config/helix/config.toml dot_config/helix/themes/ayu_dark.toml dot_grok/config.toml .chezmoiexternal.toml; do
    chezmoi execute-template --source "$src_copy" --config "$cfg" < "$src_copy/$toml" \
      | python3 -c 'import tomllib, sys; tomllib.loads(sys.stdin.read())'
  done

  # Platform guard (darwin only): the positive darwin path is proven by
  # the apply/render above for this profile; a simulated non-darwin
  # render (arch kept at arm64, so only the OS check can fail) of both
  # guarded templates must fail.
  if chezmoi execute-template --source "$src_copy" --config "$cfg" \
    --override-data '{"chezmoi":{"os":"linux","arch":"arm64"}}' \
    < "$src_copy/private_dot_homebrew/Brewfile.tmpl" >/dev/null 2>&1; then
    printf 'platform guard unexpectedly passed for linux rendering Brewfile (profile: %s)\n' \
      "$profile" >&2
    exit 1
  fi
  if chezmoi execute-template --init --source "$src_copy" \
    --promptChoice "Machine profile=$profile" \
    --override-data '{"chezmoi":{"os":"linux","arch":"arm64"}}' \
    < "$src_copy/.chezmoi.toml.tmpl" >/dev/null 2>&1; then
    printf 'platform guard unexpectedly passed for linux rendering .chezmoi.toml.tmpl (profile: %s)\n' \
      "$profile" >&2
    exit 1
  fi
done
