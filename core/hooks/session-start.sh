#!/usr/bin/env bash
# core/hooks/session-start.sh — SessionStart (Claude Code matcher: startup|compact|clear, Codex: compact)
# compact: 지금 작업의 문서 경로, spec의 범위 밖·완료 기준, intent 전문, 최근 커밋을 다시 넣는다
# startup: 하네스 점검 시점을 사용자에게 알린다(다시 알리는 간격 1일 → 2일 → 7일)
# 점검 시점이면 startup·compact·clear 때 에이전트에게 점검 완료 기록 방법을 한 줄 넣는다
input=$(cat)
field() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null | tr -d '\r'; }   # Windows jq.exe는 줄바꿈을 CRLF로 낼 수 있다
src=$(field .source); cwd=$(field .cwd); [ -n "$cwd" ] || cwd=$PWD

# 점검 상태: ~/agent-harness/.state/ (git에 넣지 않음, 컴퓨터마다 다름). 샌드박스 안의 audit-done.sh가 쓸 수 있게 이 폴더만 allowWrite에 둔다.
S="$HOME/agent-harness/.state"; audit="$S/last-audit"; stamp="$S/audit-notified"; seen="$S/last-model"
today=${HARNESS_TODAY:-$(date +%F)}                                         # HARNESS_TODAY는 테스트용
dsec() { date -d "$1" +%s 2>/dev/null || date -j -f %F "$1" +%s 2>/dev/null; }
due=""; mkey=""
check_due() {   # $1 = 지금 모델(없으면 빈 값). 점검 시점이면 due에 이유를 적는다
  [ -f "$audit" ] || return
  local last models now ts days
  last=$(head -n1 "$audit" | tr -d '\r'); models=$(tail -n +2 "$audit" | tr -d '\r' | grep .)
  if [ -n "$1" ] && [ -n "$models" ] && ! printf '%s\n' "$models" | grep -qxF "$1"; then
    due="모델이 $(printf '%s\n' "$models" | tail -n1) → $1 로 바뀌었다. 예전 모델에 맞춘 지침·skill이 맞지 않을 수 있다"; mkey=$1
  fi
  now=$(dsec "$today") || return
  if ts=$(dsec "$last"); then
    days=$(( (now - ts) / 86400 ))
    [ "$days" -ge 30 ] && due="${due:+$due. }마지막 하네스 점검 뒤 ${days}일이 지났다"
  else due="${due:+$due. }점검 기록의 날짜를 읽지 못했다"; fi
}
agent_note() { echo "하네스 점검 시점이다: $due. 사용자가 하네스 점검을 마쳤다고 할 때 쓰는 기록 명령은 bash ~/agent-harness/core/scripts/audit-done.sh 이다."; }   # additionalContext는 명령이 아니라 사실 문장으로 쓴다(D7)

if [ "$src" = compact ] || [ "$src" = clear ]; then
  # 모델은 Claude Code startup 때 적어 둔 값을 쓴다(Codex compact 입력의 모델과 섞지 않는다)
  check_due "$(tr -d '\r' 2>/dev/null < "$seen")"
  [ -n "$due" ] && agent_note
fi

