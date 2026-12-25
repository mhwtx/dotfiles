#!/bin/bash
# Static checks on plain (non-template) files; safe to run on untrusted PRs.
set -euo pipefail

missing=()
for cmd in shellcheck fish jq yq; do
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

jq empty .github/renovate.json
git config --file dot_gitconfig --list >/dev/null

while IFS= read -r -d '' f; do
  yq -p toml -o json '.' "$f" >/dev/null
done < <(find . -path ./.git -prune -o -type f -name '*.toml' ! -name '*.tmpl' -print0)

while IFS= read -r -d '' f; do
  bash -n "$f"
  shellcheck "$f"
done < <(find . -path ./.git -prune -o -type f \( -name '*.sh' -o -name 'executable_*' \) ! -name '*.tmpl' -print0)

while IFS= read -r -d '' f; do
  fish -n "$f"
done < <(find . -path ./.git -prune -o -type f -name '*.fish' ! -name '*.tmpl' -print0)

ruby -ryaml -e 'YAML.safe_load(File.read(".buildkite/pipeline.yml"))'
