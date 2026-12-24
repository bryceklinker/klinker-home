#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

PROJECT=source/frontend/FamilySync.xcodeproj
ACCEPTANCE_RESULT=artifacts/acceptance/FamilySyncAcceptance.xcresult
UNIT_RESULT=artifacts/unit/FamilySync.xcresult
SCREENSHOT_RESULT=artifacts/screenshots/FamilySyncScreenshots.xcresult
SCREENSHOT_DIR=artifacts/screenshots
ARCHIVE_PATH=artifacts/archive/FamilySync.xcarchive
SCREENSHOT_DEVICE_TYPE="${IOS_SCREENSHOT_DEVICE_TYPE:-iPhone-17-Pro-Max}"
BACKEND_DIR=source/backend
BACKEND_IMAGE_TAG=auth-api:ci
BACKEND_RELAY_IMAGE_TAG=relay:ci
LOCK_ROOT="${TMPDIR:-/tmp}/familysync-verify-locks"
PROJECT_LOCK="project-$(pwd | cksum | cut -d' ' -f1)"
FAILED_BUNDLES_KEPT=3
TEST_ALLOWANCE_SECONDS=300
BACKEND_DIR=source/backend
BACKEND_READY_SECONDS=30
BACKEND_HOST=127.0.0.1
APPROVED_ACCEPTANCE_EMAIL=approved@acceptance.test
RUN_STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
FAST_STAGES=(format-check lint build test)
TEST_AUTH_MARKERS=(test-sign-in TestAuthenticator TestSignInRequest FAMILYSYNC_TEST_)

usage() {
  echo "usage: scripts/verify.sh [format-check|lint|build|test|acceptance|screenshots|archive]" >&2
  exit 2
}

# Why: xcodebuild writes "IDELaunchParametersSnapshot: ... no debugger version" to stderr on
# every app launch, which xcbeautify never sees; dropping it keeps progress and failures readable.
xcodebuild_pretty() {
  if command -v xcbeautify >/dev/null; then
    xcodebuild "$@" 2> >(drop_launch_noise) | xcbeautify
  else
    xcodebuild -quiet "$@" 2> >(drop_launch_noise)
  fi
}

drop_launch_noise() {
  grep -v --line-buffered IDELaunchParametersSnapshot >&2 || true
}

# Why: concurrent runs in one worktree would both rewrite FamilySync.xcodeproj (xcodegen
# fails with "File exists"), and a rewrite mid-build can disturb the other run's build. The
# cache keeps an unchanged spec from rewriting the project at all.
generate_project() {
  acquire_lock "$PROJECT_LOCK" "project generation"
  (cd source/frontend && xcodegen generate --quiet --use-cache)
  local status=$?
  release_lock
  return "$status"
}

destination_udid() {
  case "$1" in
    *id=*) echo "${1##*id=}" | cut -d, -f1 ;;
    *) xcrun simctl list devices available -j | python3 -I -c '
import json, re, sys
dest = sys.argv[1]
name = re.search(r"name=([^,]+)", dest).group(1)
os_ver = re.search(r"OS=([0-9]+)\.([0-9]+)", dest)
runtime = "iOS-%s-%s" % os_ver.groups()
devices = json.load(sys.stdin)["devices"]
print(next(d["udid"] for key, ds in devices.items() if key.endswith(runtime) for d in ds if d["name"] == name))
' "$1" ;;
  esac
}

newest_ios_runtime() {
  xcrun simctl list runtimes available -j | python3 -I -c '
import json, sys
runtimes = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS"]
print(max(runtimes, key=lambda r: [int(part) for part in r["version"].split(".")])["identifier"])
'
}

simulator_udid() {
  xcrun simctl list devices available -j | python3 -I -c '
import json, sys
devices = json.load(sys.stdin)["devices"].get(sys.argv[2], [])
print(next((d["udid"] for d in devices if d["name"] == sys.argv[1]), ""))
' "$1" "$2"
}

