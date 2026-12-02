# sstack

코딩 에이전트가 작업 의도를 잃지 않고, 깨끗한 컨텍스트로 일하며, 사람이 덜 끼어들어도 되게 하는 얇은 개인 하네스다. Claude Code, Codex CLI, Antigravity CLI(`agy`)에서 쓰며 macOS와 Windows(Git Bash)를 지원한다.

skill 5개, Claude Code 훅 3종(`SessionStart`, `PreCompact`, `PostToolUse`), 공통 지침(`core/AGENTS.md`), 도구별 설정, 설치 스크립트로 이루어진다. 설계와 근거는 [`docs/THIN_HARNESS_DESIGN.md`](docs/THIN_HARNESS_DESIGN.md)(이하 구성안)에 있다.

## Workflow

1. **브랜치.** 작업용 브랜치에서 시작한다. 동시에 여러 작업을 할 때만 `claude -w <이름>`으로 worktree를 나눈다.
2. **정의.** `spec`으로 intent와 spec(완료 기준, 검증 방법)을 쓰고 승인받아 저장한다.
3. **계획.** spec을 저장한 같은 세션에서 바로 plan mode로 넘어가 plan을 쓴다. 승인 메뉴에서 "Yes, clear context and …"를 고르면, 비워진 컨텍스트가 plan을 `plan/<이름>.md`로 저장하고 구현한다. 항목을 끝낼 때마다 그 항목의 테스트를 다시 돌린 뒤 체크한다.
4. **확인.** `check-spec`이 구현을 spec과 plan에 대조하고, 실행한 명령과 결과를 근거로 붙인다.
5. **제출.** `/ship`(Claude Code) 또는 `gh pr create`로 PR을 연다. merge는 사람이 한다.

작업 문서(intent·spec·plan)는 repo 루트나 repo 밖 `~/.sstack/projects/<repo 키>/`에 있다(Apply to a project). repo에 있으면 커밋하고, repo 밖이면 저장만 한다. compaction이 일어나면 SessionStart 훅이 spec의 범위 밖·완료 기준과 intent를 9,000자 안에서 다시 넣는다.

## Skills

| Skill | Invoke | What it does |
|---|---|---|
| [`spec`](core/skills/spec/SKILL.md) | 자동 | 질문으로 요구를 좁혀 intent와 spec을 쓰고, 승인되면 저장한다(repo에 있으면 커밋). |
| [`check-spec`](core/skills/check-spec/SKILL.md) | 자동 | 구현을 spec의 완료 기준과 plan의 파일 목록에 대조해 근거와 함께 보고한다. |
| [`handoff`](core/skills/handoff/SKILL.md) | `/handoff` | 세션을 비우기 전에 다음 세션이 이어 갈 내용을 plan에 남긴다. |
| [`retro`](core/skills/retro/SKILL.md) | `/retro` | 끝난 세션을 돌아보고 하네스 수정안을 제안한다. 적용은 승인한 것만 한다. |
| [`consult`](core/skills/consult/SKILL.md) | `/consult codex\|agy` | 다른 에이전트 CLI에 작업 문서와 질문을 넘겨 두 번째 의견을 받는다. |

## Hooks

| Hook | What it does |
|---|---|
| `SessionStart` (`startup`) | 모델이 바뀌었거나 마지막 점검 뒤 30일이 지났으면 점검 시점을 알린다. |
| `SessionStart` (`compact`, `clear`) | 점검 시점이면 에이전트에게 점검 완료 기록 방법을 다시 넣는다. |
| `SessionStart` (`compact`) | 지금 작업의 문서 경로, spec의 범위 밖·완료 기준, intent를 다시 넣는다. |
| `PreCompact` | compaction 요약에 남길 항목을 지정한다. |
| `PostToolUse` (`**/SKILL.md`) | SKILL.md를 고치면 형식과 분량을 검사한다. |

Codex에는 `SessionStart`(`compact`)만 걸고, Antigravity에는 훅을 걸지 않는다.

## Install

skill·훅이 `~/agent-harness/core/scripts`를 부르므로 `~/agent-harness`에 clone한다. 다른 곳에 clone했으면 설치 스크립트가 `~/agent-harness` 링크를 만든다. Windows에서는 Git Bash에서 실행한다.

```bash
git clone https://github.com/sena-1212/sstack.git ~/agent-harness
cd ~/agent-harness
./install.sh --host claude          # 필요하면 --host codex, --host agy
```

- 기존 `~/.claude/settings.json`·`~/.codex/config.toml`이 다르면 diff만 보여 주고 덮어쓰지 않는다. 지킬 값을 `hosts/`에 옮긴 뒤 `--yes`로 다시 실행하면 백업하고 덮어쓴다.
- 설치 위치에 있던 파일은 `~/.agent-harness-backup/<시각>/`으로 옮긴다.
- `--host claude`는 `~/.sstack`(repo 밖 작업 문서 폴더)을 Claude Code의 작업 폴더 밖 접근 허용 목록(`permissions.additionalDirectories`)에 넣는다.
- 설치 뒤 Claude Code 새 세션에서 `/context all`로 지침과 skill이 로드됐는지 본다. Codex는 `/hooks`에서 SessionStart 훅을 신뢰한다.

plugin이 아니라 clone + `install.sh` 방식인 이유는 plugin이 권한·sandbox·`env` 같은 사용자 설정을 담지 못하기 때문이다(구성안 2장).

## Requirements

