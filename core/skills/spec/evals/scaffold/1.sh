#!/usr/bin/env bash
# 실행 위치: run-skill-eval.sh가 만든 임시 git 저장소(main 브랜치, 첫 커밋 있음)
set -euo pipefail
: > .sstack && git add .sstack && git commit -qm "sstack 적용(--project)"   # 작업 문서 폴더가 repo 루트인 repo
mkdir -p src/auth src/mail
echo 'export function signup(email) { return { email }; }' > src/auth/signup.js
echo 'export function send(to, body) {}' > src/mail/send.js
git add . && git commit -qm "회원가입과 메일 발송"
git checkout -qb worktree-email-verify
