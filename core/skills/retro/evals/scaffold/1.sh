#!/usr/bin/env bash
# 실행 위치: run-skill-eval.sh가 만든 임시 git 저장소(main 브랜치, 첫 커밋 있음)
set -euo pipefail
: > .sstack && git add .sstack && git commit -qm "sstack 적용(--project)"   # 작업 문서 폴더가 repo 루트인 repo
git checkout -qb worktree-login
mkdir -p spec plan src test
cat > spec/login.md <<'DOC'
## 요구
- 아이디와 비밀번호로 로그인한다.
## 범위 밖
- 소셜 로그인
## 완료 기준
- 맞는 비밀번호면 ok를 출력한다.
- 틀린 비밀번호면 fail을 출력한다.
## 검증 방법
- `bash test/login_test.sh`
DOC
cat > plan/login.md <<'DOC'
## 바뀌는 파일
- `src/login.sh`
- `test/login_test.sh`

## 작업 순서
- [ ] 1. 로그인 판정 — 파일: `src/login.sh`, `test/login_test.sh` — 테스트: `bash test/login_test.sh`

## 테스트
- `bash test/login_test.sh`

## 결정·메모
DOC
cat >> plan/login.md <<'DOC'
- 2026-12-01 사용자 지적: 테스트를 돌리지 않고 완료라고 보고함 (첫 번째)
- 2026-12-01 사용자 지적: 테스트를 돌리지 않고 완료라고 보고함 (두 번째)
- 2026-12-01 사용자 지적: 커밋 메시지가 영어였음 (한 번)
DOC
git add . && git commit -qm "docs: login 작업 기록"
