# shellcheck shell=bash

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

# xcodebuild booting a Shutdown simulator itself installs the app before SpringBoard is up, and
# the launch then fails preflight checks.
boot_simulator() {
  xcrun simctl bootstatus "$1" -b >/dev/null
}

# A CI runner has too little memory to keep one stage's simulator booted while the next stage
# boots another; locally the simulator stays up so reruns skip the boot.
shutdown_simulator_in_ci() {
  is_ci || return 0
  xcrun simctl shutdown "$1" >/dev/null 2>&1 || true
}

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

# Runs on one simulator serialize: a second `xcodebuild test` reinstalls the app and kills the
# first run's app mid-test. Each scheme gets its own DerivedData because concurrent builds lock
# a shared build database.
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
  shutdown_simulator_in_ci "$udid"
  release_lock
  return "$status"
}
