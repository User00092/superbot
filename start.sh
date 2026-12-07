
#!/usr/bin/env bash

set -Eeuo pipefail

if [[ -z "${AUTH_PASSWORD:-}" ]]; then
    echo "ERROR: AUTH_PASSWORD must be configured."
    exit 1
fi

mkdir -p "$DATA_DIR" "$WORKSPACE_DIR"

# Restore browser installation if the home volume is empty
agent-browser install

echo "Starting SuperBot..."

botd &
BOTD_PID=$!

echo "Starting Caddy..."

caddy run \
    --config /etc/caddy/Caddyfile \
    --adapter caddyfile &
CADDY_PID=$!

cleanup() {
    kill -TERM "$BOTD_PID" "$CADDY_PID" 2>/dev/null || true
    wait "$BOTD_PID" "$CADDY_PID" 2>/dev/null || true
}

trap cleanup EXIT
trap 'exit 0' TERM INT

wait -n "$BOTD_PID" "$CADDY_PID"
