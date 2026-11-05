#!/usr/bin/env bash
# Runs a mini app (Flutter web dev server) and the Super App host pointed at it,
# so the host shows a "Dev mini app" card that loads your local build.
#
# Usage: tool/dev_mini_app.sh [mini_app_dir] [port]
#   HOST_DEVICE=<id>  device for the host (default: flutter picks / prompts)
#
# The host runs in the foreground (r / R work as usual). The mini app runs in
# the background; reload it with:
#   kill -USR1 $(cat /tmp/miniapp-dev.pid)   # hot reload
#   kill -USR2 $(cat /tmp/miniapp-dev.pid)   # hot restart
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

MINI_APP_DIR="${1:-apps/camera_mini_app}"
PORT="${2:-55414}"
LOG=/tmp/miniapp-dev.log
PID_FILE=/tmp/miniapp-dev.pid

if curl -s -o /dev/null "http://localhost:$PORT"; then
  echo "Port $PORT is already in use; stop that server or pass another port." >&2
  exit 1
fi

echo "Starting mini app ($MINI_APP_DIR) on http://localhost:$PORT (log: $LOG)"
(
  cd "$MINI_APP_DIR"
  exec flutter run -d web-server --web-port "$PORT" --web-hostname 0.0.0.0 \
    --pid-file "$PID_FILE" </dev/null
) >"$LOG" 2>&1 &
MINI_APP_JOB=$!

cleanup() {
  if [ -f "$PID_FILE" ]; then kill "$(cat "$PID_FILE")" 2>/dev/null || true; fi
  kill "$MINI_APP_JOB" 2>/dev/null || true
  rm -f "$PID_FILE"
}
trap cleanup EXIT INT TERM

printf "Waiting for the mini app to compile"
for _ in $(seq 1 300); do
  if curl -s -o /dev/null "http://localhost:$PORT"; then break; fi
  if ! kill -0 "$MINI_APP_JOB" 2>/dev/null; then
    echo; echo "Mini app failed to start, see $LOG:" >&2
    tail -20 "$LOG" >&2
    exit 1
  fi
  printf "."
  sleep 1
done
echo " ready."

# Android devices reach the dev server as localhost: a secure context, and much
# faster than the emulator's 10.0.2.2 route.
if command -v adb >/dev/null; then
  for d in $(adb devices | awk 'NR>1 && $2=="device" {print $1}'); do
    adb -s "$d" reverse "tcp:$PORT" "tcp:$PORT" >/dev/null
  done
fi

HOST_ARGS=(--dart-define="DEV_MINI_APP_URL=http://localhost:$PORT")
if [ -n "${HOST_DEVICE:-}" ]; then HOST_ARGS+=(-d "$HOST_DEVICE"); fi

cd apps/super_app_mobile
flutter run "${HOST_ARGS[@]}"
