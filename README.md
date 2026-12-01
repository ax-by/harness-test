# agent-harness (sstack)

코딩 에이전트가 의도를 잃지 않고, 양질의 fresh한 컨텍스트로 작업하며, 사람 개입이 줄어들도록 하는 얇은 개인 하네스다. Claude Code가 메인이고 Codex CLI와 Antigravity CLI(`agy`)는 보조다. 설계와 근거는 [`docs/THIN_HARNESS_DESIGN.md`](docs/THIN_HARNESS_DESIGN.md)(이하 구성안)에 있다. 구성안의 출처 경로는 조사 작업 공간 기준이다.

## 구성

```text
core/                         도구 중립 핵심층 (도구 위치로 symlink)
  AGENTS.md                   모든 프로젝트 공통 작업 습관
  skills/                     spec, check-spec(자동 허용) / handoff, retro, consult(수동)
  hooks/session-start.sh      SessionStart: compact면 지금 작업의 intent를 다시 넣고, startup이면 점검 시점을 알림
  hooks/pre-compact.sh        PreCompact: compaction 요약에 남길 항목 지정
  git-hooks/commit-msg        대상 repo의 .githooks/에 복사하는 plan 동기화 알림 (기본 observe)
  scripts/check-skill.py      SKILL.md 형식·분량 검사
  templates/project/          대상 repo에 복사할 원본 (AGENTS.md, CLAUDE.md, plan 예시 등)
hosts/                        도구별 연결층 (복사)
  claude/settings.json        auto 모드, deny, 샌드박스, autoCompactWindow, worktree.baseRef, 훅 등록
  claude/rules/               언어·파일 종류별 규칙 (paths: 지정, 필요할 때 추가)
  codex/config.toml           승인 정책, SessionStart(compact) 훅
install.sh                    install.sh --host claude|codex|agy [--yes]
.githooks/pre-commit          커밋되는 SKILL.md 검사
.github/workflows/skill-eval.yml  바뀐 skill eval (보고만, 기본 꺼짐)
harness-evals/                하네스 평가 케이스와 기록
HARNESS_CHANGELOG.md          하네스 수정 기록
.last-audit                   마지막 점검 날짜(첫 줄)와 점검한 모델 식별자(둘째 줄부터)
```

## 설치

### 1. 준비물
- 모든 OS: `git`, `jq`, Python과 PyYAML(`pip install pyyaml`)
- Windows: Git for Windows. 훅은 Git Bash로 실행된다. symlink를 만들려면 개발자 모드를 켜거나 관리자 권한으로 실행한다.
- Linux·WSL2: 샌드박스용 `bubblewrap`, `socat`

### 2. clone과 설치
점검 알림 훅이 `~/agent-harness/.last-audit`을 읽으므로 `~/agent-harness`에 clone한다.

```bash
git clone https://github.com/sena-1212/sstack.git ~/agent-harness
cd ~/agent-harness
./install.sh --host claude          # 필요하면 --host codex, --host agy 도
```

- 기존 `~/.claude/settings.json`·`~/.codex/config.toml`이 하네스 기준본과 다르면 diff만 보여 주고 덮어쓰지 않는다(옆에 `.harness-new`). 지킬 값을 기준본(`hosts/`)에 옮긴 뒤 `--yes`로 다시 실행하면 백업하고 덮어쓴다.
- native Windows에서는 샌드박스가 동작하지 않으므로 `sandbox.failIfUnavailable`을 `false`로 바꿔 복사한다. deny 규칙과 auto 모드로 막는다. `/ship`은 PR 열기와 리뷰까지만 되고 watch는 시작되지 않는다.
- 하네스 저장소의 git 훅 경로(`core.hooksPath .githooks`)도 설정한다.

### 3. 설치 뒤 확인
1. `.last-audit` 둘째 줄에 지금 쓰는 모델 식별자를 적고 커밋한다. 예: `claude-opus-5-5`
2. Claude Code 새 세션에서 `/context all`로 `~/.claude/CLAUDE.md`와 skill이 로드됐는지 본다.
3. 작업 문서가 있는 repo에서 `/compact`를 한 번 실행해 PreCompact·SessionStart 훅이 동작하는지 본다.
4. Codex를 쓰면 Codex에서 `/hooks`로 SessionStart 훅을 신뢰한다. 훅 파일을 고치면 다시 신뢰한다.

