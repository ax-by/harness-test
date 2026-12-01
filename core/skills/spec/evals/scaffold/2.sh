#!/usr/bin/env bash
# 실행 위치: run-skill-eval.sh가 만든 임시 git 저장소(main 브랜치, 첫 커밋 있음)
set -euo pipefail
printf '# 프로젝트\n\n설치 방법은 아레와 같다.\n' > README.md
git add . && git commit -qm "README"
git checkout -qb worktree-readme-typo
