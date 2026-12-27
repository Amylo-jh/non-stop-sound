#!/bin/bash
# 사용법: ./build.sh  ->  ~/Applications/Non-Stop Sound.app
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
app="$work/Non-Stop Sound.app"
mkdir -p "$app/Contents/MacOS" "$HOME/Applications"
cp Info.plist "$app/Contents/Info.plist"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.4" \
  main.swift Audio.swift Meter.swift Switcher.swift Bridge.swift Settings.swift Log.swift Power.swift Windows.swift Menus.swift SoundLog.swift -o "$app/Contents/MacOS/NonStopSound"
"$app/Contents/MacOS/NonStopSound" --self-test
codesign --force --sign - "$app"
rm -rf "$HOME/Applications/Non-Stop Sound.app"
mv "$app" "$HOME/Applications/"
rm -rf "$HOME/Applications/NonStopSound-extension"
cp -R extension "$HOME/Applications/NonStopSound-extension"
echo "완료: $HOME/Applications/Non-Stop Sound.app"
