#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

DEST="${IOS_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone 17,OS=26.4.1}"
PROJECT=ios/FamilySync.xcodeproj
ACCEPTANCE_RESULT=artifacts/acceptance/FamilySyncAcceptance.xcresult
UNIT_RESULT=artifacts/unit/FamilySync.xcresult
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
  case "$DEST" in
    *id=*) echo "${DEST##*id=}" | cut -d, -f1 ;;
    *) xcrun simctl list devices available -j | python3 -I -c '
import json, re, sys
dest = sys.argv[1]
name = re.search(r"name=([^,]+)", dest).group(1)
os_ver = re.search(r"OS=([0-9]+)\.([0-9]+)", dest)
runtime = "iOS-%s-%s" % os_ver.groups()
devices = json.load(sys.stdin)["devices"]
print(next(d["udid"] for key, ds in devices.items() if key.endswith(runtime) for d in ds if d["name"] == name))
' "$DEST" ;;
  esac
}

# Why: when xcodebuild boots a Shutdown simulator itself, it installs the app before
# SpringBoard is up; SpringBoard then treats the app as a stale placeholder and refuses
# the launch ("Busy — Application failed preflight checks"). Waiting for a full boot first
# removes that race.
boot_simulator() {
  local udid
  udid="$(destination_udid)" || return 1
  xcrun simctl bootstatus "$udid" -b >/dev/null
}

ios_unit_test() {
  generate_project && boot_simulator || return 1
  rm -rf artifacts/unit
  xcodebuild_pretty test -project "$PROJECT" -scheme FamilySync -destination "$DEST" \
    -resultBundlePath "$UNIT_RESULT" && return 0
  echo "unit tests failed — result bundle: $UNIT_RESULT" >&2
  return 1
}

ios_acceptance() {
  generate_project && boot_simulator || return 1
  rm -rf artifacts/acceptance
  xcodebuild_pretty test -project "$PROJECT" -scheme FamilySyncAcceptance -destination "$DEST" \
    -resultBundlePath "$ACCEPTANCE_RESULT" && return 0
  echo "acceptance failed — result bundle: $ACCEPTANCE_RESULT" >&2
  return 1
}

ios_stage() {
  case "$1" in
    format-check) swiftformat --lint ios ;;
    lint) swiftlint lint --strict ;;
    build) generate_project && xcodebuild_pretty build -project "$PROJECT" -scheme FamilySync -destination "$DEST" ;;
    test) ios_unit_test ;;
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

failed=()
for stage in "${stages[@]}"; do run_stage "$stage"; done

if ((${#failed[@]})); then
  echo "FAILED: ${failed[*]}" >&2
  exit 1
fi
echo "verify: all stages passed"