# Why: Macs and CI runners carry different simulator runtimes, so rather than a destination
# pinned to one OS version, each suite uses a simulator of a fixed name on the newest iOS
# runtime (or IOS_SIM_RUNTIME), created when missing. A non-empty override destination wins.
simulator_destination() {
  local override="$1" name="$2" device_type="$3" runtime udid
  [[ -n "$override" ]] && { echo "$override"; return; }
  runtime="${IOS_SIM_RUNTIME:-$(newest_ios_runtime)}" || return 1
  udid="$(simulator_udid "$name" "$runtime")" || return 1
  [[ -n "$udid" ]] ||
    udid="$(xcrun simctl create "$name" "com.apple.CoreSimulator.SimDeviceType.$device_type" "$runtime")" || return 1
  echo "platform=iOS Simulator,id=$udid"
}

unit_destination() {
  simulator_destination "${IOS_SIM_DESTINATION:-}" "iPhone 17" iPhone-17
}

# Why: when xcodebuild boots a Shutdown simulator itself, it installs the app before
# SpringBoard is up; SpringBoard then treats the app as a stale placeholder and refuses
# the launch ("Busy — Application failed preflight checks"). Waiting for a full boot first
# removes that race.
boot_simulator() {
  xcrun simctl bootstatus "$1" -b >/dev/null
}

release_lock() {
  [[ -z "$held_lock" ]] || rm -rf "${LOCK_ROOT:?}/$held_lock"
  held_lock=""
}

# Why: mkdir is atomic, which makes it a lock on macOS (no flock). A lock whose recorded PID
# is dead was left by a run killed with SIGKILL, so it is taken over. The EXIT trap releases
# whatever is held when a run is interrupted.
acquire_lock() {
  local lock="$LOCK_ROOT/$1" holder is_waiting=""
  mkdir -p "$LOCK_ROOT"
  until mkdir "$lock" 2>/dev/null; do
    holder="$(cat "$lock/pid" 2>/dev/null || true)"
    if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then
      echo "removing stale lock for $2 (pid $holder is gone)" >&2
      rm -rf "$lock"
      continue
    fi
    [[ -n "$is_waiting" ]] || echo "waiting for $2 — in use by verify.sh pid ${holder:-?} ($lock)" >&2
    is_waiting=1
    sleep 2
  done
  echo $$ >"$lock/pid"
  held_lock="$1"
}

# Why: the next run deletes the result bundle before testing, so a failure's evidence
# moves aside to a timestamped name; only the latest few are kept. The log slice starts at
# the run's start (a hung run leaves nothing in a fixed recent window) and drops XCTest's
# accessibility-query chatter inside the app, which is ~95% of its log volume.
keep_failed_bundle() {
  local bundle="$1" udid="$2" started="$3" dir stamp
  dir="$(dirname "$bundle")"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  [[ -d "$bundle" ]] && mv "$bundle" "$dir/failed-$stamp.xcresult" &&
    echo "failed result bundle: $dir/failed-$stamp.xcresult" >&2
  if [[ "$bundle" != "$UNIT_RESULT" ]]; then
    xcrun simctl spawn "$udid" log show --start "$started" --style compact \
      --predicate '(process == "FamilySync" AND subsystem != "com.apple.dt.xctest") OR process ENDSWITH "-Runner"' \
      >"$dir/failed-$stamp.log" 2>&1
    echo "simulator log: $dir/failed-$stamp.log" >&2
  fi
  find "$dir" -maxdepth 1 -name 'failed-*.xcresult' | sort -r | tail -n +$((FAILED_BUNDLES_KEPT + 1)) |
    while read -r old; do rm -rf "$old" "${old%.xcresult}.log"; done
}

