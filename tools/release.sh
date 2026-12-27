#!/bin/bash
# 새 버전을 만들어 확인하고 GitHub에 올린다. 그냥 부르면 올리기 직전까지만 하고 build/release에 남긴다.
#   tools/release.sh            확인만
#   tools/release.sh --publish  main과 태그를 올리고 릴리스를 만든다
# 서명 키: ~/.nonstopsound/release-signing.key (NSS_KEY로 바꿀 수 있다)
set -euo pipefail
cd "$(dirname "$0")/.."
publish=""
case "${1:-}" in "") ;; --publish) publish=1 ;; *) echo "모르는 옵션: $1" >&2; exit 2 ;; esac
stop() { echo "멈춤: $*" >&2; exit 1; }
step() { printf '\n== %s\n' "$*"; }
key="${NSS_KEY:-$HOME/.nonstopsound/release-signing.key}"
repo="$(sed -n 's/.*var repository = "\([^"]*\)".*/\1/p' app/About.swift)"
version="$(plutil -extract CFBundleShortVersionString raw app/Info.plist)"
tag="v$version"; name="NonStopSound-$version.zip"; out="build/release"; app="$out/Non-Stop Sound.app"

step "저장소와 버전 $version"
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || stop "버전은 1.11.0처럼 세 자리여야 합니다: $version"
[ "$(git branch --show-current)" = main ] || stop "main에서만 올립니다"
[ -z "$(git status --porcelain)" ] || stop "커밋하지 않은 변경이 있습니다"
[ -z "$(git tag -l "$tag")" ] || stop "$tag 태그가 이미 있습니다. app/Info.plist의 버전을 올려 주세요"
notes="$(awk -v v="## $version " 'index($0, v) == 1 {on=1; next} /^## /{on=0} on' CHANGELOG.md)"
[ -n "${notes//[[:space:]]/}" ] || stop "CHANGELOG.md에 '## $version ' 부분이 없습니다"
tools/check-secrets.sh
public="$(swift tools/signing.swift public "$key")"
grep -qF "static let publicKey = \"$public\"" app/Installer.swift || stop "서명 키가 Installer.swift의 공개 키와 짝이 아닙니다"

step "시험"
if [ "${NSS_SKIP_TESTS:-}" = "$(git rev-parse HEAD)" ]; then echo "이 커밋에서 이미 통과했다고 해서 건너뜀"; else node tests/run.mjs; fi

step "만들기"
rm -rf "$out"; mkdir -p "$out"
./build.sh --output "$out" | grep -v '^ok'
ditto -c -k --norsrc --noextattr --noacl --keepParent "$app" "$out/$name"
swift tools/signing.swift sign "$key" "$out/$name"
{ printf '%s\n\n' "$notes"; sed -n '/<!-- 설치 -->/,/<!-- 설치 끝 -->/p' README.md | sed '1d;$d'; } > "$out/notes.md"
rm -rf "$app"

step "만든 파일 확인"
swift tools/signing.swift verify "$public" "$out/$name"
check="$(mktemp -d)"; trap 'rm -rf "$check"' EXIT
ditto -x -k "$out/$name" "$check"
new="$check/Non-Stop Sound.app"; binary="$new/Contents/MacOS/NonStopSound"
codesign --verify --strict --deep --all-architectures "$new"
[ "$(lipo -archs "$binary" | tr ' ' '\n' | sort | xargs)" = "arm64 x86_64" ] || stop "두 종류의 맥에서 도는 파일이 아닙니다"
[ "$(plutil -extract CFBundleShortVersionString raw "$new/Contents/Info.plist")" = "$version" ] || stop "압축 안의 버전이 다릅니다"
[[ "$(plutil -extract NSSBuild raw "$new/Contents/Info.plist")" =~ ^[0-9]{8}_[0-9]{4}$ ]] || stop "빌드 번호가 없습니다"
[ -f "$new/Contents/Resources/extension/manifest.json" ] || stop "확장 프로그램이 들어 있지 않습니다"
[ -z "$(find "$new" -type l)" ] || stop "링크가 들어 있습니다. 앱이 이런 파일은 받지 않습니다"
"$binary" --self-test | grep -v '^ok' || true
"$binary" --self-test > /dev/null || stop "자체 테스트 실패"
tools/check-secrets.sh "$new"; tools/check-secrets.sh "$out"
! grep -rlaF "$HOME" "$new" || stop "이 맥의 폴더 이름이 들어 있습니다"
echo "빌드 $(plutil -extract NSSBuild raw "$new/Contents/Info.plist"), $(du -h "$out/$name" | cut -f1 | xargs)"
shasum -a 256 "$out/$name"

if [ -z "$publish" ]; then
  step "확인만 했습니다. 올리면 할 일"
  printf 'main을 %s에 올림\n태그 %s\n릴리스 파일 %s, %s.sig\n\n설명:\n' "$repo" "$tag" "$name" "$name"; cat "$out/notes.md"
  exit 0
fi
step "올리기: $repo $tag"
remote="$(git remote get-url origin)"
[ "$remote" = "https://github.com/$repo.git" ] || stop "origin이 $repo가 아닙니다: $remote"
git push origin main
git tag -a "$tag" -m "Non-Stop Sound $version"
git push origin "refs/tags/$tag"
gh release create "$tag" --repo "$repo" --verify-tag --latest --title "Non-Stop Sound $version" --notes-file "$out/notes.md" "$out/$name" "$out/$name.sig"
