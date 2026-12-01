#!/usr/bin/env bash
# core/scripts/audit-done.sh — 사용자가 하네스 점검을 마쳤다고 하면 에이전트가 실행한다.
# 오늘 날짜와 SessionStart 훅이 마지막으로 본 모델을 ~/agent-harness/.state/last-audit 에 적는다.
# 이미 점검한 모델 목록은 유지하고, 지금 모델을 맨 끝에 둔다(다음 알림의 "A → B"에서 A가 된다).
set -u
S="$HOME/agent-harness/.state"; audit="$S/last-audit"
mkdir -p "$S" || exit 1
today=${HARNESS_TODAY:-$(date +%F)}
model=$(tr -d '\r' 2>/dev/null < "$S/last-model")
old=$(tail -n +2 "$audit" 2>/dev/null | tr -d '\r' | grep .)
{
  echo "$today"
  [ -z "$old" ] || printf '%s\n' "$old" | grep -vxF "${model:-}"
  [ -z "$model" ] || echo "$model"
} > "$audit.tmp" && mv "$audit.tmp" "$audit" || exit 1
echo "하네스 점검을 기록했다: $today${model:+ ($model)}"
