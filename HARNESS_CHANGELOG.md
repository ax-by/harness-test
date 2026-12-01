# 하네스 수정 기록

하네스를 고칠 때마다 한 줄 남긴다. `retro`나 에이전트가 초안을 쓰고 사용자가 승인한다. "결과" 칸은 몇 번 써 본 뒤 채운다. 변경 이유와 당시 모델을 적어 두면 모델이 바뀌었을 때 예전 모델용 규칙을 골라 걷어 낼 수 있다. (구성안 4-3)

형식: `날짜 | 변경 | 이유 | 예상 | 결과 | 모델`

2026-12-01 | 하네스 첫 구성: 구성안(docs/THIN_HARNESS_DESIGN.md) 2·3·6장의 구성 요소 전부 | 이유: 구성안 확정 | 예상: 의도 유지, fresh 컨텍스트, 사람 개입 감소 | 결과: | 모델: claude-opus-5-5
2026-12-01 | 구성안에 없던 것 추가: `core/templates/project/`(대상 repo에 복사할 AGENTS.md·plan 예시·설정 원본) | 이유: 3-1의 작업 문서 규칙 문장과 6장 3단계 파일을 둘 원본이 필요함 | 예상: 대상 repo 적용 때 빠뜨림 감소 | 결과: | 모델: claude-opus-5-5
2026-12-01 | `install.sh`가 PyYAML이 있는 `python3`/`python`을 찾아 skill 검사 훅 명령에 넣고, native Windows에서 `sandbox.failIfUnavailable`을 `false`로 바꿔 복사. `.githooks/pre-commit`도 `python3`가 없으면 `python`을 씀 | 이유: Windows에는 `python`만 있을 수 있고, native Windows는 샌드박스가 없어 `true`면 시작하지 않음(D12) | 예상: Windows native에서 설치 한 번으로 동작 | 결과: | 모델: claude-opus-5-5
2026-12-01 | `skill-eval.yml`은 저장소 변수 `SKILL_EVAL_ENABLED=true`일 때만 실행 | 이유: 구성안 4-4 "워크플로 전에 로컬 헤드리스 실행 확인"을 지키기 위함 | 예상: 확인 전 토큰 없이 실패하는 실행 없음 | 결과: | 모델: claude-opus-5-5
