#!/bin/bash
# 검사를 돌린 뒤 SketchUp 설치 파일(.rbz)을 dist/에 만든다.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(ruby -e 'puts File.read("src/sj_furniture.rb", encoding: "UTF-8")[/VERSION = .([\d.]+)/, 1]')
OUT="dist/sj_furniture_v${VERSION}.rbz"

ruby test/test_core.rb
ruby test/test_sketchup.rb

mkdir -p dist
rm -f "$OUT"
(cd src && zip -r -X -q "../$OUT" sj_furniture.rb sj_furniture -x '*.DS_Store')

# 묶은 파일을 다시 풀어, 그 안의 내용만으로도 전 과정이 도는지 확인한다.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
unzip -q "$OUT" -d "$TMP"
SJ_SRC="$TMP" ruby test/test_sketchup.rb

echo "만들었습니다: $OUT ($(du -h "$OUT" | cut -f1))"
