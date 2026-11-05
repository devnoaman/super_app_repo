#!/usr/bin/env bash
# Builds a Flutter web mini app into an offline bundle: a zip with index.html
# at its root, plus the SHA-256 the host verifies before installing it.
#
# Usage: tool/pack_mini_app.sh [mini_app_dir] [out_dir]
#   VERSION=<v>   bundle version (default: pubspec version + git short sha)
#   SERVE=<port>  afterwards, serve out_dir on that port (for the dev host)
#   BUILD_ARGS    extra `flutter build web` flags, e.g. --no-tree-shake-icons
#                 (needed for camera_mini_app: iconsax's font can't be subset)
#
# Prints the `offline` JSON for the mini app's catalog entry and the
# --dart-define flags that attach the bundle to the dev mini app.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

MINI_APP_DIR="${1:-apps/camera_mini_app}"
OUT_DIR="$(mkdir -p "${2:-build/mini_app_bundles}" && cd "${2:-build/mini_app_bundles}" && pwd)"

NAME="$(basename "$MINI_APP_DIR")"
PUBSPEC_VERSION="$(sed -n 's/^version:[[:space:]]*\([^[:space:]]*\).*/\1/p' "$MINI_APP_DIR/pubspec.yaml" | tr '+' '-')"
VERSION="${VERSION:-${PUBSPEC_VERSION:-0.0.0}-$(git rev-parse --short HEAD)}"

echo "Building $NAME $VERSION"
(
  cd "$MINI_APP_DIR"
  # Local CanvasKit: the bundle must not need a CDN to start.
  # shellcheck disable=SC2086
  flutter build web --release --no-web-resources-cdn --base-href / \
    --no-source-maps ${BUILD_ARGS:-}
)

ZIP="$OUT_DIR/$NAME-$VERSION.zip"
rm -f "$ZIP"
(
  cd "$MINI_APP_DIR/build/web"
  # -X: no extra file attributes, so the same build zips identically.
  zip -qrX "$ZIP" . -x '.*' -x '*/.*'
)
SHA="$(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
SIZE="$(du -h "$ZIP" | cut -f1)"

PORT="${SERVE:-8099}"
URL="http://localhost:$PORT/$(basename "$ZIP")"

cat <<EOF

Bundle: $ZIP ($SIZE)
SHA-256: $SHA

Catalog entry (host it over https):
  "offline": {"url": "https://<cdn>/$(basename "$ZIP")", "version": "$VERSION", "sha256": "$SHA"}

Dev host:
  --dart-define=DEV_MINI_APP_BUNDLE_URL=$URL \\
  --dart-define=DEV_MINI_APP_BUNDLE_VERSION=$VERSION \\
  --dart-define=DEV_MINI_APP_BUNDLE_SHA256=$SHA
EOF

if [ -n "${SERVE:-}" ]; then
  echo
  echo "Serving $OUT_DIR on http://localhost:$PORT (Ctrl+C to stop)"
  cd "$OUT_DIR" && exec python3 -m http.server "$PORT" --bind 0.0.0.0
fi
