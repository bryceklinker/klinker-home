# shellcheck shell=bash

is_ci() {
  [[ -n "${CI:-}" || -n "${GITHUB_ACTIONS:-}" ]]
}

release_lock() {
  [[ -z "$held_lock" ]] || rm -rf "${LOCK_ROOT:?}/$held_lock"
  held_lock=""
}

# mkdir is atomic, which makes it a lock on macOS (no flock). A lock whose PID is dead was left by a
# SIGKILLed run and is taken over.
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