if [ "$src" = compact ]; then
  root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0     # git 저장소가 아니면 조용히 끝냄
  base=$(bash "$HOME/agent-harness/core/scripts/work-docs.sh" "$root") || exit 0   # 작업 문서를 쓰지 않는 repo
  [ "$base" = "$root" ] && loc="" || loc="$base/"                            # repo 밖(--local)이면 절대 경로로 보여 준다
  branch=$(git -C "$root" branch --show-current); [ -n "$branch" ] || exit 0
  slug=${branch#worktree-}; slug=${slug//\//-}
  f="$base/intent/$slug.md"; sp="$base/spec/$slug.md"
  if [ ! -f "$f" ]; then
    def=$(git -C "$root" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null); def=${def#origin/}
    [ "$branch" = "${def:-main}" ] && exit 0                                # 기본 브랜치에서는 출력하지 않음
    echo "현재 브랜치에 맞는 intent 파일이 없다. 작업 문서는 ${loc}intent/ 아래에 있다."; exit 0
  fi
  echo "현재 작업의 intent는 ${loc}intent/$slug.md, spec은 ${loc}spec/$slug.md, plan은 ${loc}plan/$slug.md 이다. 두 문서가 다르면 승인된 spec이 우선이고, plan mode 초안과 저장된 plan이 다르면 저장된 plan이 기준이다."
  # 훅 출력 한도 10,000자에서 머리말·커밋 몫을 뺀 9,000자 안에서 넣는다. compaction 때 가장 많이 빠지는 것은
  # 범위 제외와 작업 방식 지시라서(P2) spec의 범위 밖·완료 기준을 먼저 넣고, 남으면 intent 전문을 넣는다.
  chars() { local n; n=$(printf '%s\n' "$1" | LC_ALL=C.UTF-8 wc -m 2>/dev/null) || n=$(printf '%s\n' "$1" | wc -c); echo $((n)); }
  section() { [ -f "$1" ] && awk -v h="## $2" '{sub(/\r$/,"")} $0==h{p=1;print;next} /^## /{p=0} p' "$1"; }
  left=9000; out=""
  for part in "$(section "$sp" "범위 밖")" "$(section "$sp" "완료 기준")"; do
    [ -n "$part" ] || continue; n=$(chars "$part")
    [ "$n" -le "$left" ] && { out="$out$part"$'\n'; left=$((left - n)); }
  done
  [ -n "$out" ] && { echo "--- ${loc}spec/$slug.md (범위 밖·완료 기준) ---"; printf '%s' "$out"; }
  n=$(chars "$(cat "$f")")
  if [ "$n" -le "$left" ]; then echo "--- ${loc}intent/$slug.md ---"; cat "$f"
  else echo "intent 파일이 길어 경로만 넣었다."; fi
  echo "--- 최근 커밋 ---"; git -C "$root" log --oneline -5
  exit 0
fi

if [ "$src" = startup ]; then
  [ -d "$HOME/agent-harness" ] || exit 0
  mkdir -p "$S" || exit 0
  model=$(field .model)                                                     # model은 빠질 수 있다(공식 문서)
  [ -z "$model" ] || echo "$model" > "$seen"
  # 첫 실행: 점검 기록 파일이 없으면 오늘 날짜와 지금 모델을 기준으로 적고 알리지 않는다(바뀐 것이 없으므로).
  if [ ! -f "$audit" ]; then { echo "$today"; [ -z "$model" ] || echo "$model"; } > "$audit"; exit 0; fi
  # 첫 실행 때 모델을 받지 못했으면 지금 모델을 기준으로 더한다. 날짜는 그대로 두어 30일 기준이 계속 돈다.
  if [ -n "$model" ] && [ -z "$(tail -n +2 "$audit" | tr -d '\r' | grep .)" ]; then echo "$model" >> "$audit"; fi
  check_due "$model"
  [ -n "$due" ] || exit 0
  note=$(agent_note)
  # 다시 알리는 간격을 늘린다: 첫 알림 뒤 1일, 두 번째 뒤 2일, 세 번째부터 7일(gstack 업그레이드 안내와 같은 간격).
  # 점검 기록 내용이나 처음 보는 모델이 바뀌면 처음부터 다시 센다. 알리지 않는 날에도 에이전트에게는 기록 방법을 넣는다.
  key=$({ tr -d '\r' < "$audit"; printf '|%s' "$mkey"; } | cksum | cut -d' ' -f1)
  next=""; level=0; skey=""; [ -f "$stamp" ] && read -r next level skey < "$stamp"
  if [ "$skey" = "$key" ]; then
    if [[ "$today" < "$next" ]]; then
      jq -n --arg c "$note" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'; exit 0
    fi
  else level=0; fi
  case "${level:-0}" in 0) gap=1 ;; 1) gap=2 ;; *) gap=7 ;; esac
  nx=$(date -d "$today +$gap days" +%F 2>/dev/null || date -j -v+"${gap}"d -f %F "$today" +%F 2>/dev/null) || exit 0
  echo "$nx $(( ${level:-0} + 1 )) $key" > "$stamp"
  jq -n --arg m "$due. 하네스를 점검할 때다: /doctor prompt-audit, /skill-doctor를 실행하고 skill eval을 다시 돌린다(절차: ~/agent-harness/docs/THIN_HARNESS_DESIGN.md 4-1). 마치면 Claude에게 \"하네스 점검 끝났어\"라고 말하면 기록한다." --arg c "$note" \
    '{systemMessage: $m, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
fi
exit 0
