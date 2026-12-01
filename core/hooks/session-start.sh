#!/usr/bin/env bash
# core/hooks/session-start.sh — SessionStart (Claude Code matcher: startup|compact, Codex: compact)
# compact: 지금 작업의 intent 전문과 문서 경로, 최근 커밋을 다시 넣는다 / startup: 하네스 점검 시점을 하루 한 번 알린다
input=$(cat)
field() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }
src=$(field .source); cwd=$(field .cwd); [ -n "$cwd" ] || cwd=$PWD

if [ "$src" = compact ]; then
  root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0     # git 저장소가 아니면 조용히 끝냄
  [ -d "$root/intent" ] || exit 0                                           # 작업 문서를 쓰지 않는 repo
  branch=$(git -C "$root" branch --show-current); [ -n "$branch" ] || exit 0
  slug=${branch#worktree-}; slug=${slug//\//-}
  f="$root/intent/$slug.md"
  if [ ! -f "$f" ]; then
    def=$(git -C "$root" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null); def=${def#origin/}
    [ "$branch" = "${def:-main}" ] && exit 0                                # 기본 브랜치에서는 출력하지 않음
    echo "현재 브랜치에 맞는 intent 파일이 없다. 작업 문서는 intent/ 아래에 있다."; exit 0
  fi
  echo "현재 작업의 intent는 intent/$slug.md, spec은 spec/$slug.md, plan은 plan/$slug.md 이다. 두 문서가 다르면 승인된 spec이 우선이고, plan mode 초안과 커밋된 plan이 다르면 커밋된 plan이 기준이다."
  n=$(LC_ALL=C.UTF-8 wc -m < "$f" 2>/dev/null) || n=$(wc -c < "$f")         # 훅 출력 한도 10,000자에서 머리말·커밋 몫을 뺀 값
  if [ "$n" -le 9000 ]; then echo "--- intent/$slug.md ---"; cat "$f"
  else echo "intent 파일이 길어 경로만 넣었다."; fi
  echo "--- 최근 커밋 ---"; git -C "$root" log --oneline -5
  exit 0
fi

if [ "$src" = startup ]; then
  audit="$HOME/agent-harness/.last-audit"; stamp="$HOME/agent-harness/.audit-notified"
  [ -f "$audit" ] || exit 0
  today=$(date +%F); [ "$(cat "$stamp" 2>/dev/null)" = "$today" ] && exit 0  # 하루 한 번만 알림
  last=$(head -n1 "$audit" | tr -d '\r'); model=$(field .model); due=""
  if [ -n "$model" ] && ! tail -n +2 "$audit" | tr -d '\r' | grep -qxF "$model"; then due="모델 $model 로 점검한 기록이 없다"; fi
  ts=$(date -d "$last" +%s 2>/dev/null || date -j -f %F "$last" +%s 2>/dev/null) || exit 0
  days=$(( ($(date +%s) - ts) / 86400 ))
  [ "$days" -ge 30 ] && due="${due:+$due, }마지막 점검 뒤 ${days}일이 지났다"
  [ -n "$due" ] || exit 0
  echo "$today" > "$stamp"
  jq -n --arg m "하네스 점검 시점: $due. /doctor prompt-audit, /skill-doctor를 실행하고 skill eval을 다시 돌린 뒤 ~/agent-harness/.last-audit에 오늘 날짜와 모델을 적는다(절차: ~/agent-harness/docs/THIN_HARNESS_DESIGN.md 4-1)." '{systemMessage: $m}'
fi
exit 0
