# 하네스 평가

선택 사항이다. 모델이나 하네스를 크게 바꿨을 때, 끝난 실제 작업을 다시 실행해 하네스가 여전히 도움이 되는지 비교한다. 맞는 하네스는 모델과 작업마다 다르므로 자기 모델과 자기 작업으로 평가한다. (구성안 4-4)

## 케이스 만들기
- 실제 작업이 끝나면(PR merge 뒤) 남기고 싶은 작업을 케이스로 남긴다.
- 폴더 하나가 케이스 하나다: `harness-evals/<작업 이름>/`
  - `case.json`: `_template/case.json` 형식. 대상 repo, 시작 커밋, 작업 이름.
  - `intent.md`, `spec.md`, `plan.md`: 승인된 작업 문서 사본. plan은 체크박스를 모두 비운 상태로 둔다.

## 실행
1. 대상 repo에서 시작 커밋으로 worktree를 만든다: `git worktree add ../eval-<작업 이름> <start_commit>`
2. 그 worktree에 작업 문서를 `intent/`, `spec/`, `plan/` 아래 `<작업 이름>.md`로 복사하고 커밋한다.
3. 헤드리스로 구현한다. 사람 입력 없이 끝나야 하므로 auto 모드를 붙인다.
   ```bash
   claude -p --permission-mode auto --output-format json \
     "plan/<작업 이름>.md를 읽고 이어서 구현한다."
   ```
4. spec의 `## 검증 방법`을 직접 실행해 완료 기준 통과 수를 센다.
5. 아래 표에 한 줄을 더한다. 시간과 토큰은 3단계 JSON 출력에서 읽는다.

## 결과 기록
`autoCompactWindow` 500K와 기본값의 차이도 같은 표에 남긴다. 판정 기준은 두지 않고 기록만 한다.

| 날짜 | 케이스 | 모델 | 하네스 커밋 | autoCompactWindow | 완료 기준 통과 | 사람 개입 | 시간 | 토큰 |
|---|---|---|---|---|---|---|---|---|
