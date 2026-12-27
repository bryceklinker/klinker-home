# shellcheck shell=bash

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

# archive needs only Docker; the rest need bun and an installed workspace, since bun alone may be
# on PATH of a runner that never installed source/backend.
backend_toolchain_ready() {
  case "$1" in
    archive) command -v docker >/dev/null ;;
    *) command -v bun >/dev/null && [[ -d "$BACKEND_DIR/node_modules" ]] ;;
  esac
}
