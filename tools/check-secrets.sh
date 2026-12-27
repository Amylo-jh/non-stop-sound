#!/bin/bash
# 서명에 쓰는 비밀 키가 폴더나 커밋에 들어 있으면 멈춘다. 찾은 내용은 보이지 않고 파일 이름만 알린다.
#   tools/check-secrets.sh            폴더와 커밋할 것과 커밋 기록
#   tools/check-secrets.sh 폴더        그 폴더 안의 모든 파일
set -euo pipefail
cd "$(dirname "$0")/.."
mark="NSS-ED25519-""PRIVATE:"
key="${NSS_KEY:-$HOME/.nonstopsound/release-signing.key}"
bad=""
patterns="$(mktemp)"; trap 'rm -f "$patterns"' EXIT       # mktemp는 본인만 읽을 수 있게 만든다
echo "$mark" > "$patterns"
[ -f "$key" ] && sed "s/^$mark//" "$key" >> "$patterns"
if [ $# -gt 0 ]; then
  bad="$(grep -rlaF -f "$patterns" "$1" || true)"
else
  bad="$(grep -rlaF --exclude-dir=.git -f "$patterns" . || true)"
  bad+="$(git grep --cached -laF -f "$patterns" || true)"
  # 기록에 한 번이라도 들어갔으면 지워도 남는다.
  while read -r word; do bad+="$(git log --all --format=%h -S"$word" 2>/dev/null || true)"; done < "$patterns"
  bad+="$(git ls-files -co | grep -E '\.(key|pem|p12|p8|mobileprovision)$' || true)"
fi
[ -z "$bad" ] || { printf '비밀 키가 들어 있습니다. 지우고 새 키로 바꾸세요:\n%s\n' "$bad" >&2; exit 1; }