# Why: `xcodebuild test` reinstalls the app on its simulator, so a second run on the same
# simulator kills the first run's app mid-test ("Lost connection to the application"); runs
# on one simulator therefore serialize. Each suite builds into its own DerivedData because
# two concurrent builds sharing one fail on its locked build database. XCTest's execution time
# allowance bounds every test: a UI run once stalled for hours, minutes per keystroke, on a
# saturated host, and a stuck test should fail with a spindump instead of hanging the stage.
run_tests_on_simulator() {
  local scheme="$1" bundle="$2" dest="$3" udid started status=0
  udid="$(destination_udid "$dest")" || return 1
  generate_project || return 1
  acquire_lock "simulator-$udid" "simulator $udid"
  boot_simulator "$udid" || status=1
  rm -rf "$bundle"
  started="$(date '+%Y-%m-%d %H:%M:%S')"
  ((status)) || xcodebuild_pretty test -project "$PROJECT" -scheme "$scheme" -destination "$dest" \
    -derivedDataPath "DerivedData/$scheme" -resultBundlePath "$bundle" -test-timeouts-enabled YES \
    -default-test-execution-time-allowance "$TEST_ALLOWANCE_SECONDS" \
    -maximum-test-execution-time-allowance "$TEST_ALLOWANCE_SECONDS" || status=1
  ((status)) && keep_failed_bundle "$bundle" "$udid" "$started"
  release_lock
  return "$status"
}

free_port() {
  python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'
}

backend_failed_to_start() {
  echo "backend $1; log: $2" >&2
  tail -n 20 "$2" >&2
  return 1
}

# Why: the port comes from free_port and is only reserved once the backend binds it, so another
# process can race onto it and answer connections. Only the backend's own listening line, from a
# process still alive, proves that this run's backend holds the port.
wait_for_backend() {
  local port="$1" log="$2" deadline=$((SECONDS + BACKEND_READY_SECONDS))
  until grep -qxF "auth-api listening on $BACKEND_HOST:$port" "$log" 2>/dev/null; do
    kill -0 "$backend_pid" 2>/dev/null || { backend_failed_to_start "exited before listening on port $port" "$log"; return 1; }
    ((SECONDS < deadline)) ||
      { backend_failed_to_start "did not report listening on port $port within ${BACKEND_READY_SECONDS}s" "$log"; return 1; }
    sleep 0.2
  done
  kill -0 "$backend_pid" 2>/dev/null || backend_failed_to_start "exited after listening on port $port" "$log"
}

# Why: until the dev stack exists (#10/#12) the UI suites sign in against the real API run
# locally with test auth on. Secrets are random per run and never leave this process tree;
# xcodebuild hands TEST_RUNNER_* variables to the test runner with the prefix stripped. The
# simulator's runner reads host paths, so journeys count the test sign-ins in the backend log.
start_backend() {
  local log="$1" port signing_key
  [[ -d "$BACKEND_DIR/node_modules" ]] || (cd "$BACKEND_DIR" && bun install --frozen-lockfile) || return 1
  port="$(free_port)" && signing_key="$(openssl rand -hex 32)" &&
    TEST_RUNNER_FAMILYSYNC_TEST_AUTH_SECRET="$(openssl rand -hex 32)" || return 1
  export TEST_RUNNER_FAMILYSYNC_TEST_AUTH_SECRET TEST_RUNNER_FAMILYSYNC_AUTH_BASE_URL="http://$BACKEND_HOST:$port" \
    TEST_RUNNER_FAMILYSYNC_BACKEND_LOG="$PWD/$log"
  (cd "$BACKEND_DIR" && exec env ALLOW_TEST_AUTH=true TEST_AUTH_SECRET="$TEST_RUNNER_FAMILYSYNC_TEST_AUTH_SECRET" \
    RELAY_TOKEN_SIGNING_KEY="$signing_key" FAMILY_ID="acceptance-$RUN_STAMP" \
    FAMILY_ALLOWED_EMAILS="$APPROVED_ACCEPTANCE_EMAIL" APPLE_AUDIENCE=com.klinker.familysync HOST="$BACKEND_HOST" PORT="$port" \
    bun apps/api/src/index.ts) >"$log" 2>&1 &
  backend_pid=$!
  echo "backend: pid $backend_pid on $TEST_RUNNER_FAMILYSYNC_AUTH_BASE_URL (log: $log)"
  wait_for_backend "$port" "$log"
}

stop_backend() {
  [[ -n "$backend_pid" ]] || return 0
  { kill "$backend_pid" && wait "$backend_pid"; } 2>/dev/null || true
  echo "backend: stopped pid $backend_pid"
  backend_pid=""
}

