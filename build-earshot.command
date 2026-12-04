#!/bin/bash
# =============================================================================
#  Earshot one-click builder
#  Drop this file into an empty folder and double-click it.
#
#  It checks your Mac, clones or updates https://github.com/th3d3ck3r/earshot
#  (with submodules), builds Earshot.app with Apple's Command Line Tools,
#  runs the tests, and offers to install the app.
#
#  Everything it downloads stays inside this folder:
#    earshot/   the source code         .tools/   private CMake, Ninja, Python packages
#    logs/      build and test logs     backups/  previous installed copies of the app
#  It never runs sudo without asking and never deletes anything outside this folder.
#  Safe to run again: it reuses downloads and only rebuilds what changed.
#
#  Written for the bash 3.2 that ships with macOS.
# =============================================================================

REPO_URL="https://github.com/th3d3ck3r/earshot.git"
BRANCH="main"
APP_NAME="Earshot"
BUNDLE_ID="app.earshot.Earshot"
MIN_MACOS="15.0"
MIN_SDK="15.0"
MIN_SWIFT="5.9"
MIN_FREE_GB=6

set -u
BASE="$(cd "$(dirname "$0")" && pwd -P)"
SRC="$BASE/earshot"
TOOLS="$BASE/.tools"
LOGS="$BASE/logs"
BACKUPS="$BASE/backups"
RUN_ID="$(date +%Y%m%d-%H%M%S)"
START_TS=$(date +%s)
APP_OUT="$SRC/build/$APP_NAME.app"
BUILD_LOG="$LOGS/$RUN_ID-build.log"
GIT_LOG="$LOGS/$RUN_ID-source.log"

# A clean, predictable environment: Apple's tools first, then our private tools.
# (Keeps Homebrew or other installs from changing the build.)
export PATH="$TOOLS/venv/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export EARSHOT_TOOLS_DIR="$TOOLS"
export PIP_CACHE_DIR="$TOOLS/pip-cache"
export PIP_DISABLE_PIP_VERSION_CHECK=1
export GIT_TERMINAL_PROMPT=0
if locale -a 2>/dev/null | grep -qi '^en_US.UTF-8$'; then export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8; fi

# ----------------------------------------------------------------------------
#  Terminal UI
# ----------------------------------------------------------------------------
if [ -t 1 ]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_BLUE=$'\033[34m'; C_CYAN=$'\033[36m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_CYAN=""
fi
SPIN_FRAMES=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)

COLS=80
measure_width() {
  local size cols
  size=$(stty size < /dev/tty 2>/dev/null)
  cols=${size##* }
  case "$cols" in ''|*[!0-9]*) cols=80 ;; esac
  [ "$cols" -lt 40 ] && cols=40
  COLS=$cols
  BOXW=$COLS; [ "$BOXW" -gt 78 ] && BOXW=78
}
measure_width
trap 'measure_width' WINCH

hide_cursor() { [ -t 1 ] && printf '\033[?25l'; }
show_cursor() { [ -t 1 ] && printf '\033[?25h'; }
clear_line()  { [ -t 1 ] && printf '\r\033[K'; }

repeat() { # repeat CHAR COUNT
  local out="" i=0
  while [ "$i" -lt "$2" ]; do out="$out$1"; i=$((i + 1)); done
  printf '%s' "$out"
}

fit() { # fit TEXT MAXLEN  -> truncate with "..."
  local t="$1" n="$2"
  if [ "${#t}" -le "$n" ]; then printf '%s' "$t"
  elif [ "$n" -le 3 ]; then printf '%s' "${t:0:$n}"
  else printf '%s...' "${t:0:$((n - 3))}"; fi
}

fit_path() { # keep the end of a long path: ".../build/Earshot.app"
  local t="$1" n="$2"
  if [ "${#t}" -le "$n" ]; then printf '%s' "$t"
  else printf '...%s' "${t:$((${#t} - n + 3))}"; fi
}

fmt_dur() {
  local s=$1
  if [ "$s" -ge 3600 ]; then printf '%dh %02dm' $((s / 3600)) $((s % 3600 / 60))
  elif [ "$s" -ge 60 ]; then printf '%dm %02ds' $((s / 60)) $((s % 60))
  else printf '%ds' "$s"; fi
}

