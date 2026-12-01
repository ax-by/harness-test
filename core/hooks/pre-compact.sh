#!/usr/bin/env bash
# core/hooks/pre-compact.sh — PreCompact (Claude Code). stdout이 compaction 요약의 지시가 된다
input=$(cat); cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null | tr -d '\r'); [ -n "$cwd" ] || cwd=$PWD
echo "요약에는 다음이 들어간다: 사용자 의도와 핵심 요구(원문 인용), 사용자가 교정한 내용과 금지 사항(원문 그대로), 결정한 것과 이유, 완료한 작업과 정확한 파일 경로·명령·값, 미해결 버그와 실패한 접근·에러 원문, 진행 중이던 작업의 정확한 상태와 다음 단계. 반복된 도구 출력과 원본 로그는 요약하지 않는다."
root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0
base=$(bash "$HOME/agent-harness/core/scripts/work-docs.sh" "$root") || exit 0
[ "$base" = "$root" ] && loc="" || loc="$base/"
branch=$(git -C "$root" branch --show-current); [ -n "$branch" ] || exit 0
slug=${branch#worktree-}; slug=${slug//\//-}
[ -f "$base/intent/$slug.md" ] && echo "이 작업의 intent·spec·plan은 ${loc}intent/$slug.md, ${loc}spec/$slug.md, ${loc}plan/$slug.md 에 있고, 요약에는 이 경로가 들어간다."
exit 0
