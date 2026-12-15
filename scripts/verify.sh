#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

DEST="${IOS_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone 17,OS=26.4.1}"
PROJECT=ios/FamilySync.xcodeproj
ACCEPTANCE_RESULT=artifacts/acceptance/FamilySyncAcceptance.xcresult
UNIT_RESULT=artifacts/unit/FamilySync.xcresult
ACCEPTANCE_SIMULATOR="FamilySync Acceptance"
ACCEPTANCE_DEVICE_TYPE=com.apple.CoreSimulator.SimDeviceType.iPhone-17
ACCEPTANCE_RUNTIME=com.apple.CoreSimulator.SimRuntime.iOS-26-4
LOCK_ROOT="${TMPDIR:-/tmp}/familysync-simulator-locks"
FAILED_BUNDLES_KEPT=3
FAST_STAGES=(format-check lint build test)

usage() {
  echo "usage: scripts/verify.sh [format-check|lint|build|test|acceptance]" >&2
  exit 2
}

xcodebuild_pretty() {
  if command -v xcbeautify >/dev/null; then
    xcodebuild "$@" | xcbeautify
  else
    xcodebuild -quiet "$@"
  fi
}

generate_project() {
  (cd ios && xcodegen generate --quiet)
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

acceptance_simulator_udid() {
  xcrun simctl list devices available -j | python3 -I -c '
import json, sys
devices = json.load(sys.stdin)["devices"].get(sys.argv[2], [])
print(next((d["udid"] for d in devices if d["name"] == sys.argv[1]), ""))
' "$ACCEPTANCE_SIMULATOR" "$ACCEPTANCE_RUNTIME"
}

acceptance_destination() {
  [[ -n "${IOS_ACCEPTANCE_DESTINATION:-}" ]] && { echo "$IOS_ACCEPTANCE_DESTINATION"; return; }
  local udid
  udid="$(acceptance_simulator_udid)" || return 1
  [[ -n "$udid" ]] || udid="$(xcrun simctl create "$ACCEPTANCE_SIMULATOR" "$ACCEPTANCE_DEVICE_TYPE" "$ACCEPTANCE_RUNTIME")" || return 1
  echo "platform=iOS Simulator,id=$udid"
}

# Why: when xcodebuild boots a Shutdown simulator itself, it installs the app before
# SpringBoard is up; SpringBoard then treats the app as a stale placeholder and refuses
# the launch ("Busy — Application failed preflight checks"). Waiting for a full boot first
# removes that race.
boot_simulator() {
  xcrun simctl bootstatus "$1" -b >/dev/null
}

release_simulator_lock() {
  rm -rf "$LOCK_ROOT/$1"
}

# Why: `xcodebuild test` reinstalls the app on its simulator, so a second run on the same
# simulator kills the first run's app mid-test ("Lost connection to the application").
# mkdir is atomic, which makes it a lock on macOS (no flock). A lock whose recorded PID is
# dead was left by a run killed with SIGKILL, so it is taken over.
acquire_simulator_lock() {
  local lock="$LOCK_ROOT/$1" holder is_waiting=""
  mkdir -p "$LOCK_ROOT"
  until mkdir "$lock" 2>/dev/null; do
    holder="$(cat "$lock/pid" 2>/dev/null || true)"
    if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then
      echo "removing stale lock on simulator $1 (pid $holder is gone)" >&2
      release_simulator_lock "$1"
      continue
    fi
    [[ -n "$is_waiting" ]] || echo "waiting for simulator $1 — in use by verify.sh pid ${holder:-?} ($lock)" >&2
    is_waiting=1
    sleep 2
  done
  echo $$ >"$lock/pid"
  trap "release_simulator_lock '$1'" EXIT
}

# Why: the next run deletes the result bundle before testing, so a failure's evidence
# moves aside to a timestamped name; only the latest few are kept.
keep_failed_bundle() {
  local bundle="$1" udid="$2" dir stamp
  dir="$(dirname "$bundle")"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  [[ -d "$bundle" ]] && mv "$bundle" "$dir/failed-$stamp.xcresult" &&
    echo "failed result bundle: $dir/failed-$stamp.xcresult" >&2
  if [[ "$bundle" == "$ACCEPTANCE_RESULT" ]]; then
    xcrun simctl spawn "$udid" log show --last 5m --style compact \
      --predicate 'process == "FamilySync" OR process == "FamilySyncAcceptanceTests-Runner"' \
      >"$dir/failed-$stamp.log" 2>&1
    echo "simulator log: $dir/failed-$stamp.log" >&2
  fi
  find "$dir" -maxdepth 1 -name 'failed-*.xcresult' | sort -r | tail -n +$((FAILED_BUNDLES_KEPT + 1)) |
    while read -r old; do rm -rf "$old" "${old%.xcresult}.log"; done
}

run_tests_on_simulator() {
  local scheme="$1" bundle="$2" dest="$3" udid status=0
  udid="$(destination_udid "$dest")" || return 1
  generate_project || return 1
  acquire_simulator_lock "$udid"
  boot_simulator "$udid" || status=1
  rm -rf "$bundle"
  ((status)) || xcodebuild_pretty test -project "$PROJECT" -scheme "$scheme" -destination "$dest" \
    -resultBundlePath "$bundle" || status=1
  ((status)) && keep_failed_bundle "$bundle" "$udid"
  release_simulator_lock "$udid"
  trap - EXIT
  return "$status"
}

ios_acceptance() {
  local dest
  dest="$(acceptance_destination)" || return 1
  run_tests_on_simulator FamilySyncAcceptance "$ACCEPTANCE_RESULT" "$dest"
}

ios_stage() {
  case "$1" in
    format-check) swiftformat --lint ios ;;
    lint) swiftlint lint --strict ;;
    build) generate_project && xcodebuild_pretty build -project "$PROJECT" -scheme FamilySync -destination "$DEST" ;;
    test) run_tests_on_simulator FamilySync "$UNIT_RESULT" "$DEST" ;;
    acceptance) ios_acceptance ;;
  esac
}

run_stage() {
  echo "==> $1"
  if ! command -v xcodebuild >/dev/null; then
    echo "iOS: xcodebuild not found — skipped"
  elif ! ios_stage "$1"; then
    failed+=("iOS $1")
  fi
  echo "backend: no project yet — skipped"
}

case "${1:-}" in
  "") stages=("${FAST_STAGES[@]}") ;;
  format-check | lint | build | test | acceptance) stages=("$1") ;;
  *) usage ;;
esac

trap 'exit 130' INT
trap 'exit 143' TERM
failed=()
for stage in "${stages[@]}"; do run_stage "$stage"; done

if ((${#failed[@]})); then
  echo "FAILED: ${failed[*]}" >&2
  exit 1
fi
echo "verify: all stages passed"