## 대상 repo에 적용 (구성안 6장 3~4단계)
`core/templates/project/`의 파일을 대상 repo에 복사한다.

| 원본 | 대상 repo 위치 |
|---|---|
| `AGENTS.md` | `AGENTS.md` (명령어·하지 말 것·주의할 점을 채움, 작업 문서 규칙은 그대로) |
| `CLAUDE.md` | `CLAUDE.md` (`@AGENTS.md` 한 줄) |
| `claude/settings.json` | `.claude/settings.json` (예외 없는 보호 경로만 `Edit(경로)` deny로) |
| `gitattributes` | `.gitattributes`에 추가 |
| `gitignore` | `.gitignore`에 추가 |
| `worktreeinclude` | `.worktreeinclude` |
| `../../git-hooks/commit-msg` | `.githooks/commit-msg` (실행 권한: `git update-index --chmod=+x`) |
| `plan/_example.md` | 복사하지 않음. plan 형식 참고용 |

- 포매터 `PostToolUse` 훅과 `Stop` 훅은 그 repo의 검사가 몇 초 안에 끝날 때만 `.claude/settings.json`에 넣는다.
- 샌드박스 안에서 빌드·테스트가 도는지, PR마다 테스트를 돌리는 CI와 필수 status check가 있는지, auto-merge가 꺼져 있는지 확인한다.
- 위 변경을 직접 커밋한다(`/ship`은 규칙 파일을 커밋하지 않는다). 그다음 터미널에서 `git config core.hooksPath .githooks`를 실행한다.

## 작업 흐름 (구성안 6장 6단계)
1. main checkout을 최신으로 맞춘 뒤 `claude -w <이름>` (브랜치 `worktree-<이름>`, 작업 이름 `<이름>`)
2. `spec`으로 intent·spec 작성 → 승인·커밋
3. 새 세션에서 plan mode로 `plan/<이름>.md` 작성 → 승인·커밋
4. 새 세션에서 구현. 시작 문장:
   ```text
   plan/<작업 이름>.md를 읽고, 작업 순서 항목마다 새 서브에이전트에 맡겨 구현한다. 바뀌는 파일이 겹치지 않고 서로 의존하지 않는 항목만 worktree 격리로 병렬로 돌린다. 항목이 끝나면 테스트를 다시 돌리고 체크한다.
   ```
5. `check-spec` → `/ship` (Claude Code) 또는 `gh pr create` (다른 도구)
6. 사람이 merge → 작업 문서를 `archive/<날짜>-<이름>/`로 옮김

## 하네스 개선
- 시점: 같은 지적 두 번째, 기능 완료(`check-spec`이 `retro`를 권함), skill 수정, 모델·Claude Code 큰 업데이트, 한 달에 한 번. 모델 변경과 30일 경과는 SessionStart 훅이 하루 한 번 알린다.
- 적용: `retro` 제안 중 사용자가 고른 것만, `~/agent-harness`에서 연 세션에서 적용하고 `HARNESS_CHANGELOG.md`에 한 줄 남긴다. 점검 뒤 `.last-audit`을 갱신한다.
- skill eval: 고치는 동안은 로컬 skill-creator(`/plugin install skill-creator@claude-plugins-official`). CI eval은 `.github/workflows/skill-eval.yml` 머리말의 세 단계를 마친 뒤 켠다.

## 첫 실행에서 확인할 것
- `consult`: 샌드박스 안에서 `codex exec`·`agy -p`가 도는지. 막히면 차단 메시지의 도메인을 `sandbox.network.allowedDomains`에 넣고, 그래도 안 되면 `sandbox.excludedCommands`에 `"codex exec *"`, `"agy -p *"`를 넣는다.
- Antigravity가 Claude Code·Codex용 frontmatter 키(`disable-model-invocation`, `context`)를 무시하는지.
- Codex를 native Windows에서 쓸 때 SessionStart 훅 명령이 실행되는지. 안 되면 `config.toml`의 훅에 `command_windows`를 적는다.
- `skill-eval.yml`: 플러그인 설치 입력과 `--permission-mode auto`가 Action에서 동작하는지.
