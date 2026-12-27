# shellcheck shell=bash

free_port() {
  python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'
}

backend_failed_to_start() {
  echo "backend $1; log: $2" >&2
  tail -n 20 "$2" >&2
  echo "host load: $(uptime)" >&2
  memory_pressure -Q 2>/dev/null | sed 's/^/host memory: /' >&2
  echo "host processes: $(ps -A | wc -l | tr -d ' '); busiest:" >&2
  ps -Ao pid,pcpu,state,comm -r | head -n 16 >&2
  return 1
}

# The port is not reserved until the backend binds it, so only its own listening record, from a
# process still alive, proves this run holds the port.
has_listening_record() {
  python3 -I - "$@" 2>/dev/null <<'PY'
import json, sys

path, host, port = sys.argv[1], sys.argv[2], int(sys.argv[3])

def record(line):
    try:
        return json.loads(line)
    except ValueError:
        return {}

with open(path) as log:
    records = [record(line) for line in log]
listening = [r for r in records if isinstance(r, dict) and r.get("message") == "auth-api listening"]
sys.exit(0 if any(r.get("host") == host and r.get("port") == port for r in listening) else 1)
PY
}

wait_for_backend() {
  local port="$1" log="$2" deadline=$((SECONDS + BACKEND_READY_SECONDS))
  until has_listening_record "$log" "$BACKEND_HOST" "$port"; do
    kill -0 "$backend_pid" 2>/dev/null || { backend_failed_to_start "exited before listening on port $port" "$log"; return 1; }
    ((SECONDS < deadline)) ||
      { backend_failed_to_start "did not report listening on port $port within ${BACKEND_READY_SECONDS}s" "$log"; return 1; }
    sleep 0.2
  done
  kill -0 "$backend_pid" 2>/dev/null || backend_failed_to_start "exited after listening on port $port" "$log"
}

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

missing_bun() {
  if is_ci; then
    echo "iOS $1: bun not found — FAILED (CI must run the UI suites against the local Bun API; install bun)" >&2
    return 1
  fi
  echo "iOS $1: bun not found — SKIPPED (the UI suites sign in against the local Bun API; CI runs them)" >&2
}
