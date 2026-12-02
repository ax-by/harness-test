#!/usr/bin/env bash
# core/scripts/run-skill-eval.sh <skill 폴더>... — skill eval을 헤드리스로 실행하고 결과를 남긴다(판정은 사람이 한다).
# 케이스마다 임시 git 저장소를 만들고(main 브랜치, 첫 커밋), evals/scaffold/<id>.sh가 있으면 실행해 브랜치·파일·커밋을 준비한 뒤
# 그 폴더에서 claude -p를 skill이 있을 때(with)와 없을 때(without) 한 번씩 실행한다.
# Windows Git Bash는 /로 시작하는 인자("/handoff")를 경로로 바꾸므로 claude -p 호출에서 변환을 끈다.
# 결과: eval-results/<skill>/<id>/<with|without>/ (result.json, final.txt, git-state.txt) 와 eval-results/<skill>/summary.md
# 주의: 로컬에서 돌리면 ~/.claude/skills 에 설치된 skill도 로드되므로 without 비교는 깨끗한 환경(CI)에서만 의미가 있다.
set -u
out_root=${EVAL_OUT:-eval-results}; turns=${EVAL_MAX_TURNS:-30}
command -v claude >/dev/null || { echo "claude CLI가 필요하다." >&2; exit 1; }
command -v jq >/dev/null || { echo "jq가 필요하다." >&2; exit 1; }
[ $# -ge 1 ] || { echo "사용법: $0 core/skills/<이름> [...]" >&2; exit 1; }

for skill_dir in "$@"; do
  skill_dir=$(cd "$skill_dir" && pwd -P); name=$(basename "$skill_dir")
  evals="$skill_dir/evals/evals.json"; [ -f "$evals" ] || { echo "건너뜀: $name (evals.json 없음)"; continue; }
  sum="$out_root/$name/summary.md"; mkdir -p "$out_root/$name"
  printf '# %s eval 결과\n\n' "$name" > "$sum"
  n=$(jq '.evals | length' "$evals")
  for i in $(seq 0 $((n - 1))); do
    id=$(jq -r ".evals[$i].id" "$evals"); prompt=$(jq -r ".evals[$i].prompt" "$evals")
    printf '## 케이스 %s\n\n프롬프트: %s\n\n기대:\n' "$id" "$prompt" >> "$sum"
    jq -r ".evals[$i].expectations[] | \"- [ ] \" + ." "$evals" >> "$sum"
    for mode in with without; do
      dir="$out_root/$name/$id/$mode"; mkdir -p "$dir"; dir=$(cd "$dir" && pwd -P)
      tmp=$(mktemp -d)
      ( cd "$tmp" && git init -q -b main && git config user.email eval@example.invalid && git config user.name eval \
        && git commit -q --allow-empty -m init ) || { echo "임시 저장소 생성 실패" >&2; exit 1; }
      if [ -f "$skill_dir/evals/scaffold/$id.sh" ]; then
        ( cd "$tmp" && bash "$skill_dir/evals/scaffold/$id.sh" ) > "$dir/scaffold.log" 2>&1 || echo "scaffold 실패: $name/$id (scaffold.log)" >&2
      fi
      if [ "$mode" = with ]; then
        mkdir -p "$tmp/.claude/skills" && cp -R "$skill_dir" "$tmp/.claude/skills/$name"
        rm -rf "$tmp/.claude/skills/$name/evals"
        echo ".claude/" >> "$tmp/.git/info/exclude"                     # skill 복사본이 git 변경으로 잡히지 않게
      fi
      echo "실행 중: $name 케이스 $id ($mode). claude -p가 끝날 때까지 출력이 없다." >&2
      ( cd "$tmp" && MSYS2_ARG_CONV_EXCL='*' claude -p "$prompt" --permission-mode auto --max-turns "$turns" --output-format json < /dev/null ) \
        > "$dir/result.json" 2> "$dir/stderr.txt"
      jq -r '.result // empty' "$dir/result.json" > "$dir/final.txt" 2>/dev/null
      { git -C "$tmp" branch --show-current; git -C "$tmp" log --oneline -5; git -C "$tmp" status --short; } > "$dir/git-state.txt" 2>&1
      rm -rf "$tmp"
      printf '\n### %s\n\n```text\n%s\n```\n' "$mode" "$(head -c 4000 "$dir/final.txt")" >> "$sum"
    done
    printf '\n' >> "$sum"
  done
  echo "완료: $sum"
done
exit 0
