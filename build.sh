#!/bin/bash
# 사용법: ./build.sh          ~/Applications에 설치
#         ./build.sh --check  설치하지 않고 빌드와 자체 테스트만
#         ./build.sh --output 폴더  설치하지 않고, 애플 실리콘과 인텔에서 모두 도는 배포용 앱을 폴더에 만든다
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in ""|--check) ;; --output) [ -d "${2:-}" ] || { echo "폴더가 없습니다: ${2:-}" >&2; exit 2; }; output="$(cd "$2" && pwd)" ;; *) echo "모르는 옵션: $1" >&2; exit 2 ;; esac
# 크롬은 manifest.json에 적힌 아이콘이 하나라도 없으면 확장을 거부한다. 설치하기 전에 확인한다.
for icon in $(grep -o '"icons/[^"]*"' extension/manifest.json | tr -d '"' | sort -u); do
  [ -f "extension/$icon" ] || { echo "확장 아이콘이 없습니다: extension/$icon (CONTRIBUTING.md의 '앱 아이콘 더하기' 참고)" >&2; exit 1; }
done
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
app="$work/Non-Stop Sound.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
# 빌드 번호는 만든 때(UTC+9)다. CFBundleVersion에는 숫자와 점만 쓸 수 있어 밑줄이 든 것은 따로 넣는다.
stamp="${NSS_STAMP:-$(TZ=KST-9 date +%Y%m%d_%H%M)}"
plutil -replace CFBundleVersion -string "${stamp/_/.}" "$app/Contents/Info.plist"
plutil -replace NSSBuild -string "$stamp" "$app/Contents/Info.plist"
binary="$app/Contents/MacOS/NonStopSound"
compile() {
  swiftc -O -swift-version 5 -target "$1-apple-macos14.4" \
    main.swift Audio.swift Meter.swift Switcher.swift Bridge.swift Settings.swift Log.swift Power.swift Windows.swift Menus.swift SoundLog.swift Model.swift Pages.swift Icons.swift Hold.swift Extension.swift Sensitivity.swift Preview.swift SoundsPage.swift Notice.swift About.swift Release.swift LogView.swift Updater.swift Installer.swift Place.swift -o "$2"
}
if [ -n "${output:-}" ]; then
  compile arm64 "$work/arm64" & first=$!
  compile x86_64 "$work/x86_64"; wait "$first"
  lipo -create "$work/arm64" "$work/x86_64" -output "$binary"
else
  compile "$(uname -m)" "$binary"
fi
"$app/Contents/MacOS/NonStopSound" --self-test
if [ "${1:-}" = "--check" ]; then echo "빌드와 자체 테스트 통과. 설치하지 않았습니다."; exit 0; fi
# icons 폴더의 그림을 넣고, 목록에서 처음 나오는 그림을 Finder에 보일 기본 아이콘으로 만든다.
resources="$app/Contents/Resources"
mkdir -p "$resources/icons"
"$app/Contents/MacOS/NonStopSound" --icons > "$work/icons.txt"
while read -r file; do
  [ -f "icons/$file" ] || { echo "아이콘 없음, 건너뜀: $file"; continue; }
  cp "icons/$file" "$resources/icons/"
  [ -f "$resources/AppIcon.icns" ] && continue
  set="$work/AppIcon.iconset"; mkdir "$set"
  for size in 16 32 128 256 512; do
    sips -z $size $size "icons/$file" --out "$set/icon_${size}x$size.png" > /dev/null
    sips -z $((size * 2)) $((size * 2)) "icons/$file" --out "$set/icon_${size}x$size@2x.png" > /dev/null
  done
  iconutil -c icns "$set" -o "$resources/AppIcon.icns"
done < "$work/icons.txt"
# 내려받은 앱은 이것을 스스로 ~/Applications/NonStopSound-extension에 넣는다.
cp -R extension "$resources/extension"
find "$app" -name .DS_Store -delete

# 키체인에 이 이름의 코드 서명 인증서가 있으면 그것으로 서명한다. 새로 빌드해도 권한이 유지된다.
identity="$(security find-identity -p codesigning | awk '/"Non-Stop Sound Signing"/ && !n++ {print $2}')"
codesign --force --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
echo "서명: $([ -n "$identity" ] && echo "Non-Stop Sound Signing" || echo "임시 서명 (권한을 다시 허용해야 할 수 있음)")"
if [ -n "${output:-}" ]; then rm -rf "$output/Non-Stop Sound.app"; mv "$app" "$output/"; echo "만듦: $output/Non-Stop Sound.app"; exit 0; fi
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Non-Stop Sound.app"
mv "$app" "$HOME/Applications/"
rm -rf "$HOME/Applications/NonStopSound-extension"
cp -R extension "$HOME/Applications/NonStopSound-extension"
echo "완료: $HOME/Applications/Non-Stop Sound.app"
