#!/usr/bin/env bash
# release 빌드 → ~/Applications/AI Usage.app (ad-hoc 서명). 사용: scripts/build-app.sh [--run]
# 저장소가 iCloud 동기화 폴더(Documents 등)에 있으면 동기화가 번들에 확장 속성을 붙여 서명이 거부되므로,
# 번들은 동기화 밖(기본 ~/Applications, APP_DIR로 변경)에 만든다.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP="${APP_DIR:-$HOME/Applications}/AI Usage.app"
if [[ -e "$APP" ]]; then
  id=$(plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist")
  [[ "$id" == "io.github.claudeusagebar.ClaudeUsageBar" ]] || { echo "다른 앱이 설치돼 있습니다. $APP" >&2; exit 1; }
  rm -rf "$APP"
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/ClaudeUsageBar" "$APP/Contents/MacOS/AI Usage"
cp Resources/Info.plist "$APP/Contents/"
xattr -cr "$APP"
codesign --force --sign - "$APP"
echo "built $APP"
if [[ "${1:-}" == "--run" ]]; then
  for executable in "AI Usage" ClaudeUsageBar; do
    for pid in $(pgrep -x -u "$(id -u)" "$executable" || true); do
      if [[ "$(ps -p "$pid" -o comm=)" == "${APP_DIR:-$HOME/Applications}/$executable.app/Contents/MacOS/$executable" ]]; then
        kill -TERM "$pid"
      fi
    done
  done
  sleep 0.5
  open "$APP"
fi
