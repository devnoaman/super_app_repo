#!/usr/bin/env bash
# Runs a mini app (Flutter web dev server) and the Super App host pointed at it,
# so the host shows a "Dev mini app" card that loads your local build.
#
# Usage: tool/dev_mini_app.sh [mini_app_dir] [port]
#   HOST_DEVICE=<id>  device for the host (default: the iOS Simulator below,
#                     booted if needed; pass any `flutter devices` id, e.g.
#                     chrome or an Android device id, to use another)
#   SIMULATOR=<udid>  the iOS Simulator to boot (default: iPhone 18 Pro Max,
#                     41AD2EB5-57C5-4787-87DE-E979CBA17523, else any booted one)
#   TEST_BACKENDS=1   also start the Node.js test Gudea auth server (:8081) and
#                     Events backend (:8082) from tool/test_backends, and point
#                     the host's sign-in at them (real SSO handoff, end to end).
#                     The host signs in as the demo user 07700000000.
#   PAYMENTS=1        also start the test payments server (:8083) with a fake
#                     gateway. PAYMENTS=zaincash adds ZainCash's test
#                     environment, PAYMENTS=qicard QiCard's, PAYMENTS=all
#                     both. Pay from the mini app's "Payment" card.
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

GUDEA_JOB=""
EVENTS_JOB=""
if [ "${TEST_BACKENDS:-}" = "1" ]; then
  for p in 8081 8082; do
    if curl -s -o /dev/null "http://localhost:$p"; then
      echo "Port $p is already in use; stop that server first." >&2
      exit 1
    fi
  done
  for dir in tool/test_backends/gudea_auth_server tool/test_backends/events_backend; do
    [ -d "$dir/node_modules" ] || (cd "$dir" && npm install --silent)
  done
  echo "Starting test Gudea auth server :8081 (log: /tmp/test-gudea.log)"
  (cd tool/test_backends/gudea_auth_server && \
    exec node bin/serve.js --port 8081 --mini-app-origin "http://localhost:$PORT" \
      --events-url http://localhost:8082) >/tmp/test-gudea.log 2>&1 &
  GUDEA_JOB=$!
  echo "Starting test Events backend :8082 (log: /tmp/test-events.log)"
  (cd tool/test_backends/events_backend && \
    exec node bin/serve.js --port 8082 --gudea-issuer http://localhost:8081) \
    >/tmp/test-events.log 2>&1 &
  EVENTS_JOB=$!
fi

PAYMENTS_JOB=""
if [ -n "${PAYMENTS:-}" ]; then
  case "$PAYMENTS" in
    1) PAYMENTS_ARGS=(bin/serve.js) ;;
    zaincash) PAYMENTS_ARGS=(--env-file=zaincash-uat.env bin/serve.js) ;;
    qicard) PAYMENTS_ARGS=(--env-file=qicard-uat.env bin/serve.js) ;;
    all) PAYMENTS_ARGS=(--env-file=zaincash-uat.env --env-file=qicard-uat.env bin/serve.js) ;;
    *) echo "PAYMENTS must be 1, zaincash, qicard or all." >&2; kill "$MINI_APP_JOB" 2>/dev/null || true; exit 1 ;;
  esac
  if curl -s -o /dev/null "http://localhost:8083"; then
    echo "Port 8083 is already in use; stop that server first." >&2
    kill "$MINI_APP_JOB" 2>/dev/null || true
    exit 1
  fi
  echo "Starting test payments server :8083 (log: /tmp/test-payments.log)"
  (cd tool/test_backends/payments_server && \
    exec node "${PAYMENTS_ARGS[@]}") >/tmp/test-payments.log 2>&1 &
  PAYMENTS_JOB=$!
fi

cleanup() {
  if [ -f "$PID_FILE" ]; then kill "$(cat "$PID_FILE")" 2>/dev/null || true; fi
  kill "$MINI_APP_JOB" 2>/dev/null || true
  if [ -n "$GUDEA_JOB" ]; then kill "$GUDEA_JOB" 2>/dev/null || true; fi
  if [ -n "$EVENTS_JOB" ]; then kill "$EVENTS_JOB" 2>/dev/null || true; fi
  if [ -n "$PAYMENTS_JOB" ]; then kill "$PAYMENTS_JOB" 2>/dev/null || true; fi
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
    if [ -n "$GUDEA_JOB" ]; then
      adb -s "$d" reverse tcp:8081 tcp:8081 >/dev/null
      adb -s "$d" reverse tcp:8082 tcp:8082 >/dev/null
    fi
    if [ -n "$PAYMENTS_JOB" ]; then
      adb -s "$d" reverse tcp:8083 tcp:8083 >/dev/null
    fi
  done
fi

HOST_ARGS=(--dart-define="DEV_MINI_APP_URL=http://localhost:$PORT")
if [ -n "$GUDEA_JOB" ]; then
  HOST_ARGS+=(--dart-define="GUDEA_ISSUER=http://localhost:8081")
fi
if [ -n "$PAYMENTS_JOB" ]; then
  HOST_ARGS+=(--dart-define="PAYMENTS_URL=http://localhost:8083")
fi
if [ -z "${HOST_DEVICE:-}" ] && command -v xcrun >/dev/null; then
  # Default to the iOS Simulator: it reaches the Mac's localhost (a real
  # iPhone does not) and is the easiest to debug.
  SIM="${SIMULATOR:-41AD2EB5-57C5-4787-87DE-E979CBA17523}"
  if xcrun simctl list devices | grep -q "$SIM"; then
    xcrun simctl boot "$SIM" 2>/dev/null || true   # already booted is fine
  else
    SIM="$(xcrun simctl list devices booted | grep -Eo '[0-9A-F-]{36}' | head -1)"
  fi
  if [ -n "$SIM" ]; then
    # Show it: Simulator.app, or DeviceHub.app from Xcode 27 on. Not fatal:
    # flutter runs on a booted simulator without the window.
    DEV_APPS="$(xcode-select -p 2>/dev/null)/../Applications"
    open -a Simulator 2>/dev/null || open "$DEV_APPS/DeviceHub.app" 2>/dev/null || \
      echo "Simulator $SIM booted (no Simulator window app found)."
    HOST_DEVICE="$SIM"
  fi
fi
if [ -n "${HOST_DEVICE:-}" ]; then HOST_ARGS+=(-d "$HOST_DEVICE"); fi

cd apps/super_app_mobile
flutter run "${HOST_ARGS[@]}"
