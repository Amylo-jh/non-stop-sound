#!/bin/bash
# 사용법: ./build.sh  ->  ~/Applications/Non-Stop Sound.app
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
app="$work/Non-Stop Sound.app"
mkdir -p "$app/Contents/MacOS" "$HOME/Applications"
cp Info.plist "$app/Contents/Info.plist"
if [ -f AppIcon.icns ]; then mkdir -p "$app/Contents/Resources"; cp AppIcon.icns "$app/Contents/Resources/"; fi
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.4" \
  main.swift Audio.swift Meter.swift Switcher.swift Bridge.swift Settings.swift Log.swift Power.swift Windows.swift Menus.swift SoundLog.swift Model.swift Pages.swift -o "$app/Contents/MacOS/NonStopSound"
"$app/Contents/MacOS/NonStopSound" --self-test
# 키체인에 이 이름의 코드 서명 인증서가 있으면 그것으로 서명한다. 새로 빌드해도 권한이 유지된다.
identity="$(security find-identity -p codesigning | awk '/"Non-Stop Sound Signing"/ && !n++ {print $2}')"
codesign --force --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
echo "서명: $([ -n "$identity" ] && echo "Non-Stop Sound Signing" || echo "임시 서명 (권한을 다시 허용해야 할 수 있음)")"
rm -rf "$HOME/Applications/Non-Stop Sound.app"
mv "$app" "$HOME/Applications/"
rm -rf "$HOME/Applications/NonStopSound-extension"
cp -R extension "$HOME/Applications/NonStopSound-extension"
echo "완료: $HOME/Applications/Non-Stop Sound.app"
