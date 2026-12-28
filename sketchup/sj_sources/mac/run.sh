#!/bin/bash
# 보조 스케치업 2025를 하나 더 띄워 작업 스크립트(task_*.rb) 하나를 돌린다. (SJ_플러그인/시험/run.sh 와 같은 방식)
# 쓰는 법: run.sh <task_*.rb> <out 이름> [기다릴 초]
# 열려 있는 다른 스케치업 창은 건드리지 않는다. 끝나면 보조 창만 저장하지 않고 스스로 닫힌다.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
TASK="$1"; OUT="$2"; WAIT="${3:-300}"
APP="/Applications/SketchUp 2025/SketchUp.app"
LOADER="$DIR/loader.rb"
OUTDIR="$DIR/out/$OUT"
mkdir -p "$OUTDIR"
rm -f "$OUTDIR/done.txt" "$OUTDIR/log.txt"
printf '{"target":"scratch.skp","task":"%s","out":"%s","src":"%s"}\n' "$TASK" "$OUT" "${SJ_SRC:-../src}" > "$DIR/run.json"

open -n -a "$APP" "$DIR/scratch.skp" --args -RubyStartup "$LOADER"

activated=0
for i in $(seq 1 "$WAIT"); do
  sleep 1
  if [ -f "$OUTDIR/done.txt" ]; then break; fi
  # 15초가 지나도 살아 있다는 기록이 없으면 이 창만 앞으로 불러 Ruby를 깨운다.
  if [ "$i" -ge 15 ] && [ ! -f "$OUTDIR/log.txt" ] && [ "$activated" -lt 3 ] && [ $((i % 10)) -eq 5 ]; then
    PID="$(pgrep -f "RubyStartup $LOADER" | head -1)"
    if [ -n "$PID" ]; then
      osascript -l JavaScript -e "ObjC.import('AppKit'); \$.NSRunningApplication.runningApplicationWithProcessIdentifier($PID).activateWithOptions(2)" >/dev/null 2>&1
      activated=$((activated + 1))
      echo "[run] activated pid $PID at ${i}s"
    fi
  fi
done
echo "[run] done=$(cat "$OUTDIR/done.txt" 2>/dev/null || echo none) after ${i}s"
exit 0