- 공통: `git`, `jq`, Python과 PyYAML(`python -m pip install pyyaml`)
- Windows
  - Git for Windows. 훅은 Git Bash로 실행된다.
  - jq는 Git for Windows에 없다: `winget install jqlang.jq`
  - Python: `winget install 9NQ7512CXL7T -e`(Python install manager). 명령은 `python`을 쓴다.
  - symlink를 위해 개발자 모드를 켠다(설정 > 시스템 > 고급 > For developers).
  - native Windows에서는 Claude Code sandbox가 동작하지 않아 샌드박스 없이 실행된다. sandbox가 필요하면 WSL2에서 쓴다.
- Linux·WSL2: sandbox용 `bubblewrap`, `socat`

## Apply to a project

작업할 repo 루트에서 실행한다. Claude에게 "sstack 적용해줘"라고 해도 된다. 이미 있는 파일은 덮어쓰지 않고, 다시 실행해도 결과가 같다.

```bash
~/agent-harness/install.sh --project           # repo에 커밋하는 방식
~/agent-harness/install.sh --project --local   # 커밋하지 않고 내 컴퓨터에만 두는 방식
```

| | `--project` | `--project --local` |
|---|---|---|
| When | 그 repo를 나만 쓰거나, 팀이 하네스 사용에 합의했을 때 | 여러 사람이 쓰는데 팀이 합의하지 않았을 때 |
| Work docs | repo 루트의 `intent/`·`spec/`·`plan/` (커밋) | `~/.sstack/projects/<repo 키>/` (커밋 안 함) |
| Repo files | `AGENTS.md`, `CLAUDE.md`(`@AGENTS.md`), `.claude/settings.json`, `.gitignore`·`.gitattributes`·`.worktreeinclude` 줄, `.sstack`(적용 표시) | 없음 (`.git/info/exclude`에 `.claude/worktrees/`만 더함) |
| commit-msg hook | `.githooks/commit-msg`. husky·pre-commit·lefthook이나 다른 `core.hooksPath`가 있으면 건너뜀 | 쓰지 않음 |

- 작업 문서 규칙은 두 방식 모두 사용자 지침(`~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`)에 있다. `--project`로 만든 `AGENTS.md`에는 그 repo의 명령어와 주의할 점을 채운다.
- `--project`로 만든 파일은 확인한 뒤 직접 커밋한다. `core.hooksPath`는 커밋되지 않으므로 clone마다 `--project`를 다시 실행한다.
- repo 키는 origin URL(없으면 공유 `.git` 폴더 경로)로 만든다. 같은 repo의 모든 worktree가 같은 작업 문서 폴더를 쓴다.
- 기본 브랜치가 `main`이 아니면 `git remote set-head origin -a`로 `origin/HEAD`를 맞춘다.

## Harness audit

1. 처음 Claude Code를 열면 SessionStart 훅이 오늘 날짜와 지금 모델을 기준으로 기록한다. 알림은 뜨지 않는다.
2. 그 뒤 모델이 바뀌었거나 마지막 점검 뒤 30일이 지나면 무엇이 바뀌었는지와 할 일을 알린다. 기록하지 않으면 1일, 2일 뒤, 그 뒤로는 7일마다 다시 알린다.
3. 점검을 마치면 Claude에게 "하네스 점검 끝났어"라고 말한다. Claude가 `core/scripts/audit-done.sh`로 날짜와 모델을 기록한다.

점검 방법은 구성안 4-1절에 있다. 기록은 `~/agent-harness/.state/`에 있고 git에 넣지 않는다(컴퓨터마다 다름). 수정은 `retro` 제안 중 승인한 것만 적용하고 `HARNESS_CHANGELOG.md`에 한 줄 남긴다.

## Repo layout

```text
core/AGENTS.md                공통 작업 습관
core/skills/<이름>/           SKILL.md, evals/(케이스, scaffold)
core/hooks/                   session-start.sh, pre-compact.sh
core/git-hooks/commit-msg     대상 repo용 plan 동기화 알림
core/scripts/                 check-skill.py, run-skill-eval.sh, work-docs.sh, audit-done.sh
core/templates/project/       install.sh --project가 repo에 만드는 파일
hosts/claude, hosts/codex/    도구별 설정 (agy는 core를 연결만 함)
install.sh                    --host: 컴퓨터 설치, --project [--local]: repo 적용
.githooks/pre-commit          커밋되는 SKILL.md 검사
.github/workflows/            skill-eval.yml, os-smoke.yml
harness-evals/                하네스 평가 기록
docs/THIN_HARNESS_DESIGN.md   구성안
```

## Checks

- **skill eval:** `bash core/scripts/run-skill-eval.sh core/skills/<이름>`. 임시 git 저장소에서 skill이 있을 때와 없을 때 `claude -p`를 한 번씩 실행하고 `eval-results/<skill>/summary.md`에 남긴다. 판정은 사람이 한다. CI(`skill-eval.yml`)는 저장소 변수 `SKILL_EVAL_ENABLED`로 켜며, PR에서는 바뀐 skill을, 매주 월요일에는 모든 skill을 돌린다.
- **OS 확인:** `os-smoke.yml`이 push마다 Windows·macOS에서 `install.sh`, 훅, git 훅을 실행한다. Actions에서 `with_claude`를 체크해 수동 실행하면 Claude Code를 실제로 띄워 훅 호출을 확인한다(시크릿 `CLAUDE_CODE_OAUTH_TOKEN` 필요, 구독 사용량을 씀).
