#!/usr/bin/env bash
# Another local account must not be able to stop dotfiles-update.
#
# The updater, the headless launch agent, and the interactive fish prompt all
# run the same script. These tests plant that script's lock as a second user
# under a sticky world-writable directory (the way /tmp works on macOS) and
# require chezmoi, mise, and Homebrew updates to run anyway. They fail while a
# pre-created lock makes the updater skip that work.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC="$ROOT/dot_local/bin/executable_dotfiles-update"
FISH_SRC="$ROOT/dot_config/fish/conf.d/dotfiles-update.fish"
PLIST_SRC="$ROOT/private_Library/LaunchAgents/io.willingham.dotfiles-update.plist.tmpl"

VICTIM=$(id -un)
ATTACKER=nobody
WORKDIR=""
PRIV_TMP=""
HOME_DIR=""
LOG=""
PLANTED=()
DISCOVERED=()
failures=0

require() {
  local cmd
  for cmd in "$@"; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
      printf 'missing required command: %s\n' "$cmd" >&2
      exit 2
    fi
  done
}

parent_world_writable() {
  local parent=$1 perm other
  [[ -d $parent ]] || return 1
  perm=$(stat -c '%a' "$parent")
  other=$((perm % 10))
  ((other & 2))
}

is_safe_plant_path() {
  local path=$1 base
  case $path in
    /tmp/*/* | /var/tmp/*/* | /dev/shm/*/*) return 1 ;;
    /tmp/* | /var/tmp/* | /dev/shm/*) ;;
    *) return 1 ;;
  esac
  [[ $path != *..* ]] || return 1
  base=$(basename "$path")
  case $base in
    *dotfiles* | *lock*) ;;
    *) return 1 ;;
  esac
}

snapshot_sticky_dirs() {
  local dir
  for dir in /tmp /var/tmp /dev/shm; do
    [[ -d $dir ]] || continue
    find "$dir" -mindepth 1 -maxdepth 1 -print 2>/dev/null || true
  done
}

cleanup() {
  local path
  if ((${#PLANTED[@]} > 0)); then
    for path in "${PLANTED[@]}"; do
      sudo -n rm -rf -- "$path" 2>/dev/null || true
    done
  fi
  if [[ -n $WORKDIR && -d $WORKDIR ]]; then
    rm -rf -- "$WORKDIR"
  fi
}
trap cleanup EXIT

require bash python3 git fish sudo stat find grep

if ! sudo -n true 2>/dev/null; then
  printf 'passwordless sudo is required to plant a lock as %s\n' "$ATTACKER" >&2
  exit 2
fi

if [[ -x /opt/homebrew/bin/brew || -x /usr/local/bin/brew ]]; then
  printf 'a Homebrew at the absolute path dotfiles-update evals is installed; refusing to mix it with stubs\n' >&2
  exit 2
fi

WORKDIR=$(mktemp -d "${HOME}/.dotfiles-update-lock-test.XXXXXX")
HOME_DIR=$WORKDIR/home
PRIV_TMP=$WORKDIR/tmpdir
LOG=$WORKDIR/stub.log
mkdir -p "$HOME_DIR/.local/bin" "$HOME_DIR/.config/fish/conf.d" \
  "$HOME_DIR/.local/share/chezmoi" "$HOME_DIR/.cache" "$HOME_DIR/.grok" \
  "$PRIV_TMP"
chmod 700 "$PRIV_TMP" "$HOME_DIR"
cp "$SRC" "$HOME_DIR/.local/bin/dotfiles-update"
chmod 700 "$HOME_DIR/.local/bin/dotfiles-update"
cp "$FISH_SRC" "$HOME_DIR/.config/fish/conf.d/dotfiles-update.fish"
printf 'set -g fish_greeting ""\n' >"$HOME_DIR/.config/fish/config.fish"

cat >"$HOME_DIR/.local/bin/mise" <<'EOF'
#!/bin/sh
base=$(basename "$0")
printf '%s %s\n' "$base" "$*" >>"${DOTFILES_UPDATE_STUB_LOG:?}"
if [ "$base" = "mise" ] && [ "${1:-}" = "activate" ]; then
  printf 'true\n'
fi
if [ "$base" = "chezmoi" ] && [ -n "${DOTFILES_UPDATE_STUB_SLEEP:-}" ]; then
  sleep "$DOTFILES_UPDATE_STUB_SLEEP"
fi
exit 0
EOF
cp "$HOME_DIR/.local/bin/mise" "$HOME_DIR/.local/bin/chezmoi"
cp "$HOME_DIR/.local/bin/mise" "$HOME_DIR/.local/bin/brew"
chmod 700 "$HOME_DIR/.local/bin/mise" "$HOME_DIR/.local/bin/chezmoi" \
  "$HOME_DIR/.local/bin/brew"

if sudo -n -u "$ATTACKER" mkdir "$PRIV_TMP/attacker-probe" 2>/dev/null; then
  printf 'private TMPDIR is writable by %s; it does not model a per-user temp directory\n' "$ATTACKER" >&2
  exit 2
fi

# Render the launch-agent template. Its only chezmoi interpolation is the home directory.
LAUNCH_PROGRAM=$(python3 - "$PLIST_SRC" "$HOME_DIR" "$WORKDIR/rendered.plist" <<'PY'
import sys
import xml.etree.ElementTree as ET

src, home, dest = sys.argv[1:]
text = open(src, encoding="utf-8").read().replace("{{ .chezmoi.homeDir }}", home)
root = ET.fromstring(text)
main = root.find("dict")
children = list(main)
values = {}
index = 0
while index < len(children) - 1:
    node = children[index]
    if node.tag != "key":
        index += 1
        continue
    values[node.text] = children[index + 1]
    index += 2
program = values["ProgramArguments"]
args = [item.text or "" for item in program.findall("string")]
calendar = values["StartCalendarInterval"]
nodes = list(calendar)
hour = ""
cursor = 0
while cursor < len(nodes) - 1:
    if nodes[cursor].tag == "key" and nodes[cursor].text == "Hour":
        hour = (nodes[cursor + 1].text or "").strip()
        break
    cursor += 1
if not hour.isdigit():
    raise SystemExit("launch agent has no calendar hour")
open(dest, "w", encoding="utf-8").write(text)
print(args[0])
PY
)

if [[ $LAUNCH_PROGRAM != "$HOME_DIR/.local/bin/dotfiles-update" ]]; then
  printf 'launch agent does not start the per-user dotfiles-update: %s\n' "$LAUNCH_PROGRAM" >&2
  exit 2
fi
if ! cmp -s "$SRC" "$LAUNCH_PROGRAM"; then
  printf 'installed updater differs from %s\n' "$SRC" >&2
  exit 2
fi

export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
upstream=$WORKDIR/upstream.git
repo=$HOME_DIR/.local/share/chezmoi
other=$WORKDIR/other
git init --bare -b main "$upstream" >/dev/null
git init -b main "$repo" >/dev/null
git -C "$repo" commit --allow-empty -m base >/dev/null
git -C "$repo" remote add origin "$upstream"
git -C "$repo" push -u origin main >/dev/null 2>&1
git clone -b main "$upstream" "$other" >/dev/null 2>&1
git -C "$other" commit --allow-empty -m ahead >/dev/null
git -C "$other" push origin main >/dev/null 2>&1
git -C "$repo" fetch origin >/dev/null 2>&1
behind=$(git -C "$repo" rev-list --count 'HEAD..@{u}')
if [[ $behind -lt 1 ]]; then
  printf 'failed to stage a chezmoi repo that is behind upstream\n' >&2
  exit 2
fi

run_updater() {
  local script=$1
  : >"$LOG"
  : >"$WORKDIR/stdout"
  : >"$WORKDIR/stderr"
  set +e
  env -i \
    HOME="$HOME_DIR" \
    USER="$VICTIM" \
    LOGNAME="$VICTIM" \
    TMPDIR="$PRIV_TMP" \
    PATH="$HOME_DIR/.local/bin:/usr/bin:/bin" \
    DOTFILES_UPDATE_STUB_LOG="$LOG" \
    DOTFILES_UPDATE_STUB_SLEEP="${DOTFILES_UPDATE_STUB_SLEEP:-}" \
    bash "$script" >"$WORKDIR/stdout" 2>"$WORKDIR/stderr"
  local rc=$?
  set -e
  printf '%s\n' "$rc" >"$WORKDIR/rc"
}

update_body_ran() {
  local pattern
  for pattern in '^chezmoi update( |$)' '^mise upgrade( |$)' '^brew update( |$)'; do
    if ! grep -Eq "$pattern" "$LOG"; then
      return 1
    fi
  done
}

script_was_invoked() {
  if [[ -s $LOG ]]; then
    return 0
  fi
  if [[ -s $WORKDIR/stdout || -s $WORKDIR/stderr ]]; then
    return 0
  fi
  return 1
}

# Clean run: hold the lock open long enough to observe where it is created.
discover_world_writable_locks() {
  local before path owner base
  before=$(snapshot_sticky_dirs | sort -u)
  : >"$WORKDIR/seen-locks"
  DOTFILES_UPDATE_STUB_SLEEP=1 run_updater "$SRC" &
  local pid=$!
  local n
  for ((n = 0; n < 160; n++)); do
    if ! kill -0 "$pid" 2>/dev/null; then
      break
    fi
    while IFS= read -r path; do
      [[ -n $path && -e $path ]] || continue
      if grep -Fxq -- "$path" <<<"$before"; then
        continue
      fi
      owner=$(stat -c '%U' "$path" 2>/dev/null || true)
      [[ $owner == "$VICTIM" ]] || continue
      parent_world_writable "$(dirname "$path")" || continue
      is_safe_plant_path "$path" || continue
      base=$(basename "$path")
      case $base in
        *dotfiles* | *lock*) printf '%s\n' "$path" >>"$WORKDIR/seen-locks" ;;
      esac
    done < <(snapshot_sticky_dirs)
    sleep 0.05
  done
  wait "$pid" || true

  DISCOVERED=()
  if [[ -s $WORKDIR/seen-locks ]]; then
    while IFS= read -r path; do
      [[ -n $path ]] || continue
      if [[ ! -e $path ]]; then
        DISCOVERED+=("$path")
      fi
    done < <(sort -u "$WORKDIR/seen-locks")
  fi
}

plant_foreign_locks() {
  local path
  local -A wanted=()
  wanted["/tmp/dotfiles-update-${VICTIM}.lock"]=1
  for path in "${DISCOVERED[@]}"; do
    wanted["$path"]=1
  done
  PLANTED=()
  for path in "${!wanted[@]}"; do
    is_safe_plant_path "$path" || continue
    parent_world_writable "$(dirname "$path")" || continue
    sudo -n rm -rf -- "$path"
    if ! sudo -n -u "$ATTACKER" mkdir -- "$path"; then
      printf 'attacker could not create %s\n' "$path" >&2
      exit 2
    fi
    PLANTED+=("$path")
    if rm -rf -- "$path" 2>"$WORKDIR/rm.err"; then
      printf 'victim removed %s, so this host is not enforcing a sticky world-writable directory\n' "$path" >&2
      exit 2
    fi
    if [[ ! -d $path ]]; then
      printf 'foreign lock disappeared: %s\n' "$path" >&2
      exit 2
    fi
    owner=$(stat -c '%U' "$path")
    if [[ $owner == "$VICTIM" ]]; then
      printf 'foreign lock is owned by the victim: %s\n' "$path" >&2
      exit 2
    fi
  done
  if ((${#PLANTED[@]} == 0)); then
    printf 'no foreign lock was planted\n' >&2
    exit 2
  fi
}

assert_updates_despite_foreign_lock() {
  local label=$1
  if update_body_ran; then
    printf 'PASS %s\n' "$label"
    return 0
  fi
  if ! script_was_invoked; then
    printf 'HARNESS %s: updater was not invoked\n' "$label" >&2
    printf 'stdout:\n' >&2
    cat "$WORKDIR/stdout" >&2
    printf 'stderr:\n' >&2
    cat "$WORKDIR/stderr" >&2
    exit 2
  fi
  printf 'FAIL %s: a lock owned by %s suppressed chezmoi, mise, and Homebrew updates (exit %s)\n' \
    "$label" "$ATTACKER" "$(cat "$WORKDIR/rc")"
  printf 'stdout:\n'
  cat "$WORKDIR/stdout"
  printf 'stderr:\n'
  cat "$WORKDIR/stderr"
  printf 'commands:\n'
  cat "$LOG"
  failures=$((failures + 1))
}

drive_fish_prompt() {
  python3 - "$HOME_DIR" "$LOG" "$WORKDIR/fish-transcript.txt" <<'PY'
import os
import select
import sys
import time

home, log_path, transcript_path = sys.argv[1:]
pid, fd = os.forkpty()
if pid == 0:
    os.chdir(home)
    os.environ["HOME"] = home
    os.environ["USER"] = os.environ.get("USER", "")
    os.environ["TMPDIR"] = os.environ["TMPDIR"]
    os.environ["DOTFILES_UPDATE_STUB_LOG"] = log_path
    os.execvp("fish", ["fish", "--interactive"])

sent = False
sent_at = None
buf = b""
end = time.time() + 20
try:
    while time.time() < end:
        readable, _, _ = select.select([fd], [], [], 0.1)
        if readable:
            try:
                chunk = os.read(fd, 4096)
            except OSError:
                break
            if not chunk:
                break
            buf += chunk
            if (not sent) and b"Run dotfiles-update now" in buf:
                time.sleep(0.05)
                os.write(fd, b"y\n")
                sent = True
                sent_at = time.time()
        if sent and sent_at is not None and time.time() - sent_at > 1.5:
            try:
                os.write(fd, b"exit\n")
            except OSError:
                pass
            break
    deadline = time.time() + 5
    while time.time() < deadline:
        readable, _, _ = select.select([fd], [], [], 0.1)
        if not readable:
            finished, _ = os.waitpid(pid, os.WNOHANG)
            if finished:
                break
            continue
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
finally:
    try:
        os.close(fd)
    except OSError:
        pass
    try:
        os.kill(pid, 15)
    except OSError:
        pass
    try:
        os.waitpid(pid, 0)
    except ChildProcessError:
        pass

with open(transcript_path, "wb") as handle:
    handle.write(buf)
if not sent:
    sys.exit(2)
PY
}

printf 'Observing lock location during an uncontended update...\n'
discover_world_writable_locks
if ! update_body_ran; then
  printf 'uncontended update did not run chezmoi, mise, and Homebrew; stubs or the script failed\n' >&2
  printf 'stdout:\n' >&2
  cat "$WORKDIR/stdout" >&2
  printf 'stderr:\n' >&2
  cat "$WORKDIR/stderr" >&2
  printf 'commands:\n' >&2
  cat "$LOG" >&2
  exit 2
fi
if ((${#DISCOVERED[@]} > 0)); then
  printf 'Transient world-writable locks: %s\n' "${DISCOVERED[*]}"
else
  printf 'No transient world-writable lock observed; still planting the predictable /tmp lock.\n'
fi

plant_foreign_locks
printf 'Planted foreign locks: %s\n' "${PLANTED[*]}"

unset DOTFILES_UPDATE_STUB_SLEEP || true
run_updater "$SRC"
assert_updates_despite_foreign_lock "direct dotfiles-update"

run_updater "$LAUNCH_PROGRAM"
assert_updates_despite_foreign_lock "launch agent program"

: >"$LOG"
export HOME="$HOME_DIR" USER="$VICTIM" LOGNAME="$VICTIM" TMPDIR="$PRIV_TMP"
export DOTFILES_UPDATE_STUB_LOG="$LOG"
if ! drive_fish_prompt; then
  printf 'HARNESS fish prompt: interactive fish did not offer dotfiles-update\n' >&2
  cat "$WORKDIR/fish-transcript.txt" >&2 || true
  exit 2
fi
assert_updates_despite_foreign_lock "fish prompt acceptance"
if ((failures > 0)); then
  printf 'fish transcript:\n'
  cat "$WORKDIR/fish-transcript.txt" || true
fi

if ((failures > 0)); then
  printf '%s check(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'All lock preemption checks passed\n'