# Boxes. Content is plain text; colour is applied after padding so borders line up.
box_top() { # box_top [TITLE]
  local inner=$((BOXW - 2)) title
  if [ -n "${1:-}" ]; then
    title=" $(fit "$1" $((inner - 4))) "
    printf '%s┌─%s%s%s┐%s\n' "$C_CYAN" "$C_BOLD" "$title" "$C_RESET$C_CYAN$(repeat ─ $((inner - 1 - ${#title})))" "$C_RESET"
  else
    printf '%s┌%s┐%s\n' "$C_CYAN" "$(repeat ─ "$inner")" "$C_RESET"
  fi
}
box_sep()    { printf '%s├%s┤%s\n' "$C_CYAN" "$(repeat ─ $((BOXW - 2)))" "$C_RESET"; }
box_bottom() { printf '%s└%s┘%s\n' "$C_CYAN" "$(repeat ─ $((BOXW - 2)))" "$C_RESET"; }
box_line() { # box_line TEXT [COLOR]
  local inner=$((BOXW - 4)) t
  t=$(fit "$1" "$inner")
  printf '%s│%s %s%s%s%*s %s│%s\n' "$C_CYAN" "$C_RESET" "${2:-}" "$t" "$C_RESET" $((inner - ${#t})) "" "$C_CYAN" "$C_RESET"
}
box_kv() { # box_kv LABEL VALUE [COLOR]   (paths are shortened from the left)
  local inner=$((BOXW - 4)) label v
  label=$(printf '%-10s' "$1")
  case "$2" in /*) v=$(fit_path "$2" $((inner - 11))) ;; *) v=$(fit "$2" $((inner - 11))) ;; esac
  printf '%s│%s %s%s %s%s%s%*s %s│%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$label" "${3:-}" "$v" "$C_RESET" \
    $((inner - 11 - ${#v})) "" "$C_CYAN" "$C_RESET"
}

stage() { # stage N TITLE
  local head="━━ $1/5  $2 "
  printf '\n%s%s%s%s\n' "$C_BOLD$C_BLUE" "$head" "$(repeat ━ $((BOXW - ${#head})))" "$C_RESET"
}

ok()   { printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$(fit "$1" $((COLS - 4)))"; }
bad()  { printf '  %s✗%s %s\n' "$C_RED" "$C_RESET" "$(fit "$1" $((COLS - 4)))"; }
warn() { printf '  %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$(fit "$1" $((COLS - 4)))"; }
note() { # wrapped, indented explanation text
  printf '%s\n' "$1" | fold -s -w $((BOXW - 6)) | while IFS= read -r l; do printf '    %s%s%s\n' "$C_DIM" "$l" "$C_RESET"; done
}
cmd_hint() { printf '      %s%s%s\n' "$C_YELLOW" "$(fit "$1" $((COLS - 8)))" "$C_RESET"; }

ask() { # ask PROMPT DEFAULT(y/n) -> 0 for yes
  local reply def="$2" hint="[y/N]"
  [ "$def" = "y" ] && hint="[Y/n]"
  printf '  %s?%s %s %s ' "$C_CYAN" "$C_RESET" "$1" "$hint"
  IFS= read -r reply < /dev/tty || reply=""
  [ -z "$reply" ] && reply="$def"
  case "$reply" in y|Y|yes|YES|Yes) return 0 ;; *) return 1 ;; esac
}

# Run a command in the background with a spinner; output goes to LOGFILE.
# run_spin LABEL LOGFILE CMD...   -> returns the command's exit status
BG_PID=""
run_spin() {
  local label="$1" log="$2" i=0 t0 rc
  shift 2
  t0=$(date +%s)
  "$@" >> "$log" 2>&1 &
  BG_PID=$!
  hide_cursor
  while kill -0 "$BG_PID" 2>/dev/null; do
    if [ -t 1 ]; then
      clear_line
      printf '  %s%s%s %s %s(%s)%s' "$C_CYAN" "${SPIN_FRAMES[$((i % 10))]}" "$C_RESET" \
        "$(fit "$label" $((COLS - 18)))" "$C_DIM" "$(fmt_dur $(($(date +%s) - t0)))" "$C_RESET"
    fi
    i=$((i + 1)); sleep 0.1
  done
  wait "$BG_PID"; rc=$?
  BG_PID=""
  clear_line; show_cursor
  return $rc
}

# Show the lines of a log most likely to explain a failure.
show_failure_lines() { # LOGFILE MAXLINES
  local log="$1" max="$2" lines
  lines=$(grep -v '^::step::' "$log" | grep -v -E '^-- (Looking for|Performing Test)' \
    | grep -i -E -A3 'error|fatal|undefined|cannot|could not|no such|denied|FAIL:' | grep -v '^--$' | tail -n "$max")
  [ -z "$lines" ] && lines=$(grep -v '^::step::' "$log" | tail -n "$max")
  printf '%s\n' "$lines" | while IFS= read -r l; do
    printf '    %s%s%s\n' "$C_DIM" "$(fit "$l" $((COLS - 6)))" "$C_RESET"
  done
}

cleanup() {
  [ -n "$BG_PID" ] && kill "$BG_PID" 2>/dev/null
  show_cursor
}
on_interrupt() {
  cleanup
  printf '\n\n  %sStopped.%s Nothing is lost: run the builder again to pick up where it left off.\n\n' "$C_YELLOW" "$C_RESET"
  exit 130
}
trap cleanup EXIT
trap on_interrupt INT TERM

finish() { # finish EXIT_CODE
  printf '\n  %sPress Return to close this window.%s' "$C_DIM" "$C_RESET"
  read -r _ < /dev/tty 2>/dev/null || true
  printf '\n'
  exit "$1"
}

ver_ge() { # ver_ge A B -> true if version A >= B
  local IFS=. a b i=0
  read -r -a a <<< "$1"; read -r -a b <<< "$2"
  while [ $i -lt 3 ]; do
    local x=${a[$i]:-0} y=${b[$i]:-0}
    x=${x%%[!0-9]*}; y=${y%%[!0-9]*}; x=${x:-0}; y=${y:-0}
    [ "$x" -gt "$y" ] && return 0
    [ "$x" -lt "$y" ] && return 1
    i=$((i + 1))
  done
  return 0
}

notify() { # notify TITLE MESSAGE
  /usr/bin/osascript -e "display notification \"$2\" with title \"$1\" sound name \"Glass\"" >/dev/null 2>&1 || true
}

# ----------------------------------------------------------------------------
#  Title
# ----------------------------------------------------------------------------
mkdir -p "$LOGS"
printf '\n'
box_top
box_line "EARSHOT BUILDER" "$C_BOLD"
box_line "Low-latency PS Remote Play for Apple Silicon Macs" "$C_DIM"
box_sep
box_kv "Repo" "${REPO_URL%.git}"
box_kv "Branch" "$BRANCH"
box_kv "Folder" "$BASE"
box_bottom

# ----------------------------------------------------------------------------
#  1. Check this machine
# ----------------------------------------------------------------------------
stage 1 "Check this machine"
FATAL=0
ONLINE=1

# macOS version
OS_VER=$(sw_vers -productVersion 2>/dev/null || echo 0)
if ver_ge "$OS_VER" "$MIN_MACOS"; then ok "macOS $OS_VER"
else
  bad "macOS $OS_VER is too old (needs $MIN_MACOS or later)"
  note "Update macOS in System Settings > General > Software Update, then run this again."
  FATAL=1
fi

# CPU architecture (and Rosetta)
ARCH=$(uname -m)
TRANSLATED=$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)
if [ "$TRANSLATED" = "1" ]; then
  bad "Terminal is running under Rosetta (Intel mode)"
  note "Quit Terminal, select it in Finder (Applications > Utilities), choose File > Get Info, untick 'Open using Rosetta', then run this again."
  FATAL=1
elif [ "$ARCH" = "arm64" ]; then ok "Apple Silicon ($ARCH)"
else
  bad "This Mac is $ARCH; Earshot builds only for Apple Silicon (arm64)"
  FATAL=1
fi

# Free disk space
FREE_KB=$(df -Pk "$BASE" | awk 'NR==2 {print $4}')
FREE_GB=$((FREE_KB / 1048576))
if [ "$FREE_GB" -ge "$MIN_FREE_GB" ]; then ok "$FREE_GB GB free disk space"
else
  bad "Only $FREE_GB GB free; the build needs at least $MIN_FREE_GB GB"
  note "Free up space (System Settings > General > Storage shows what is using it), then run this again."
  FATAL=1
fi

# Folder path without spaces (CMake and OpenSSL's build break on spaces)
case "$BASE" in
  *" "*)
    bad "This folder's path contains spaces"
    note "Some build tools fail on paths with spaces. Move this file into a folder without spaces, for example:"
    cmd_hint "mkdir -p ~/Developer/earshot-builder"
    note "then move build-earshot.command there and double-click it again."
    FATAL=1 ;;
  *) ok "Folder path has no spaces" ;;
esac

# Empty folder (just a friendly warning)
SELF_NAME=$(basename "$0")
OTHER=$(ls -A "$BASE" | grep -v -x -F -e "$SELF_NAME" -e earshot -e .tools -e logs -e backups -e .DS_Store | head -3)
[ -n "$OTHER" ] && warn "This folder also holds other files; the builder only touches its own"

# Command Line Tools (full Xcode not needed)
CLT_OK=1
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
  CLT_OK=0
  bad "Apple Command Line Tools are not installed"
  note "They provide the compilers (Swift, clang), git and make. Full Xcode is not needed. Install them with:"
  cmd_hint "xcode-select --install"
  if ask "Open the installer now?" y; then
    xcode-select --install >/dev/null 2>&1 || true
    note "Follow the installer window, then run this builder again."
  fi
  FATAL=1
else
  DEV_DIR=$(xcode-select -p)
  ok "Developer tools: $DEV_DIR"
  SWIFT_VER=$(xcrun swiftc --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -1)
  SDK_VER=$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || echo 0)
  if ver_ge "${SWIFT_VER:-0}" "$MIN_SWIFT"; then ok "Swift ${SWIFT_VER}"
  else bad "Swift ${SWIFT_VER:-not found} is too old (needs $MIN_SWIFT+)"; CLT_OK=0; FATAL=1; fi
  if ver_ge "$SDK_VER" "$MIN_SDK"; then ok "macOS SDK $SDK_VER"
  else bad "macOS SDK $SDK_VER is too old (needs $MIN_SDK+)"; CLT_OK=0; FATAL=1; fi
  if [ "$CLT_OK" = 0 ]; then
    note "Update the Command Line Tools in System Settings > General > Software Update. If none is offered, run:"
    cmd_hint "softwareupdate --list"
    note "and install the newest 'Command Line Tools for Xcode' it lists from Software Update."
  fi
fi

# Individual tools
if [ "$CLT_OK" = 1 ]; then
  MISSING=""
  for t in git make clang perl curl shasum codesign lipo nm otool plutil ditto; do
    if ! command -v "$t" >/dev/null 2>&1 && ! xcrun --find "$t" >/dev/null 2>&1; then MISSING="$MISSING $t"; fi
  done
  if /usr/bin/python3 -c 'import venv' >/dev/null 2>&1; then :; else MISSING="$MISSING python3"; fi
  if [ -z "$MISSING" ]; then ok "git, make, clang, perl, python3 and signing tools"
  else
    bad "Missing tools:$MISSING"
    note "These come with macOS and the Command Line Tools. Reinstall the tools with:"
    cmd_hint "xcode-select --install"
    FATAL=1
  fi
  if [ -x "$TOOLS/venv/bin/cmake" ] && [ -x "$TOOLS/venv/bin/ninja" ]; then
    ok "CMake and Ninja (private copies in .tools)"
  else
    ok "CMake and Ninja will be installed privately into .tools (no Homebrew)"
  fi
fi

# Internet
if curl -sS -o /dev/null --max-time 8 -I https://github.com 2>/dev/null && \
   curl -sS -o /dev/null --max-time 8 -I https://pypi.org/simple/ 2>/dev/null; then
  ok "Internet access (github.com, pypi.org)"
else
  ONLINE=0
  if [ -d "$SRC/.git" ] && [ -x "$TOOLS/venv/bin/cmake" ]; then
    warn "No internet access: building the code already downloaded, without updating"
  else
    bad "No internet access to github.com or pypi.org"
    note "The first run needs to download the source and build tools. Check your connection (or VPN / firewall), then run this again."
    FATAL=1
  fi
fi

if [ "$FATAL" = 1 ]; then
  printf '\n'; box_top "Can't build yet"
  box_line "Fix the items marked with a red cross above," "$C_RED"
  box_line "then double-click the builder again."
  box_bottom
  finish 1
fi

# ----------------------------------------------------------------------------
#  2. Get or update the source
# ----------------------------------------------------------------------------
stage 2 "Get or update the source"
OLD_COMMIT=""
OLD_VERSION=""
NEW_COMMITS=0

if [ -e "$SRC" ] && [ ! -d "$SRC/.git" ]; then
  bad "A folder named 'earshot' is here but it isn't a git checkout"
  note "Move or rename $SRC (the builder won't delete it), then run this again."
  finish 1
fi

if [ ! -d "$SRC/.git" ]; then
  if ! run_spin "Cloning $REPO_URL" "$GIT_LOG" git clone --branch "$BRANCH" "$REPO_URL" "$SRC"; then
    bad "Clone failed"; show_failure_lines "$GIT_LOG" 15; note "Full log: $GIT_LOG"; finish 1
  fi
  ok "Cloned $BRANCH"
else
  OLD_COMMIT=$(git -C "$SRC" rev-parse HEAD 2>/dev/null)
  OLD_VERSION=$(cat "$SRC/VERSION" 2>/dev/null || echo "?")
  REMOTE=$(git -C "$SRC" remote get-url origin 2>/dev/null)
  if [ "${REMOTE%.git}" != "${REPO_URL%.git}" ]; then
    warn "Existing checkout points at $REMOTE"
    git -C "$SRC" remote set-url origin "$REPO_URL"
  fi
  if [ "$ONLINE" = 1 ]; then
    if [ -n "$(git -C "$SRC" status --porcelain --ignore-submodules=dirty 2>/dev/null)" ]; then
      git -C "$SRC" stash push --include-untracked -m "earshot-builder $RUN_ID" >> "$GIT_LOG" 2>&1
      warn "Local edits in earshot/ were saved with 'git stash' before updating"
    fi
    if ! run_spin "Fetching updates" "$GIT_LOG" git -C "$SRC" fetch --prune origin "$BRANCH"; then
      bad "Fetch failed"; show_failure_lines "$GIT_LOG" 15; note "Full log: $GIT_LOG"; finish 1
    fi
    git -C "$SRC" checkout -q -B "$BRANCH" "origin/$BRANCH" >> "$GIT_LOG" 2>&1 && \
      git -C "$SRC" reset -q --hard "origin/$BRANCH" >> "$GIT_LOG" 2>&1
  fi
fi

if [ "$ONLINE" = 1 ]; then
  git -C "$SRC" submodule sync --recursive >> "$GIT_LOG" 2>&1
  if ! run_spin "Updating submodules (chiaki-ng, Opus, OpenSSL)" "$GIT_LOG" \
       git -C "$SRC" submodule update --init --recursive --depth 1; then
    # Some servers refuse shallow fetches of a pinned commit; retry with full history.
    if ! run_spin "Updating submodules (full history)" "$GIT_LOG" git -C "$SRC" submodule update --init --recursive; then
      bad "Submodule update failed"; show_failure_lines "$GIT_LOG" 15; note "Full log: $GIT_LOG"; finish 1
    fi
  fi
  ok "Submodules up to date"
fi

NEW_COMMIT=$(git -C "$SRC" rev-parse HEAD)
SHORT=$(git -C "$SRC" rev-parse --short HEAD)
VERSION=$(cat "$SRC/VERSION" 2>/dev/null || echo "0.0.0")
COMMIT_DATE=$(git -C "$SRC" log -1 --format=%cd --date=short)
COMMIT_MSG=$(git -C "$SRC" log -1 --format=%s)

ok "Building $APP_NAME $VERSION, commit $SHORT ($COMMIT_DATE)"
note "$COMMIT_MSG"
if [ -z "$OLD_COMMIT" ]; then
  note "First build in this folder."
elif [ "$OLD_COMMIT" = "$NEW_COMMIT" ]; then
  note "Already up to date (no new commits since the last run)."
else
  NEW_COMMITS=$(git -C "$SRC" rev-list --count "$OLD_COMMIT..$NEW_COMMIT" 2>/dev/null || echo "?")
  ok "Updated from $OLD_VERSION (${OLD_COMMIT:0:7}): $NEW_COMMITS new commit(s)"
  git -C "$SRC" log --format='%h %s' "$OLD_COMMIT..$NEW_COMMIT" 2>/dev/null | head -5 | while IFS= read -r l; do
    printf '      %s%s%s\n' "$C_DIM" "$(fit "$l" $((COLS - 8)))" "$C_RESET"
  done
fi

# ----------------------------------------------------------------------------
#  3. Build
# ----------------------------------------------------------------------------
stage 3 "Build"
if [ ! -x "$SRC/scripts/build.sh" ]; then
  bad "scripts/build.sh not found in the repo"; finish 1
fi
note "First build takes about 10-20 minutes (OpenSSL and chiaki-ng). Later builds only redo what changed."
note "Full log: $BUILD_LOG"

EXPECTED_STEPS=11   # bootstrap 2 + native libraries 6 + app 3
BUILD_T0=$(date +%s)
( cd "$SRC" && ./scripts/build.sh ) > "$BUILD_LOG" 2>&1 &
BG_PID=$!
hide_cursor
CUR=""; CUR_T0=$BUILD_T0; DONE=0; FRAME=0
draw_progress() {
  local pct="$1" detail="$2" now elapsed barw filled label right
  now=$(date +%s); elapsed=$(fmt_dur $((now - BUILD_T0)))
  right=" $pct% $elapsed"
  barw=$((COLS / 4)); [ "$barw" -gt 24 ] && barw=24; [ "$barw" -lt 8 ] && barw=8
  filled=$((pct * barw / 100))
  label=$(fit "$detail" $((COLS - barw - ${#right} - 10)))
  clear_line
  printf '  %s%s%s %s%s%s%s%s %s%s%s%s' "$C_CYAN" "${SPIN_FRAMES[$((FRAME % 10))]}" "$C_RESET" \
    "$C_GREEN" "$(repeat █ "$filled")" "$C_DIM" "$(repeat ░ $((barw - filled)))" "$C_RESET" \
    "$label" "$C_DIM" "$right" "$C_RESET"
}
while kill -0 "$BG_PID" 2>/dev/null; do
  STEP=$(grep '^::step::' "$BUILD_LOG" 2>/dev/null | tail -1 | sed 's/^::step:://')
  if [ -n "$STEP" ] && [ "$STEP" != "$CUR" ]; then
    if [ -n "$CUR" ]; then clear_line; ok "$CUR ($(fmt_dur $(($(date +%s) - CUR_T0))))"; DONE=$((DONE + 1)); fi
    CUR="$STEP"; CUR_T0=$(date +%s)
  fi
  PCT=$((DONE * 100 / EXPECTED_STEPS))
  DETAIL="${CUR:-Starting}"
  case "$CUR" in
    Compiling*|Building\ Opus*|Building\ libevent*)
      NJ=$(tail -n 30 "$BUILD_LOG" 2>/dev/null | grep -o '^\[[0-9]*/[0-9]*\]' | tail -1 | tr -d '[]')
      if [ -n "$NJ" ]; then
        X=${NJ%/*}; Y=${NJ#*/}
        [ "$Y" -gt 0 ] && PCT=$(( (DONE * 100 + X * 100 / Y) / EXPECTED_STEPS ))
        DETAIL="$CUR ($X/$Y)"
      fi ;;
  esac
  [ "$PCT" -gt 99 ] && PCT=99
  [ -t 1 ] && draw_progress "$PCT" "$DETAIL"
  FRAME=$((FRAME + 1)); sleep 0.2
done
wait "$BG_PID"; BUILD_RC=$?
BG_PID=""
clear_line; show_cursor
BUILD_SECS=$(($(date +%s) - BUILD_T0))

if [ "$BUILD_RC" -eq 0 ] && [ -d "$APP_OUT" ]; then
  [ -n "$CUR" ] && ok "$CUR ($(fmt_dur $(($(date +%s) - CUR_T0))))"
  ok "Build finished in $(fmt_dur $BUILD_SECS)"
  BUILD_OK=1
else
  [ -n "$CUR" ] && bad "$CUR failed"
  BUILD_OK=0
  printf '\n  %sLast relevant lines of the build log:%s\n' "$C_BOLD" "$C_RESET"
  show_failure_lines "$BUILD_LOG" 40
  printf '\n'; note "Full log: $BUILD_LOG"
fi

# ----------------------------------------------------------------------------
#  4. Run tests
# ----------------------------------------------------------------------------
stage 4 "Run tests"
TESTS_TOTAL=0; TESTS_PASSED=0
if [ "$BUILD_OK" = 0 ]; then
  warn "Skipped because the build failed"
else
  TEST_FILES=$(ls "$SRC"/scripts/tests/*.sh 2>/dev/null | sort)
  if [ -z "$TEST_FILES" ]; then
    warn "No tests found in scripts/tests/"
  else
    for t in $TEST_FILES; do
      NAME=$(basename "$t" .sh); NAME=${NAME#[0-9][0-9]-}; NAME=$(echo "$NAME" | tr '-' ' ')
      TLOG="$LOGS/$RUN_ID-test-$(basename "$t" .sh).log"
      TESTS_TOTAL=$((TESTS_TOTAL + 1))
      T0=$(date +%s)
      if run_spin "$NAME" "$TLOG" bash -c "cd '$SRC' && '$t'"; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        ok "$NAME ($(fmt_dur $(($(date +%s) - T0))))"
      else
        bad "$NAME"
        show_failure_lines "$TLOG" 12
        note "Log: $TLOG"
      fi
    done
  fi
fi

# ----------------------------------------------------------------------------
#  5. Summary
# ----------------------------------------------------------------------------
stage 5 "Summary"
TOTAL_SECS=$(($(date +%s) - START_TS))
printf '\n'
if [ "$BUILD_OK" = 1 ]; then
  if [ "$TESTS_PASSED" = "$TESTS_TOTAL" ]; then box_top "Build complete"; STATUS_COLOR=$C_GREEN
  else box_top "Built, with test failures"; STATUS_COLOR=$C_YELLOW; fi
else
  box_top "Build failed"; STATUS_COLOR=$C_RED
fi
box_kv "Version" "$VERSION"
box_kv "Commit" "$SHORT  $COMMIT_DATE"
if [ "$BUILD_OK" = 1 ]; then box_kv "Output" "$APP_OUT"; else box_kv "Output" "none" "$C_RED"; fi
if [ "$TESTS_TOTAL" -gt 0 ]; then box_kv "Tests" "$TESTS_PASSED of $TESTS_TOTAL passed" "$STATUS_COLOR"
else box_kv "Tests" "not run"; fi
box_kv "Time" "$(fmt_dur $TOTAL_SECS) total, build $(fmt_dur $BUILD_SECS)"
box_kv "Logs" "$LOGS"
box_bottom

if [ "$BUILD_OK" = 0 ]; then
  notify "Earshot build failed" "See the Terminal window for details."
  finish 1
fi
if [ "$TESTS_PASSED" = "$TESTS_TOTAL" ]; then
  notify "Earshot is built" "$APP_NAME $VERSION ($SHORT): all $TESTS_TOTAL tests passed."
else
  notify "Earshot built, tests failed" "$TESTS_PASSED of $TESTS_TOTAL tests passed."
fi

# ----------------------------------------------------------------------------
#  Install / open
# ----------------------------------------------------------------------------
app_running() {
  [ "$(/usr/bin/osascript -e "application id \"$BUNDLE_ID\" is running" 2>/dev/null)" = "true" ]
}

wait_for_quit() { # polite quit, spinner, never force
  local i=0 t0
  t0=$(date +%s)
  /usr/bin/osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 &
  hide_cursor
  while app_running; do
    if [ $(($(date +%s) - t0)) -ge 30 ]; then clear_line; show_cursor; return 1; fi
    clear_line; printf '  %s%s%s Waiting for %s to quit %s(%ss)%s' "$C_CYAN" "${SPIN_FRAMES[$((i % 10))]}" "$C_RESET" \
      "$APP_NAME" "$C_DIM" "$(($(date +%s) - t0))" "$C_RESET"
    i=$((i + 1)); sleep 0.2
  done
  clear_line; show_cursor
  return 0
}

install_app() {
  local dest_dir dest use_sudo=0 old_ver backup
  if [ -w /Applications ]; then dest_dir=/Applications
  else
    printf '\n'
    note "/Applications needs an administrator password on this Mac. Choose where to install:"
    printf '    1) ~/Applications (just for you, no password)\n    2) /Applications (asks for your password via sudo)\n    3) Cancel\n'
    printf '  %s?%s Choice [1]: ' "$C_CYAN" "$C_RESET"
    IFS= read -r c < /dev/tty || c=""
    case "${c:-1}" in
      1) dest_dir="$HOME/Applications"; mkdir -p "$dest_dir" ;;
      2) dest_dir=/Applications; use_sudo=1 ;;
      *) warn "Install cancelled"; return 1 ;;
    esac
  fi
  dest="$dest_dir/$APP_NAME.app"

  if app_running; then
    warn "$APP_NAME is running"
    if ask "Quit $APP_NAME now so it can be replaced?" n; then
      while ! wait_for_quit; do
        warn "$APP_NAME hasn't quit yet (it may be asking you something)."
        if ! ask "Keep waiting? (No skips installing)" y; then warn "Install skipped; $APP_NAME was left running"; return 1; fi
      done
      ok "$APP_NAME quit"
    else
      warn "Install skipped. Quit $APP_NAME yourself and run the builder again to install."
      return 1
    fi
  fi

  if [ -d "$dest" ]; then
    mkdir -p "$BACKUPS"
    old_ver=$(/usr/bin/defaults read "$dest/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo old)
    backup="$BACKUPS/$APP_NAME-$old_ver-$RUN_ID.app"
    if [ "$use_sudo" = 1 ]; then
      sudo mv "$dest" "$backup" && sudo chown -R "$(id -un)" "$backup"
    else
      mv "$dest" "$backup"
    fi || { bad "Couldn't move the old copy aside; nothing was changed"; return 1; }
    ok "Backed up the old copy to backups/$(basename "$backup")"
    # Keep the five newest backups (inside this folder only).
    ls -dt "$BACKUPS"/*.app 2>/dev/null | tail -n +6 | while IFS= read -r old; do
      case "$old" in "$BACKUPS"/*) rm -rf "$old" ;; esac
    done
  fi

  if [ "$use_sudo" = 1 ]; then sudo /usr/bin/ditto "$APP_OUT" "$dest"; else /usr/bin/ditto "$APP_OUT" "$dest"; fi || {
    bad "Copy failed"; return 1; }
  ok "Installed to $dest"
  INSTALLED="$dest"
  return 0
}

INSTALLED=""
printf '\n'
if [ "$TESTS_PASSED" != "$TESTS_TOTAL" ]; then
  warn "Some tests failed. The app may still work, but install with care."
fi
printf '  What next?\n'
printf '    %si%s  Install to Applications\n' "$C_BOLD" "$C_RESET"
printf '    %so%s  Open the new build without installing\n' "$C_BOLD" "$C_RESET"
printf '    %sr%s  Reveal it in Finder\n' "$C_BOLD" "$C_RESET"
printf '    %sq%s  Quit\n' "$C_BOLD" "$C_RESET"
printf '  %s?%s Choice [i]: ' "$C_CYAN" "$C_RESET"
IFS= read -r CHOICE < /dev/tty || CHOICE="q"
case "${CHOICE:-i}" in
  i|I)
    if install_app; then
      if ask "Open $APP_NAME now?" y; then open "$INSTALLED"; ok "Opened $APP_NAME (look for its icon in the menu bar)"; fi
    fi ;;
  o|O)
    if app_running; then warn "$APP_NAME is already running; quit it first to try the new build."
    else open "$APP_OUT"; ok "Opened the new build (look for its icon in the menu bar)"; fi ;;
  r|R) open -R "$APP_OUT"; ok "Revealed in Finder" ;;
  *) ok "Done. The app is at $APP_OUT" ;;
esac

finish 0
