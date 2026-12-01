# agent-harness (sstack)

코딩 에이전트가 의도를 잃지 않고, 양질의 fresh한 컨텍스트로 작업하며, 사람 개입이 줄어들도록 하는 얇은 개인 하네스다. Claude Code가 메인이고 Codex CLI와 Antigravity CLI(`agy`)는 보조다. 설계와 근거는 [`docs/THIN_HARNESS_DESIGN.md`](docs/THIN_HARNESS_DESIGN.md)(이하 구성안)에 있다. 구성안의 출처 경로는 조사 작업 공간 기준이다.

## 구성

```text
core/                         도구 중립 핵심층 (도구 위치로 symlink)
  AGENTS.md                   모든 프로젝트 공통 작업 습관
  skills/<이름>/              spec, check-spec(자동 허용) / handoff, retro, consult(수동)
    evals/evals.json          eval 케이스
    evals/scaffold/<id>.sh    케이스별 git 상태(브랜치, 작업 문서, 커밋)를 만드는 셋업 스크립트
  hooks/session-start.sh      SessionStart: compact면 지금 작업의 intent를 다시 넣고, startup이면 점검 시점을 알림
  hooks/pre-compact.sh        PreCompact: compaction 요약에 남길 항목 지정
  git-hooks/commit-msg        대상 repo의 .githooks/에 복사하는 plan 동기화 알림 (기본 observe)
  scripts/check-skill.py      SKILL.md 형식·분량 검사
  scripts/run-skill-eval.sh   skill eval 실행 (임시 git 저장소 + claude -p, 결과만 남김)
  templates/project/          대상 repo에 복사할 원본 (AGENTS.md, CLAUDE.md, 설정 등)
hosts/                        도구별 연결층 (복사)
  claude/settings.json        auto 모드, deny, 샌드박스, autoCompactWindow, worktree.baseRef, fork 모드 끔, plan 승인 때 컨텍스트 비우기, 훅 등록
  claude/rules/               언어·파일 종류별 규칙 (paths: 지정, 필요할 때 추가)
  codex/config.toml           승인 정책, SessionStart(compact) 훅
install.sh                    install.sh --host claude|codex|agy [--yes]
.githooks/pre-commit          커밋되는 SKILL.md 검사
.github/workflows/skill-eval.yml     skill eval (PR은 바뀐 skill, 매주는 모든 skill, 보고만, 기본 꺼짐)
.github/workflows/os-smoke.yml       Windows(Git Bash)·macOS에서 install.sh·훅·git 훅 확인, 수동 실행 때 Claude Code 실제 실행 확인
harness-evals/                하네스 평가 케이스와 기록
HARNESS_CHANGELOG.md          하네스를 써 본 뒤의 수정 기록
.last-audit                   하네스 점검 기록 (아래 설명)
```

## 설치

고정 위치에 clone한 뒤 설치 스크립트에 `--host`로 도구를 고르는 방식이다. gstack(`git clone ... ~/gstack && ./setup --host <도구>`)과 같은 방식이다. Claude Code plugin으로 만들지 않은 이유는 plugin이 권한·샌드박스·`env`·`autoCompactWindow` 같은 사용자 설정을 담지 못하기 때문이다(구성안 2장).

### 1. 준비물
- 모든 OS: `git`, `jq`, Python과 PyYAML
- Windows (모든 명령은 Git Bash에서 실행)
  - Git for Windows. 훅은 Git Bash로 실행된다.
  - jq: Git for Windows에 들어 있지 않다. `winget install jqlang.jq`(또는 `scoop install jq`, `choco install jq`)로 설치하고 Git Bash에서 `jq --version`으로 확인한다.
  - Python: `winget install 9NQ7512CXL7T -e`(Python install manager) 또는 Microsoft Store에서 설치한다. 명령은 `python`을 쓴다. `python`이 안 잡히거나 Store가 열리면 "앱 실행 별칭 관리"에서 Python (default) 별칭을 껐다 켠다.
  - PyYAML: `python -m pip install pyyaml` 뒤 `python -c "import yaml"`로 확인한다.
  - symlink: 설정 > 시스템 > 고급 > For developers에서 개발자 모드를 켠다(Windows 11 25H2 이전은 설정의 For developers 페이지, 켤 때 관리자 권한 필요). 켤 수 없으면 Git Bash를 관리자 권한으로 실행한다. `install.sh`가 시작할 때 symlink를 만들 수 있는지 먼저 확인한다.
- macOS·Linux: `pip install pyyaml` (또는 `python3 -m pip install pyyaml`)
- Linux·WSL2: 샌드박스용 `bubblewrap`, `socat`

