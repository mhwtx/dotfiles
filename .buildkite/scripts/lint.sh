#!/bin/bash
# Static checks only, on PRs and master pushes. Zero chezmoi execution:
# template functions run arbitrary commands at render time, so PR code
# is never rendered here. Plain (non-.tmpl) files only; rendered
# counterparts are validated by the render step on master.
# Kept as a script file (not inline pipeline YAML) so Buildkite's
# upload-time variable interpolation cannot mangle $variables.
set -euo pipefail

brew install shellcheck fish jq

jq empty .github/renovate.json

find . -name '*.toml' ! -name '*.tmpl' -not -path './.git/*' -print0 \
  | xargs -0 python3 -c 'import tomllib, pathlib, sys; [tomllib.loads(pathlib.Path(p).read_text()) for p in sys.argv[1:]]'

while IFS= read -r -d '' f; do
  bash -n "$f"
  shellcheck "$f"
done < <(find . -path ./.git -prune -o -type f \( -name '*.sh' -o -name 'executable_*' \) ! -name '*.tmpl' -print0)

while IFS= read -r -d '' f; do
  fish -n "$f"
done < <(find . -path ./.git -prune -o -type f -name '*.fish' ! -name '*.tmpl' -print0)

while IFS= read -r -d '' f; do
  plutil -lint "$f"
done < <(find . -path ./.git -prune -o -type f -name '*.plist' ! -name '*.tmpl' -print0)

ruby -ryaml -e 'YAML.safe_load(File.read(".buildkite/pipeline.yml"))'
