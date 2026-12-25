#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
set -euo pipefail

LIB_DIR="$(cd "$(dirname "$0")" && pwd)/lib"
# shellcheck source=lib/common.sh
source "$LIB_DIR/common.sh"
# shellcheck source=lib/ios-simulator.sh
source "$LIB_DIR/ios-simulator.sh"
# shellcheck source=lib/ios-stages.sh
source "$LIB_DIR/ios-stages.sh"
# shellcheck source=lib/local-api.sh
source "$LIB_DIR/local-api.sh"
# shellcheck source=lib/backend-stages.sh
source "$LIB_DIR/backend-stages.sh"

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
BACKEND_READY_SECONDS=90
BACKEND_HOST=127.0.0.1
APPROVED_ACCEPTANCE_EMAIL=approved@acceptance.test
RUN_STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
FAST_STAGES=(format-check lint build test)
TEST_AUTH_MARKERS=(test-sign-in TestAuthenticator TestSignInRequest FAMILYSYNC_TEST_)

usage() {
  echo "usage: scripts/verify.sh [fast|format-check|lint|build|test|acceptance|screenshots|archive]..." >&2
  exit 2
}

stages=()
(($#)) || set -- fast
for arg in "$@"; do
  case "$arg" in
    fast) stages+=("${FAST_STAGES[@]}") ;;
    format-check | lint | build | test | acceptance | screenshots | archive) stages+=("$arg") ;;
    *) usage ;;
  esac
done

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
