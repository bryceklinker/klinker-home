# shellcheck shell=bash

# xcbeautify never sees stderr, where xcodebuild logs IDELaunchParametersSnapshot on every launch.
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

# Concurrent runs in one worktree would both rewrite the project (xcodegen fails with "File exists").
generate_project() {
  acquire_lock "$PROJECT_LOCK" "project generation"
  (cd source/frontend && xcodegen generate --quiet --use-cache)
  local status=$?
  release_lock
  return "$status"
}

ios_acceptance() {
  local dest
  command -v bun >/dev/null || { missing_bun acceptance; return; }
  dest="$(simulator_destination "${IOS_ACCEPTANCE_DESTINATION:-}" "FamilySync Acceptance" iPhone-17)" || return 1
  with_backend "$(dirname "$ACCEPTANCE_RESULT")" run_tests_on_simulator FamilySyncAcceptance "$ACCEPTANCE_RESULT" "$dest"
}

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