# Why: a failed run's backend log explains rejected or unreachable sign-ins, so it is kept
# beside the failed result bundle (latest few); a passing run's log is noise and is removed.
with_backend() {
  local dir="$1" log status=0
  shift
  mkdir -p "$dir"
  log="$dir/backend-$RUN_STAMP.log"
  start_backend "$log" || status=1
  ((status)) || "$@" || status=1
  stop_backend
  if ((status)); then
    echo "backend log: $log" >&2
    find "$dir" -maxdepth 1 -name 'backend-*.log' | sort -r | tail -n +$((FAILED_BUNDLES_KEPT + 1)) | xargs rm -f
  else
    rm -f "$log"
  fi
  return "$status"
}

is_ci() {
  [[ -n "${CI:-}" || -n "${GITHUB_ACTIONS:-}" ]]
}

# Why: locally a missing toolchain skips loudly (implementation-guidance.md), but CI is the run
# that counts, so there a missing bun fails the stage instead of going green without running.
missing_bun() {
  if is_ci; then
    echo "iOS $1: bun not found — FAILED (CI must run the UI suites against the local Bun API; install bun)" >&2
    return 1
  fi
  echo "iOS $1: bun not found — SKIPPED (the UI suites sign in against the local Bun API; CI runs them)" >&2
}

ios_acceptance() {
  local dest
  command -v bun >/dev/null || { missing_bun acceptance; return; }
  dest="$(simulator_destination "${IOS_ACCEPTANCE_DESTINATION:-}" "FamilySync Acceptance" iPhone-17)" || return 1
  with_backend "$(dirname "$ACCEPTANCE_RESULT")" run_tests_on_simulator FamilySyncAcceptance "$ACCEPTANCE_RESULT" "$dest"
}