### 2. clone과 설치
점검 알림 훅이 `~/agent-harness/.last-audit`을 읽으므로 `~/agent-harness`에 clone한다. Windows에서는 PowerShell이 아니라 Git Bash를 열고 아래 명령을 실행한다. `install.sh`는 bash 스크립트다.

```bash
git clone https://github.com/sena-1212/sstack.git ~/agent-harness
cd ~/agent-harness
./install.sh --host claude          # 필요하면 --host codex, --host agy 도
```

- 기존 `~/.claude/settings.json`·`~/.codex/config.toml`이 하네스 기준본과 다르면 diff만 보여 주고 덮어쓰지 않는다(옆에 `.harness-new`). 지킬 값을 기준본(`hosts/`)에 옮긴 뒤 `--yes`로 다시 실행하면 백업하고 덮어쓴다.
- 설치 위치에 이미 있던 파일·폴더는 `~/.agent-harness-backup/<시각>/` 아래로 옮긴다.
- native Windows에서는 샌드박스가 동작하지 않으므로 `sandbox.failIfUnavailable`을 `false`로 바꿔 복사한다. deny 규칙과 auto 모드로 막는다. `/ship`은 PR 열기와 리뷰까지만 되고 watch는 시작되지 않는다.
- 하네스 저장소의 git 훅 경로(`core.hooksPath .githooks`)도 설정한다.

### 3. `.last-audit` 적기
`.last-audit`은 하네스를 마지막으로 점검한 기록이다. 첫 줄은 점검한 날짜, 둘째 줄부터는 그 점검 때 쓰던 모델 식별자다.

```text
2026-12-01
claude-opus-5-5
```

Claude Code를 켤 때 `SessionStart` 훅이 지금 모델을 이 목록과 비교한다. 목록에 없는 모델이거나 마지막 점검 뒤 30일이 지났으면 "하네스 점검 시점" 알림을 띄운다. 점검을 기록하지 않으면 1일, 2일 뒤, 그 뒤로는 7일마다 다시 알린다(구성안 4-2). 모델이 바뀌면 예전 모델에 맞춘 규칙을 다시 봐야 하기 때문이다. 처음에는 둘째 줄이 비어 있어서 첫 실행 때 "모델 ○○ 로 점검한 기록이 없다" 알림이 뜬다. 그 알림에 나온 모델 식별자를 둘째 줄에 적고 커밋하면 된다. 점검을 마칠 때마다 날짜를 고친다.

### 4. 설치 뒤 확인
1. Claude Code 새 세션에서 `/context all`로 `~/.claude/CLAUDE.md`와 skill이 로드됐는지 본다.
2. 작업 문서가 있는 repo에서 `/compact`를 한 번 실행해 PreCompact·SessionStart 훅이 동작하는지 본다.
3. Codex를 쓰면 Codex에서 `/hooks`로 SessionStart 훅을 신뢰한다. 훅 파일을 고치면 다시 신뢰한다.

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
- 기본 브랜치가 `main`이 아니면 `git remote set-head origin -a`로 `origin/HEAD`를 맞춘다. 훅과 `check-spec`은 `origin/HEAD`가 없으면 `main`을 기본 브랜치로 본다.
- 위 변경을 직접 커밋한다(`/ship`은 규칙 파일을 커밋하지 않는다). 그다음 터미널에서 `git config core.hooksPath .githooks`를 실행한다.

## 작업 흐름 (구성안 6장 6단계)
1. main checkout을 최신으로 맞춘 뒤 `claude -w <이름>` (브랜치 `worktree-<이름>`, 작업 이름 `<이름>`)
2. `spec`으로 intent·spec 작성 → 승인·커밋
3. `/clear` 뒤 plan mode에서 spec을 주고 plan 작성
4. plan 승인 메뉴에서 "Yes, clear context and …"를 고른다. 비워진 컨텍스트가 AGENTS.md 작업 문서 규칙에 따라 plan을 `plan/<이름>.md`로 저장·커밋하고, 항목마다 새 서브에이전트에 맡겨 구현한다.
5. `check-spec` → `/ship` (Claude Code) 또는 `gh pr create` (다른 도구)
6. 사람이 merge → 작업 문서를 `archive/<날짜>-<이름>/`로 옮김

