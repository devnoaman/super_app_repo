#!/usr/bin/env bash
# Back-compat wrapper. From any project that depends on super_app_manager:
#   dart run super_app_manager packmini [mini_app_dir] [out_dir]
#
# Usage: tool/pack_mini_app.sh [mini_app_dir] [out_dir]
#   VERSION=<v>   bundle version (default: pubspec version + git short sha)
#   SERVE=<port>  afterwards, serve out_dir on that port (for the dev host)
#   BUILD_ARGS    extra `flutter build web` flags, e.g. --no-tree-shake-icons
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
resolve() {
  local d="$1"
  [[ "$d" != /* ]] && d="$ROOT/$d"
  (cd "$d" && pwd)
}
MINI="$(resolve "${1:-apps/camera_mini_app}")"
mkdir -p "${2:-$ROOT/build/mini_app_bundles}"
OUT="$(resolve "${2:-$ROOT/build/mini_app_bundles}")"
cd "$ROOT/packages/super_app_manager"
exec dart run super_app_manager packmini "$MINI" "$OUT"