# Why: App Store screenshots show the status bar, so it is pinned to Apple's marketing values
# rather than whatever the clock and battery happen to read during the run.
ios_screenshots() {
  local dest udid
  command -v bun >/dev/null || { missing_bun screenshots; return; }
  dest="$(simulator_destination "${IOS_SCREENSHOT_DESTINATION:-}" "FamilySync Screenshots" "$SCREENSHOT_DEVICE_TYPE")" || return 1
  udid="$(destination_udid "$dest")" || return 1
  boot_simulator "$udid" &&
    xcrun simctl status_bar "$udid" override --time 9:41 --batteryState discharging --batteryLevel 100 \
      --cellularMode active --cellularBars 4 --wifiBars 3 || return 1
  rm -rf "$SCREENSHOT_DIR"/*.png
  with_backend "$SCREENSHOT_DIR" run_tests_on_simulator FamilySyncScreenshots "$SCREENSHOT_RESULT" "$dest" &&
    export_screenshots
}

# Why: xcresulttool exports attachments under generated file names; its manifest maps each
# back to the name the journey gave it ("NN-<screen>"), which is what the PNGs are renamed to.
# XCTest adds attachments of its own (a final screenshot, an element tree); those are dropped.
export_screenshots() {
  local exported="$SCREENSHOT_DIR/exported"
  rm -rf "$exported"
  xcrun xcresulttool export attachments --path "$SCREENSHOT_RESULT" --output-path "$exported" >/dev/null || return 1
  python3 -I -c '
import json, os, re, sys
exported, target = sys.argv[1], sys.argv[2]
pngs = []
for test in json.load(open(os.path.join(exported, "manifest.json"))):
    for attachment in test["attachments"]:
        named = re.match(r"(\d\d-[a-z-]+)_.*\.png$", attachment["suggestedHumanReadableName"])
        if not named: continue
        png = os.path.join(target, named.group(1) + ".png")
        os.rename(os.path.join(exported, attachment["exportedFileName"]), png)
        pngs.append(png)
print("\n".join(sorted(pngs)) or sys.exit("no screenshots in " + sys.argv[1]))
' "$exported" "$SCREENSHOT_DIR" && rm -rf "$exported"
}

ios_archive() {
  rm -rf "$ARCHIVE_PATH"
  generate_project && xcodebuild_pretty archive -project "$PROJECT" -scheme FamilySync -configuration Release \
    -destination generic/platform=iOS -archivePath "$ARCHIVE_PATH" -derivedDataPath DerivedData/Archive \
    CODE_SIGNING_ALLOWED=NO &&
    assert_no_test_auth "$ARCHIVE_PATH/Products/Applications/FamilySync.app"
}

# Why: the test-auth sign-in path must be compiled out of Release (sign-in design, criterion
# 13). Every file in the bundle is scanned, since Debug-style builds keep the code in a dylib. Each
# failure is checked explicitly, so the result is the same whether or not errexit is in force.
assert_no_test_auth() {
  local app="$1" file marker text matches found="" markers=()
  [[ -d "$app" ]] || { echo "test-auth check: no app at $app" >&2; return 1; }
  for marker in "${TEST_AUTH_MARKERS[@]}"; do markers+=(-e "$marker"); done
  while IFS= read -r -d '' file; do
    text="$(strings -a "$file")" || { echo "test-auth check: strings failed on $file" >&2; return 1; }
    matches="$(grep -F "${markers[@]}" <<<"$text" | sort -u | sed "s|^|  ${file#"$app"/}: |")" || true
    [[ -z "$matches" ]] || found+="$matches"$'\n'
  done < <(find "$app" -type f -print0)
  if [[ -n "$found" ]]; then
    printf 'test-auth code found in %s (criterion 13):\n%s' "$app" "$found" >&2
    return 1
  fi
  echo "test-auth check: none of ${TEST_AUTH_MARKERS[*]} in $app"
}

ios_stage() {
  local dest
  case "$1" in
    format-check) swiftformat --lint source/frontend ;;
    lint) swiftlint lint --strict ;;
    build) dest="$(unit_destination)" && generate_project &&
      xcodebuild_pretty build -project "$PROJECT" -scheme FamilySync -destination "$dest" \
        -derivedDataPath DerivedData/FamilySync ;;
    test) dest="$(unit_destination)" && run_tests_on_simulator FamilySync "$UNIT_RESULT" "$dest" ;;
    acceptance) ios_acceptance ;;
    screenshots) ios_screenshots ;;
    archive) ios_archive ;;
  esac
}

backend_stage() {
  case "$1" in
    format-check) (cd "$BACKEND_DIR" && bun run format:check) ;;
    lint) (cd "$BACKEND_DIR" && bun run lint) ;;
    build) (cd "$BACKEND_DIR" && bun run typecheck && bun run build) ;;
    test) (cd "$BACKEND_DIR" && bun run test) ;;
    archive) docker build -f "$BACKEND_DIR/apps/api/Dockerfile" -t "$BACKEND_IMAGE_TAG" "$BACKEND_DIR" &&
      docker build -f "$BACKEND_DIR/apps/relay/Dockerfile" -t "$BACKEND_RELAY_IMAGE_TAG" "$BACKEND_DIR" ;;
  esac
}

# Why: `archive` only needs Docker, the other stages only need bun with the workspace
# installed — gating every stage on bare `command -v bun` would either silently skip
# `archive` on a bun-less machine that still has Docker, or, worse, run bun against an
# uninstalled source/backend (no node_modules) on any other CI runner that merely happens
# to have bun on PATH, like the iOS workflow's macOS runner.
backend_toolchain_ready() {
  case "$1" in
    archive) command -v docker >/dev/null ;;
    *) command -v bun >/dev/null && [[ -d "$BACKEND_DIR/node_modules" ]] ;;
  esac
}

run_stage() {
  echo "==> $1"
  if ! command -v xcodebuild >/dev/null; then
    echo "iOS: xcodebuild not found — skipped"
  elif ! ios_stage "$1"; then
    failed+=("iOS $1")
  fi
  if ! backend_toolchain_ready "$1"; then
    echo "backend: toolchain not ready for $1 — skipped"
  elif ! backend_stage "$1"; then
    failed+=("backend $1")
  fi
}

case "${1:-}" in
  "") stages=("${FAST_STAGES[@]}") ;;
  format-check | lint | build | test | acceptance | screenshots | archive) stages=("$1") ;;
  *) usage ;;
esac

held_lock=""
backend_pid=""
trap 'stop_backend; release_lock' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
failed=()
for stage in "${stages[@]}"; do run_stage "$stage"; done

if ((${#failed[@]})); then
  echo "FAILED: ${failed[*]}" >&2
  exit 1
fi
echo "verify: all stages passed"