## skill eval
```bash
bash core/scripts/run-skill-eval.sh core/skills/check-spec     # 여러 skill을 한 번에 줘도 된다
```
- 케이스마다 임시 git 저장소를 만들고 `evals/scaffold/<id>.sh`로 브랜치·작업 문서·커밋을 준비한 뒤, 그 폴더에서 `claude -p`를 skill이 있을 때와 없을 때 한 번씩 실행한다. 결과는 `eval-results/<skill>/summary.md`에 기대 항목과 함께 남고, 판정은 사람이 한다.
- 로컬에서 돌리면 `~/.claude/skills`에 설치된 skill도 로드되므로, without 비교는 CI처럼 깨끗한 환경에서만 의미가 있다.
- skill을 고치는 동안에는 skill-creator(`/plugin install skill-creator@claude-plugins-official`)로 반복해도 된다.

## 하네스 개선
- 시점: 같은 지적 두 번째, 기능 완료(`check-spec`이 `retro`를 권함), skill 수정, 모델·Claude Code 큰 업데이트, 한 달에 한 번. 모델 변경과 30일 경과는 SessionStart 훅이 알린다(다시 알리는 간격 1일 → 2일 → 7일).
- skill eval은 CI를 켜면 매주 월요일에 모든 skill을 자동으로 돌린다(`skill-eval.yml`). 한 번 돌 때 eval 케이스마다 skill이 있을 때와 없을 때 두 번씩 `claude -p`를 실행하므로 구독 사용량을 쓴다.
- 적용: `retro` 제안 중 사용자가 고른 것만, `~/agent-harness`에서 연 세션에서 적용하고 `HARNESS_CHANGELOG.md`에 한 줄 남긴다. 점검 뒤 `.last-audit`을 갱신한다.

## 첫 실행에서 확인할 것 (Windows native, macOS)
`.github/workflows/os-smoke.yml`이 GitHub Actions의 Windows(Git Bash)·macOS 가상 머신에서 확인한다.
- **scripts job (push할 때마다):** `install.sh` 설치·재실행, 훅 스크립트(OS 경로 입력, 한글 intent, CRLF `.last-audit`, 다시 알리기 간격), `commit-msg`·`pre-commit`을 Claude Code 없이 직접 실행한다.
- **claude job (수동 실행):** 저장소 시크릿 `CLAUDE_CODE_OAUTH_TOKEN`(로컬에서 `claude setup-token`)을 넣고, Actions 탭에서 "os smoke" → Run workflow → `with_claude`를 체크해 실행한다. Claude Code를 실제로 실행해 SessionStart·PostToolUse 훅 호출, `if: Edit/Write(**/SKILL.md)` 조건, 헤드리스 `/compact`의 compaction 훅, macOS 샌드박스 아래 실행을 확인하고, 실제 훅 입력 JSON을 artifact로 남긴다. 구독 사용량을 조금 쓴다.

이 워크플로로 확인할 수 없는 것만 아래에 남긴다.
- 개발자 모드가 꺼진 노트북에서 `mklink`가 되는지(GitHub runner는 관리자 권한이라 확인되지 않음). 안 되면 개발자 모드를 켠다.
- 대화형 세션에서만 나오는 것: plan 승인 메뉴의 "Yes, clear context and …"
- Codex를 쓸 경우 SessionStart 훅이 Windows에서 실행되는지. 안 되면 `config.toml`의 훅에 `command_windows`를 적는다.
- Antigravity를 쓸 경우 Claude Code 전용 frontmatter 키(`context`, `background`, `disable-model-invocation`)를 무시하는지.

## 나중 단계에서 확인할 것
- **CI skill eval을 켤 때:** 로컬에서 `claude -p` 헤드리스 실행이 사람 입력 없이 끝나는지 먼저 확인한다. 그다음 `skill-eval.yml` 머리말의 세 단계를 따른다.
- **대상 repo와 첫 작업을 정한 뒤 (구성안 6장 6단계):**
  - compaction 뒤에도 intent가 유지되는가
  - plan을 "Yes, clear context and …"로 승인한 뒤 구현 모드로 넘어가고, plan이 `plan/<이름>.md`로 커밋되는가
  - 서브에이전트가 fork가 아닌 새 컨텍스트로 뜨고, 병렬 항목이 worktree로 격리되는가
  - `check-spec`이 같은 턴에 결과를 돌려주고, 실행한 명령과 결과를 근거로 붙이는가
  - 사람이 몇 번 끼어들었는가
- **macOS·Linux에서 쓸 때만:** `consult`가 샌드박스 안에서 `codex exec`·`agy -p`를 부를 수 있는지. 막히면 차단 메시지의 도메인을 `sandbox.network.allowedDomains`에 넣고, 그래도 안 되면 `sandbox.excludedCommands`에 `"codex exec *"`, `"agy -p *"`를 넣는다.
