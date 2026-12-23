#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
MODE="${1:-run}"
APP="Executive Queer"
if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Full Xcode is required to build and sign the native apps. Install Xcode and select it in Xcode Settings > Locations." >&2
  exit 1
fi
pkill -x "$APP" >/dev/null 2>&1 || true
xcodebuild -project ExecutiveQueer.xcodeproj -scheme ExecutiveQueer-macOS -configuration Release -derivedDataPath "$ROOT/build" build
BUNDLE="$ROOT/build/Build/Products/Release/$APP.app"
case "$MODE" in
  run) open -n "$BUNDLE" ;;
  --debug|debug) lldb -- "$BUNDLE/Contents/MacOS/$APP" ;;
  --logs|logs) open -n "$BUNDLE"; /usr/bin/log stream --info --predicate 'process == "Executive Queer"' ;;
  --telemetry|telemetry) open -n "$BUNDLE"; /usr/bin/log stream --info --predicate 'subsystem == "org.sweenlab.executive-queer"' ;;
  --verify|verify) open -n "$BUNDLE"; sleep 1; pgrep -x "$APP" >/dev/null ;;
  *) echo "Usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
