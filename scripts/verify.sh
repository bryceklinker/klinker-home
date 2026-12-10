#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

DEST="${IOS_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone 17,OS=26.4.1}"
PROJECT=ios/FamilySync.xcodeproj
ACCEPTANCE_RESULT=artifacts/acceptance/FamilySyncAcceptance.xcresult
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

ios_acceptance() {
  generate_project || return 1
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
    build | test) generate_project && xcodebuild_pretty -project "$PROJECT" -scheme FamilySync -destination "$DEST" "$1" ;;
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
