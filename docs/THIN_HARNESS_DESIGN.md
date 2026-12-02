# 얇은 하네스 구성안 (Claude Code 메인, Codex·Antigravity CLI 보조)

여러 종류의 출처가 공통으로 말하는 방향만 골라 구성했다. 출처마다 말이 다른 쟁점은 7장에서 하나의 결론으로 확정했다. 출처 코드는 8장에 있다.

- **적용 범위:** 로컬 컴퓨터의 CLI. 메인은 Claude Code(구독 요금제, 1M 컨텍스트 모델)이고, Codex CLI와 Antigravity CLI(`agy`)는 보조로 쓴다. 클라우드 세션은 범위 밖이다.
- **도구 중립:** 핵심층(지침, skill, 작업 문서, git 훅, 훅 로직)은 특정 도구에 묶이지 않게 두고, 도구마다 다른 부분(설정, 훅 등록, 권한)만 연결층에 둔다. 특정 도구에만 있는 기능은 그 도구의 연결층에서만 쓴다.
- **사람과 에이전트의 역할:** 사람은 intent·spec·plan을 승인하고 PR을 merge한다. 구현과 검증은 에이전트가 한다.
- **규칙의 세기:** 규칙을 출처보다 강하게 두지 않는다. 모델이 이미 잘하는 일은 공식 문서나 논문 근거가 있을 때 하네스에서 뺀다.

---

## 1. 공통 방향 한눈에 보기

| 방향 | 공식 문서·블로그 | 논문 | 발표 | 공개 저장소·커뮤니티 |
|---|---|---|---|---|
| 항상 읽히는 지침은 짧게, 코드에 없는 것만 | D1, D2 | B1, P1, P4, L1 | T1, T2, T3, T7 | R1~R5, R8 |
| 꼭 지켜야 하는 규칙은 글이 아니라 훅·deny·샌드박스로 강제하고, 그 수는 적게 | D1, D3, A5 | P1, P5, L2 | T1, T2 | R8, R9 |
| 모델이 이미 잘하는 일은 하네스로 강제하지 않는다 | D1 | B3, B11, P4 | T3, E3 | K1 |
| 의도·spec·plan은 대화가 아니라 파일에 두고, 그 파일을 기준으로 삼는다 | D1, A6, S1 | P2, P6, P7, B4, B5 | T1, T7 | R3, R5, R6, R12 |
| 완료 기준을 적고, 에이전트의 자기 보고와 별개로 검증 | D1, A1, A2 | P8, B6, B7 | T1, T2, T5, T7 | R1~R4, C1 |
| 지침·skill은 낡고 쌓이니 주기적으로 정리 | D2, D3, A1 | L4, L5, B8, P4, E1 | T3, T4, T6 | R9, R10 |
| 승인 클릭 대신 auto 모드를 쓰고, 그 아래에 deny와 샌드박스를 둔다 | D1, D10, A5, O1, O2 | P10, P11, L3, B9 | T1 | C2 |
| 핵심은 도구 중립으로 두고 설치·훅만 도구별로 나눈다 | D3, O5, O7, AG | - | - | R1, R2, R4, R5, R10, R12, R13 |
| 개인 설정과 repo 설정을 나눈다 | D2, D4, D5 | - | T1 | R1, R2, R7 |

---

## 2. 전체 구조

```text
개인 하네스 저장소 "agent-harness" (GitHub private repo, 로컬 clone: ~/agent-harness)
├─ core/                               (도구 중립 핵심층)
│  ├─ AGENTS.md                        ⇢ ~/.claude/CLAUDE.md, ~/.codex/AGENTS.md, ~/.gemini/AGENTS.md  (모든 프로젝트 공통 작업 습관)
│  ├─ skills/<이름>/                    ⇢ ~/.claude/skills/<이름>, ~/.agents/skills/<이름>, ~/.gemini/config/skills/<이름>
│  │   ├─ SKILL.md                     (도구 이름 없이 쓴 본문 + Claude Code용 frontmatter)
│  │   ├─ agents/openai.yaml           (Codex 수동 전용 표시, 수동 skill만)
│  │   ├─ evals/evals.json             (skill-creator 평가 케이스)
│  │   └─ evals/scaffold/<id>.sh       (케이스별 git 상태를 만드는 셋업 스크립트, 4-4)
│  ├─ hooks/session-start.sh           ⇢ ~/.claude/hooks/  (compact: 작업 문서 다시 넣기 / startup: 점검 시점 알림)
│  ├─ scripts/work-docs.sh             (작업 문서 폴더 찾기: repo 루트 또는 ~/.sstack/projects/<repo 키>/)
│  ├─ scripts/audit-done.sh            (점검 완료 기록, 에이전트가 실행)
│  ├─ hooks/pre-compact.sh             ⇢ ~/.claude/hooks/  (compaction 요약 지시)
│  ├─ git-hooks/commit-msg             (각 repo의 .githooks/에 복사하는 원본)
│  ├─ scripts/check-skill.py           (SKILL.md 형식·분량 검사)
│  ├─ scripts/run-skill-eval.sh        (skill eval 실행: 임시 git 저장소 + `claude -p`, 결과만 남김, 4-4)
│  └─ templates/project/               (install.sh --project가 대상 repo에 만드는 원본: AGENTS.md 틀, CLAUDE.md, 설정 등)
├─ hosts/                              (도구별 연결층)
│  ├─ claude/settings.json             → ~/.claude/settings.json  (auto 모드, deny, 샌드박스, 훅 등록, autoCompactWindow, plan 승인 때 컨텍스트 비우기, ~/.sstack 접근 허용)
│  ├─ claude/rules/*.md                ⇢ ~/.claude/rules/        (언어·파일 종류별 규칙, paths: 지정)
│  └─ codex/config.toml                → ~/.codex/config.toml    (승인 정책, [hooks]에 session-start.sh 등록)
├─ install.sh                          (--host claude|codex|agy: 컴퓨터 설치 / --project [--local]: repo 적용)
├─ .githooks/pre-commit                (커밋되는 SKILL.md를 check-skill.py로 검사)
├─ .github/workflows/skill-eval.yml    (skill eval: PR은 바뀐 skill, 매주는 모든 skill, 결과 보고만)
├─ .github/workflows/os-smoke.yml      (Windows(Git Bash)·macOS에서 install.sh·훅·git 훅 확인, 수동 실행 때 Claude Code 실제 실행)
├─ harness-evals/                      (하네스 평가 케이스, 선택)
├─ HARNESS_CHANGELOG.md                (하네스를 써 본 뒤의 수정 기록, 4-3)
├─ .gitattributes                      (*.sh, core/git-hooks/*, .githooks/* 는 LF 줄바꿈 고정)
├─ .gitignore                          (core/skills/*-workspace/, .state/)
└─ .state/                             (git에 넣지 않음: last-audit 점검 날짜·모델, last-model, audit-notified)

각 프로젝트 repo: install.sh --project (git에 커밋)
├─ AGENTS.md                           (명령어, 하지 말 것, 주의할 점)
├─ CLAUDE.md                           (한 줄: @AGENTS.md)
├─ .claude/settings.json               (이 repo의 deny 규칙, 조건부 포매터 훅, 조건부 Stop 훅)
├─ .claude/rules/*.md                  (이 repo의 언어·폴더별 규칙, Claude Code 전용)
├─ .claude/skills/run-<이름>/           (필요할 때만: /run-skill-generator가 만든 앱 실행 방법)
├─ .claude/skills/steward/SKILL.md     (필요할 때만: /ship watch 지시)
├─ .githooks/commit-msg                (plan 동기화 알림, 기본 observe 모드)
├─ .gitattributes                      (.githooks/* 는 LF 줄바꿈 고정)
├─ .gitignore                          (.claude/worktrees/, CLAUDE.local.md, .claude/settings.local.json)
├─ .worktreeinclude                    (CLAUDE.local.md)
├─ .sstack                             (sstack 적용 표시. work-docs.sh는 이 파일로 repo 모드를 판단)
├─ intent/<작업 이름>.md                (무엇을·왜·어떤 제약으로)
├─ spec/<작업 이름>.md                  (요구, 범위 밖, 완료 기준, 검증 방법)
├─ plan/<작업 이름>.md                  (바뀌는 파일, 작업 순서 체크박스, 테스트, 결정·메모)
└─ CLAUDE.local.md                     (개인 메모)

각 프로젝트 repo: install.sh --project --local (커밋 없음)
├─ .git/info/exclude                   (.claude/worktrees/ 를 이 컴퓨터에서만 무시)
└─ ~/.sstack/projects/<repo 키>/       (repo 밖 작업 문서 폴더: intent/, spec/, plan/)

⇢ symlink   → 복사
```

- **작업 이름 규칙:** 현재 브랜치 이름에서 `worktree-` 접두사를 떼고 `/`를 `-`로 바꾼 것이다. 예: `claude -w login`이 만드는 브랜치 `worktree-login` → `login`, 브랜치 `feat/login` → `feat-login`. 공통 지침, skill, 훅 스크립트, git 훅이 모두 이 규칙을 쓴다.
- **끝난 작업 문서:** 따로 옮기지 않는다. 같은 작업 이름을 다시 쓰면 `spec`이 기존 파일을 덮어쓰지 않고 알린다. 처음 설계는 merge 뒤 `archive/`로 옮겼으나 출처가 한 곳(R6, 명령이 자동으로 옮김)뿐이고 수동 단계라 뺐다(사용자 결정 2026-12-02).
- **설치:** `install.sh --host <도구>`가 핵심층을 그 도구의 위치로 symlink하고 연결층 설정 파일을 복사한다. 하네스 저장소 하나에서 설치 대상만 고르는 방식은 공개 저장소에서 공통이다. (R1, R2, R4, R10, R13)
  - `--host claude`: AGENTS.md → `~/.claude/CLAUDE.md`, skill 폴더 → `~/.claude/skills/`, rules, 훅 스크립트, `settings.json` 복사.
  - `--host codex`: AGENTS.md → `~/.codex/AGENTS.md`, skill 폴더 → `~/.agents/skills/`, `config.toml` 복사. (O5, O7)
  - `--host agy`: AGENTS.md → `~/.gemini/AGENTS.md`, skill 폴더 → `~/.gemini/config/skills/`. 훅 연결은 만들지 않는다(3-4). (AG)
  - 하네스 저장소 자체에는 `git config core.hooksPath .githooks`를 설정한다.
  - 설치 위치에 링크가 아닌 파일·폴더가 이미 있으면 `~/.agent-harness-backup/<시각>/` 아래로 옮긴 뒤 연결한다. skill 폴더 안에 백업을 두면 그 백업도 skill로 로드될 수 있다. (D3)
  - 고정 위치에 clone한 뒤 설치 스크립트에 `--host`로 도구를 고르는 방식은 gstack과 같다(`git clone ... ~/gstack && ./setup --host <도구>`). (R10)
  - skill·훅·공통 지침은 `~/agent-harness/core/scripts`를 고정 경로로 부른다. 다른 곳에 clone하면 skill 링크는 실제 경로로 걸려 동작하지만 스크립트를 못 찾는다(sstack-test 테스트, 2026-12-02). 그래서 `~/agent-harness`가 없으면 설치 스크립트가 이 하네스로 링크하고, 다른 곳을 가리키면 알린다. 고정 위치에 링크를 만들고 다른 checkout은 건드리지 않는 방식은 gstack `setup`과 같다(R10). 공개 저장소 선례는 이 한 곳뿐이고, 주된 근거는 README의 설치 위치와 테스트 실패다(사용자 결정 2026-12-02).
- **repo 적용:** `install.sh`를 repo 안에서 `--project`로 실행한다. 같은 스크립트가 사용자 폴더 설치와 repo 설치를 옵션으로 나누는 방식은 ECC(`install.sh --target`)와 gstack(`./setup --team`)이 쓴다. (R9, R10) 이미 있는 파일은 덮어쓰지 않고, 다시 실행해도 결과가 같다.
  - `--project`: 그 repo를 나만 쓰거나 팀이 하네스 사용에 합의한 repo. 작업 문서와 repo 파일을 커밋한다. 산출물을 버전 관리에 커밋하는 것은 플레이북 방식이다. (S1, S2) 공유 설정 파일(`.claude/settings.json`, `CLAUDE.md`)은 커밋하면 팀원에게 간다. (D2, D4)
  - `--project --local`: 여러 사람이 쓰는데 팀이 하네스 사용에 합의하지 않은 repo(사용자 결정 2026-12-02, 옵션 이름 포함). repo에 아무것도 커밋하지 않는다. 공식 문서는 팀과 공유하는 파일과 나만 쓰는 파일을 나누고, 나만 쓰는 설정은 사용자 폴더나 git에 올리지 않는 파일에 두라고 한다. (D2, D4) 한 사용자의 무시 패턴은 `.git/info/exclude`에 둔다. (G9) 플레이북은 팀이 함께 쓰는 경우만 다루고 이 경우는 다루지 않는다.
  - `--local`의 작업 문서는 repo 밖 `~/.sstack/projects/<repo 키>/`에 둔다. repo 안에 두고 git에서 빼면 worktree를 정리할 때 함께 지워질 수 있고 새 worktree에는 없다(D15). repo마다 사용자 폴더에 두고 모든 worktree가 공유하는 구조는 Claude Code auto memory(`~/.claude/projects/<project>/`)와 gstack(`~/.gstack/projects/<slug>/`)이 쓴다. (D2, R10) repo 키는 origin URL(없으면 공유 `.git` 폴더 경로)로 만든다. 작업 문서를 커밋하지 않으므로 플레이북의 "커밋 기록이 승인 기록" 구조는 없다(근거 없음, 사용자 결정).
  - `--local`은 commit-msg 훅을 쓰지 않는다. `--project`도 husky·pre-commit·lefthook이나 다른 `core.hooksPath`가 있으면 commit-msg 훅을 건너뛴다. 이 도구들이 `core.hooksPath`를 직접 쓰거나 설정돼 있으면 설치를 거부하기 때문이다. (R18) plan 대조는 `check-spec`이 한다.
  - `--local`은 `CLAUDE.local.md`와 `.claude/settings.local.json`을 만들지 않는다. `CLAUDE.local.md`가 있으면 Claude Code가 팀의 AGENTS.md를 직접 읽지 않고, gitignore된 파일은 만든 worktree에만 있다. (D2)
  - `--host claude`는 `~/.sstack`을 `permissions.additionalDirectories`에 이 컴퓨터의 절대 경로로 넣는다. 작업 폴더 밖 파일 접근을 허용하는 공식 설정이고, 샌드박스 명령의 쓰기 허용에도 들어간다. (D4, D12) Codex 샌드박스에서 `~/.sstack`에 쓰는 설정은 넣지 않았다(로컬 문서로 확인 못 함).
- **symlink로 연결하는 이유:** 사용 중에 고친 내용이 곧바로 `~/agent-harness`의 변경이 되므로, 그 저장소에서 commit·push만 하면 개선이 하네스 저장소에 남는다.
  - Claude Code와 Codex는 skill 폴더 하나하나를 symlink로 둘 수 있다. `~/.claude/skills` 폴더 자체를 symlink로 둘 수 있는지는 공식 문서에 없으므로 skill 폴더 단위로 연결한다. (D3, O5) `.claude/rules/`는 symlink를 공식 지원한다. (D2)
  - Claude Code의 Edit·Write는 symlink를 통해 쓰지 않고 대상 파일을 고치라고 안내한다. 그래서 하네스 수정은 `~/agent-harness`에서 연 세션에서 한다(4-3). (D2)
- **복사하는 것:** `settings.json`, `config.toml`, 각 repo의 `.githooks/commit-msg`. Claude Code는 `/config`, `/model`로 바꾼 값을 설정 파일에 직접 쓴다. (D4) symlink로 두면 개인 설정 변경이 하네스 저장소에 섞이므로, 저장소에는 기준본을 두고 바꿀 때 기준본을 고친 뒤 다시 복사한다. 다시 복사하기 전에 `diff`로 Claude Code가 써 둔 값을 확인한다.
- **어디에 반영할지:** 어느 프로젝트에서나 쓸 개선은 하네스 저장소에, 그 프로젝트에서만 맞는 내용(테스트 명령, repo의 deny 규칙)은 프로젝트 저장소에 커밋한다.
- **plugin으로 만들지 않는다.** 공식 문서는 여러 repo에 같은 설정이 필요하면 plugin을 권한다(D5). 하지만 개인 범위(`~/.claude/skills`, `~/.claude/rules`, `~/.claude/settings.json`)에 두면 plugin 없이도 모든 repo에 적용되고(D6), 혼자 쓰는 이 구성은 개인 범위와 symlink로 충분하다. 또 plugin manifest에는 권한·샌드박스·`env`·`autoCompactWindow`·`worktree` 같은 사용자 설정을 담는 필드가 없어, 이 설정들은 plugin으로 배포할 수 없다. (D25)
- **지원 OS:** macOS, Linux, Windows(WSL2 포함). macOS와 Windows를 모두 쓰고, Windows는 native(Git Bash)를 기준으로 한다(사용자 결정 2026-12-01). native Windows에는 샌드박스와 `/ship` watch가 없으므로, Windows에서는 deny 규칙과 auto 모드로 막고 `/ship`은 PR 열기와 리뷰까지만 쓴다. (D12, D16)
  - 훅 스크립트는 bash로 쓰고 입력 JSON을 `jq`로 읽는다. 모든 OS에 `git`과 `jq`가 필요하다. Git for Windows에는 `jq`가 들어 있지 않아 따로 설치한다(`winget install jqlang.jq` 등). (G6) skill 검사와 skill-creator 평가에는 Python과 PyYAML이 필요하다. Windows의 공식 권장 Python 명령은 `python`이고 `python3`는 권장하지 않으므로, `install.sh`와 pre-commit은 `python3`, `python` 순서로 `import yaml`이 실제로 되는 명령을 고른다. (G4)
  - 훅은 `args` 없는 shell form으로 `bash "$HOME/.claude/hooks/session-start.sh"`처럼 등록한다. shell form만 `$HOME` 같은 변수를 펼치고, Windows에서는 Git Bash가 실행한다(없으면 PowerShell). `bash`로 부르면 실행 권한 문제도 피한다. (D7)
  - 그래서 Windows에는 Git for Windows를 설치하고 같은 bash 스크립트를 쓴다. git 훅도 Git for Windows가 실행한다.
  - 샌드박스는 macOS, Linux, WSL2에서만 동작한다. Linux와 WSL2에는 `bubblewrap`과 `socat`이 필요하다. (D12)
  - 훅 스크립트와 git 훅은 LF 줄바꿈으로 고정하고(`.gitattributes`에 `*.sh text eol=lf` 등) 실행 권한을 준다(`chmod +x`, 저장소에는 `git update-index --chmod=+x`). Windows에서 CRLF로 바뀌면 bash 스크립트가 오류로 끝나고, `PreCompact` 훅이 종료 코드 2로 끝나면 compaction이 막힌다. 실행 권한이 없는 git 훅은 실행되지 않는다. (D7)
  - Windows에서 Git Bash의 `ln -s`는 링크 대신 복사를 만든다. `install.sh`는 Windows에서 `cmd`의 `mklink /d <링크> <대상 폴더>`(파일은 `/d` 없이)를 부른다. 관리자 권한, "Create symbolic links" 권한, 개발자 모드 중 하나가 필요하다. (G2, D2) 개발자 모드는 설정 > 시스템 > 고급 > For developers에서 켜고, 켤 때 관리자 권한이 필요하다. (G7) `install.sh`는 아무것도 건드리기 전에 임시 폴더에서 `mklink`를 한 번 시도해, 권한이 없으면 기존 파일을 옮기기 전에 멈춘다. Git Bash는 `/d`처럼 경로로 보이는 인자를 Windows 경로로 바꿀 수 있으므로 `MSYS2_ARG_CONV_EXCL='*'`로 변환을 끄고 부른다. (G5)
  - Windows·macOS 동작은 `.github/workflows/os-smoke.yml`이 GitHub Actions runner에서 확인한다. Windows runner에서 `shell: bash`는 Git for Windows의 bash다. (G3) push할 때마다 스크립트를 Claude Code 없이 직접 실행하고, 수동 실행 때는 `CLAUDE_CODE_OAUTH_TOKEN`으로 Claude Code를 실제로 실행해 훅 호출·`if` 조건·compaction 훅을 확인한다. (D9) 개발자 모드가 꺼진 컴퓨터의 symlink 권한과 대화형 세션에서만 나오는 것(plan 승인 메뉴)은 확인하지 못한다.
  - Windows의 `jq.exe`는 출력 줄바꿈을 CRLF로 낼 수 있어 훅이 jq 결과에서 `\r`을 지운다. (G6) Windows Python은 파이프를 시스템 코드 페이지로 다루므로 `check-skill.py`는 표준 입출력을 UTF-8로 맞춘다. (G4)
  - 훅 스크립트는 프로세스를 적게 띄운다. Git Bash에서는 프로세스 생성이 느려, 훅 한 번에 프로세스를 약 130개 띄우던 공개 저장소의 훅이 7~12초 걸려 그 저장소가 둔 10초 timeout을 넘긴 일이 있었다. 공식 command 훅 기본 timeout은 600초다. (R5, D7)

---

## 3. 구성 요소

### 3-1. 지침 파일
- **AGENTS.md를 원본으로 두고 CLAUDE.md는 `@AGENTS.md` 한 줄만 둔다.** 세 도구가 같은 지침을 읽게 하려는 것이다.
  - Claude Code는 루트에 CLAUDE.md가 있으면 AGENTS.md를 직접 읽지 않으므로 `@AGENTS.md`로 가져온다. CLAUDE.md는 `@`로 가져온 파일을 함께 펼쳐 읽는다. (D2)
  - Codex는 프로젝트 루트에서 시작 폴더까지의 AGENTS.md만 읽고, 합쳐서 32 KiB까지 읽는다. (O7)
  - Antigravity는 작업 폴더와 그 위 폴더(repo 루트까지)의 AGENTS.md를 읽고, 그 아래 폴더는 읽지 않는다. (AG)
  - 그래서 모든 작업에 필요한 규칙은 루트 AGENTS.md에 두고, 특정 언어·폴더 규칙은 Claude Code의 `paths:` rules에 둔다.
  - Claude Code는 compaction 뒤 루트 CLAUDE.md(`@AGENTS.md` 포함)를 디스크에서 다시 넣는다. (D22) Codex와 Antigravity의 compaction 뒤 동작은 로컬 문서로 확인하지 못했다.
- **넣을 것:** 정확한 빌드·테스트·린트 명령, 코드에서 알 수 없는 주의할 점, 건드리면 안 되는 곳, 두 번 이상 지적한 것. (D1, D2, T1, T7) 로컬 `/code-review`는 REVIEW.md가 아니라 CLAUDE.md를 읽으므로, 반복되는 리뷰 지적도 AGENTS.md에 한 줄로 적는다. (A9)
- **뺄 것:** 아키텍처·폴더 구조 설명, 에이전트가 코드에서 스스로 알아낼 수 있는 것, IMPORTANT·대문자 강조, "단계별로 생각하라" 같은 예전 모델용 지시, 서브에이전트에 위임하라는 지시. 현재 모델은 코드를 읽어 구조와 관례를 잘 찾고, 필요하면 스스로 위임한다. (D1, B11, T1, T3)
- **길이:** 파일 하나당 200줄 미만. 길수록 컨텍스트를 더 쓰고 지침을 덜 따른다. (D2)
- **쓰는 방식:**
  - 범위를 제한하는 "하지 말 것" 규칙은 도움이 됐고, 일반적인 모범 사례·스타일 지시는 오히려 해가 됐다. (B1)
  - "만약 ~하면 ~하라" 같은 조건문은 직접 지시문보다 덜 지켜졌다. (L2)
  - 한 작업에만 해당하는 목록은 다음 작업에 도움이 되지 않았다. (P4)
- **나누는 기준:**
  - 모든 작업에 필요한 것은 AGENTS.md에 둔다.
  - 특정 언어나 파일에만 필요한 것은 `paths:`를 지정한 Claude Code rules에 둔다.
  - 가끔 필요한 절차는 skill로 둔다.
  - 개인 규칙 중 모든 프로젝트에 해당하는 것은 `core/AGENTS.md`에, 한 프로젝트에만 해당하는 것은 그 repo의 `CLAUDE.local.md`에 둔다. `CLAUDE.local.md`는 gitignore된 파일이라 새 worktree에 복사되도록 `.worktreeinclude`에 적는다. (D2, D15)
- **작업 문서 규칙:** 공통 지침(`core/AGENTS.md` → `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`)에 적는다. `--project`와 `--local` 두 방식에서 같은 문장을 쓰기 위해서다. Codex에는 커밋하지 않는 repo별 개인 지침 파일이 없어서(O7) `--local` repo의 규칙은 사용자 지침에만 둘 수 있다.
  - 작업 문서 폴더는 `core/scripts/work-docs.sh`가 정한다: repo 루트에 적용 표시 파일 `.sstack`이 있으면 repo 루트, 아니면 `~/.sstack/projects/<repo 키>/`(그 폴더에 `intent/`가 있을 때). 도구 이름이 들어간 전용 표시로 적용 여부를 판단하는 방식은 Spec Kit(`.specify/`를 위로 올라가며 찾음)과 OpenSpec(`openspec/` 폴더에 계획 구조나 설정이 있어야 인정)이 쓴다. `intent/` 같은 흔한 폴더 이름으로 판단하는 사례는 찾지 못했다. (R19, R6) 둘 다 없으면 sstack을 적용하지 않은 repo라 규칙을 쓰지 않는다. 훅, skill, `install.sh`가 같은 스크립트를 쓴다.
  - 작업 문서 폴더가 repo 루트면 커밋하고, repo 밖이면 저장만 한다.
  - plan 형식(네 섹션, 백틱 경로, 항목마다 테스트와 바뀌는 파일), 항목을 다 끝내고 테스트를 다시 돌린 뒤 체크, plan과 달라지면 plan 고치기, 승인된 plan을 `plan/<작업 이름>.md`로 저장.
  - plan 저장 규칙은 3-2의 plan 승인 방식 때문에 둔다. 승인과 함께 컨텍스트를 비우면 구현 세션에 시작 문장을 줄 수 없고, 새 컨텍스트도 사용자 지침은 읽는다.
  - 항목마다 서브에이전트에 맡기라는 지시는 넣지 않는다(3-6).
- **멈춤 규칙:** 공통 지침(`core/AGENTS.md`)에 "같은 검사를 세 번 고쳐도 실패하면 더 고치지 않고 멈춘 뒤, 실패한 명령과 에러 원문, 시도한 방법을 사용자에게 보고한다"를 적는다. Claude Code 팀도 같은 검사가 세 번 고쳐도 실패하면 멈추고 사람을 부르며, 팀의 다른 글 두 편도 같은 3회 상한을 쓴다. (A1, A2, A9. 모두 Claude Code 팀 블로그라 서로 독립된 출처로 보기는 어렵다. 유지는 사용자 결정 2026-12-02)

### 3-2. 의도·spec·plan 파일
- **산출물 연쇄:** Anthropic의 AI-native SDLC 플레이북을 따른다. 각 단계가 산출물을 커밋하고 다음 단계가 그것을 읽는다. 승인된 intent가 설계를, 승인된 spec이 plan mode를 시작시킨다. (S1)
- **언제 만드나:** 여러 파일에 걸치거나 요구가 불분명한 작업에서만 만든다. 작은 수정은 문서 없이 바로 진행한다. 대부분의 경우 새 세션의 첫 평범한 프롬프트만으로도 Claude가 올바르게 동작한다. (D1)
- **누가 만드나:** 하네스가 제안하고, 에이전트가 인터뷰한 뒤 초안을 쓰고, 사용자가 검토·승인한 뒤 커밋한다. (S1, D1)
  - 템플릿을 주고 에이전트에게 지침 파일을 생성하게 하자 구조는 82.8%까지 갖췄지만, 개발자 의도를 온전히 담은 항목은 19.4%뿐이었다. (L1)
- **파일 위치와 이름:** 작업 문서 폴더(repo 루트 또는 `~/.sstack/projects/<repo 키>/`, 2장)의 `intent/`, `spec/`, `plan/` 폴더에 작업 이름(2장)으로 둔다. 제품이 하나면 repo의 `intent/` 폴더가 가장 간단하다고 플레이북도 권한다. (S2) 플레이북은 spec을 intent 옆에 커밋하라고만 하고 `spec/`·`plan/` 폴더 이름은 정하지 않는다. 폴더를 나눈 것은 근거 없는 구성 선택이다. 작업 이름을 브랜치에서 계산하는 이유는 훅이 지금 작업의 문서를 찾기 위해서다. 브랜치 이름과 작업 폴더 이름을 맞추는 방식은 공개 저장소에서도 쓴다. (R6, R11)
- **순서:** 작업용 브랜치를 먼저 만들고 그 브랜치에서 문서를 쓴다. 동시에 여러 작업을 할 때만 `claude -w <이름>`으로 worktree를 나눈다. 공식 문서는 따로 진행하는 작업이 동시에 있을 때 작업마다 checkout을 두라고 한다. (D1, D15) 처음 설계는 모든 작업을 worktree에서 시작하고 `worktree.baseRef: "head"`를 전역에 두었으나, 출처보다 강하고 매번 main을 최신으로 맞추는 수동 단계가 생겨 뺐다(사용자 결정 2026-12-02).
- **intent.md:** 무엇을 원하는지, 왜 원하는지, 어떤 제약이 있는지를 짧게 적는다. 문제, 제안하는 결과, 영향받는 사용자·시스템, 제약, 미해결 질문을 다룬다. (S1, S2)
- **spec.md:** 요구, 범위 밖인 것, 완료 기준, 검증 방법을 반드시 넣는다. intent와 내용이 다르면 승인된 spec을 따른다.
  - 명시된 결함은 91.5% 고쳤지만, 명시되지 않은 결함은 최대 약 36%만 스스로 예상했다. (P8)
- **plan.md:** plan mode에서 spec을 주고 만든다. 바뀌는 파일, 작업 순서, 이를 증명할 테스트를 적고, 승인되면 커밋한다. 승인된 plan 없이는 구현하지 않는다. (S1)
  - **승인과 구현 시작:** `~/.claude/settings.json`에 `"showClearContextOnPlanAccept": true`를 적고, plan을 승인할 때 "Yes, clear context and …"를 고른다. 이 선택은 plan을 승인하고 대화 컨텍스트를 비운 뒤 plan만으로 구현을 시작한다. 공식 문서는 planning이 컨텍스트를 많이 쓰기 때문에 이 선택지를 둔다고 한다. (D4) plan 승인 뒤 fresh 컨텍스트로 구현하는 방식은 공개 저장소(R9: 저장한 plan을 새 세션에서 실행, R12: plan 파일 저장 뒤 실행)와 공식 best practices(D1: 문서가 생기면 새 세션에서 구현)에도 있다.
  - **plan 파일 저장:** plan mode는 plan을 `~/.claude/plans`에 쓰고, plan mode 안에서는 프로젝트 파일을 고치지 않는다. (D4, D10) 그래서 비워진 구현 세션이 첫 단계로 plan을 `plan/<작업 이름>.md`에 저장하고, repo에 있으면 커밋한다. 이 지시는 공통 지침의 작업 문서 규칙에 있다(3-1). `plansDirectory`는 폴더만 정하고 파일 이름은 정하지 않아 쓰지 않는다. (D4)
  - 섹션 제목과 항목 형식은 3-1의 작업 문서 규칙을 따른다. commit-msg 훅과 `check-spec`이 이 형식을 읽는다. plan mode도 사용자 지침을 읽으므로 처음부터 이 형식으로 쓴다.
  - **항목 크기:** 항목 하나는 자기 테스트로 확인할 수 있는 결과로 끝나는 가장 작은 단위다. 리뷰어가 한 항목은 거절하고 옆 항목은 승인할 수 있는 곳에서만 나누고, 설정·문서 같은 준비 단계는 그것이 필요한 항목에 합친다. (R12, R4, R13, T9) 크기 숫자 기준은 공식 문서·논문에 없다. 참고로 공개 저장소 한 곳은 바뀌는 파일이 5개 이상(L 크기)이면 나누라고 한다(R4). 사람은 승인할 때 항목마다 테스트가 있는지만 본다.
  - 체크되지 않은 첫 항목이 다음 할 일이다. 항목을 끝낼 때마다 체크하므로 진행 기록 파일을 따로 두지 않는다. (R6, R12)
  - plan을 구조화해 두고 결과를 대조하는 도구(Waypoint)를 쓰면 참가자가 더한 약속 31/33개가 지켜졌고, Claude Code 기본 plan mode에서는 11/18개였다. 저자는 여러 기능을 묶어 비교한 결과라는 한계를 적었다. 그래서 plan mode 자체의 근거가 아니라 "plan을 파일로 두고 결과를 대조한다"의 근거로만 쓴다. (P7)
- **plan과 구현을 맞추는 방법:** 플레이북 규칙("구현이 계획과 달라지면 같은 커밋에서 plan.md를 고친다")보다 강하게 두지 않는다. 규칙을 강하게 두면 에이전트가 원래 작업보다 검사를 통과하는 데 맞춰 움직이게 된다. 커밋마다 막는 대신 네 시점에 나눈다.
  1. **벗어날 때 기록:** 계획에서 벗어나면 그때 `## 결정·메모`에 무엇을 왜 바꿨는지 적는다. (S1, R12)
  2. **커밋할 때 알림:** commit-msg 훅이 계획에 없는 파일 변경을 경고하고 기록한다(observe 모드). 커밋은 막지 않는다. (3-4, A1)
  3. **끝날 때 대조:** `check-spec`이 plan의 파일 목록과 기본 브랜치 대비 전체 diff를 대조해, 결정·메모에 기록되지 않은 차이를 보고한다. 병렬 서브에이전트의 커밋과 merge 커밋은 commit-msg 훅이 검사하지 않으므로 여기서 걸러진다. 표본 작업 보고 435건 중 37%에 사실과 다른 주장이 있었다. (B6, R6)
  4. **마감할 때 승인:** PR 리뷰에서 사람이 그 보고와 diff를 함께 보고 승인한다. 플레이북의 PR 리뷰 항목에도 "변경이 spec.md·plan.md와 맞는가"가 있다. (S1)
- **파일을 기준으로 삼는 이유:**
  - compaction은 디스크에서 다시 읽을 수 있는 정보는 살리고, 대화로만 준 규칙은 잃었다. 작업 방식 지시와 범위 제외를 요구사항보다 약 6배 자주 잃었다. (P2)
  - 다시 볼 수 없는 정보는 잘리면 사라졌다. (B5)
  - 가벼운 상태 파일이 무거운 멀티 에이전트 하네스보다 토큰을 약 1/6만 쓰고도 더 나았다. (P6)
  - 컨텍스트를 새로 시작하는 것만으로는 이미 끝낸 부분이 다시 깨지는 일이 없어지지 않았고, 명시적인 상태 기록이 필요했다. (B4)
  - intent·spec·plan은 사람이 승인한 문서라 compaction 뒤에 다시 넣어도 안전하다. 에이전트 혼자 쓰고 아무도 승인하지 않는 진행 파일은 두지 않는다. (B6, S1)

### 3-3. skill (5개)

| skill | 하는 일 | 호출 | 근거 |
|---|---|---|---|
| `spec` | 질문으로 요구를 좁혀 intent·spec 초안(완료 기준·검증 방법 포함)을 쓴다. 파일 이름은 작업 이름 규칙으로 정한다. 사용자가 승인하면 커밋한다 | 자동 허용 | D1, S1, T1, T7, P7 |
| `check-spec` | ① spec의 완료 기준을 하나씩 확인한다. 테스트·명령은 직접 실행하고, 앱 동작 확인이 필요한 항목은 앱을 실행해 확인한다(Claude Code: `/verify`). ② plan의 `## 바뀌는 파일`·`## 테스트`와 기본 브랜치 대비 diff를 대조해, `## 결정·메모`에 기록되지 않은 차이를 보고한다. ③ 실행한 명령과 결과를 근거로 붙인다. ④ 정확성에 영향을 주는 차이만 보고하고 스타일은 다루지 않는다. ⑤ 완료 기준을 모두 통과하면 사용자에게 `retro` 실행을 권한다 | 자동 허용 | D1, D3, A1, S1, R6, B6, P8 |
| `handoff` | plan.md의 `## 결정·메모`에 다음 세션에 넘길 내용을 남긴다 | 수동 | D1, S1, P2, A6 |
| `retro` | 끝난 세션을 보고 하네스 수정안을 제안한다. 적용은 사람이 승인. 기본 제공 `/insights`(최근 세션 분석 보고서, D26)와 겹치는지는 아직 비교하지 않았다. 첫 사용 확인(6장 6단계) 때 함께 써 보고 겹치면 뺀다 | 수동 | R10, P4, E2 |
| `consult` | 다른 에이전트 CLI(`codex exec`, `agy -p`)를 헤드리스로 불러 intent·spec·plan 경로와 질문을 넘기고 결과를 보고한다. 기본 흐름에 넣지 않고 사용자가 이름으로 부를 때만 쓴다 | 수동 | R10, R11, O8 |

- **`check-spec`의 판단은 작업 대화를 보지 않은 새 컨텍스트에서 한다.** 공식 문서도 spec 대조 리뷰를 서브에이전트에 맡기고 스타일은 건너뛰라고 한다. 같은 에이전트의 자기 검토는 원래 작업의 성공률을 낮췄다. (D1, P8, A1) Claude Code에서는 `SKILL.md` frontmatter에 `context: fork`와 `background: false`를 적고(D3), 다른 도구에서는 새 세션에서 실행한다. `context: fork` skill은 기본이 백그라운드 실행이라 결과가 다음 턴에 오므로, PR 전에 결과를 받으려면 기다리게 한다. (D3)
- **`consult`를 기본 흐름에 넣지 않는 이유:** 같은 일을 다른 에이전트에 맡겨도 답이 나아지지 않고(D1), 리뷰어를 늘리면 버그 발견은 4.7% 늘고 비용은 5.55배가 됐다(B7). `codex exec`는 기본 read-only 샌드박스로 실행된다(O8). 리다이렉트나 `$(...)` 없이 부른다(3-5).
- `spec` skill 설명에는 "작업이 여러 파일에 걸치거나 요구가 불분명하면 intent·spec 작성을 먼저 제안한다"는 조건을 적는다. 강제가 아니라 제안이다. (D1, S1)
- **skill 본문은 도구 이름 없이 쓴다.** 특정 도구의 도구 이름·경로를 본문에 쓰면 다른 도구용 대응표나 문장 고치기가 필요해진다. 도구에만 있는 기능은 `check-spec` ①처럼 괄호 한 줄로만 적는다. (R13)
- **수동 전용 표시는 같은 폴더에 함께 둔다.** 세 도구가 같은 skill 폴더를 symlink로 읽기 때문이다. 공개 저장소도 같은 폴더에 함께 둔다. (R10, R13)
  - Claude Code: `SKILL.md`에 `disable-model-invocation: true`. (D3)
  - Codex: 같은 폴더 `agents/openai.yaml`에 `policy.allow_implicit_invocation: false`. Codex는 `disable-model-invocation`을 읽지 않는다. (O5, R13)
  - Antigravity: 수동 전용 설정이 문서에 없다. 설명에 "사용자가 이름으로 부를 때만 쓴다"를 적는다. (AG)
- **skill 설명:** "무엇을 하고 언제 쓰는지"를 앞에 쓴다. `description`과 `when_to_use`를 합쳐 1,536자를 넘으면 skill 목록에서 잘린다. (D3, O5) 중요한 지시는 `SKILL.md` 앞부분에 둔다. compaction 뒤에는 호출한 skill의 앞 5,000토큰만 다시 붙는다. (D3, D22)
- **skill 검사(`core/scripts/check-skill.py`):** 공식 skill-creator의 검증 스크립트는 skill을 패키징할 때만 실행되므로, eval을 돌리며 고치는 동안 분량 한도를 넘는 일이 생긴다. 그래서 같은 기준을 두 곳에서 검사한다. SKILL.md 자동 검증은 공개 저장소에서 공통이다. (R8, R9, R10, R5)
  - 실패: YAML 형식, `name`·`description` 존재, `name` 형식·64자, `compatibility` 500자(skill-creator `quick_validate.py`), `description`+`when_to_use` 1,536자(D3).
  - 경고: `SKILL.md` 500줄 이상(공식 권장), `description` 꺾쇠(공식 문서상 `&lt;` `&gt;`로 표시될 뿐), `description` 1,024자 초과(skill-creator 패키징 기준). 공식 문서보다 강하게 막지 않는다. (D3, 사용자 결정 2026-12-02)
  - skill-creator 검증의 허용 키 목록은 따르지 않는다. Claude Code 공식 필드(`disable-model-invocation`, `when_to_use`, `context`)를 막기 때문이다.
  - 실행 위치: 하네스 저장소의 git pre-commit(모든 도구), Claude Code `PostToolUse` 훅(3-4).
- **기본 제공 skill과 같은 이름을 쓰지 않는다.** 개인 skill이 기본 제공 skill과 이름이 같으면 기본 제공 skill을 대체한다. 그래서 spec 대조 skill은 `verify`가 아니라 `check-spec`으로 이름 짓는다. (D3) 예외는 기본 제공 기능이 직접 쓰는 공식 위치다: `/run-skill-generator`가 만드는 `.claude/skills/run-<이름>/`, `/verify`가 기록하는 `.claude/skills/verify/SKILL.md`, `/ship` watch가 읽는 `.claude/skills/steward/SKILL.md`. (D3, D16)
- skill은 적게, 이름과 설명이 서로 겹치지 않게 둔다. 비슷한 skill이 함께 깔려 있으면 약 5번에 1번은 엉뚱한 skill이 실행됐다. (L3) skill 모음을 통째로 설치하지 않는다. (L3, R9)
- skill 본문은 짧게 둔다. 컨텍스트 과부하로 생긴 성능 저하 46건 중 43건이 긴 skill 본문 때문이었다. (B3)
- 커밋·배포처럼 부작용이 있는 작업은 수동 전용으로 두어 사람이 부를 때만 실행되게 한다. (D3)
- 직접 만들기 전에 기본 제공 skill을 먼저 써 본다. (T1, D1)

### 3-4. 훅

| 훅 | 도구 | 위치 | 하는 일 | 근거 |
|---|---|---|---|---|
| `PostToolUse` (Edit·Write) 포매터 | Claude Code | repo `.claude/settings.json` | 수정한 파일에 포매터 실행. repo가 CI에서 포맷을 검사하고 몇 초 안에 끝날 때만 둔다 | D1 |
| `PostToolUse` (Edit·Write) skill 검사 | Claude Code | `~/.claude/settings.json` → `check-skill.py --hook` | 수정한 파일이 `SKILL.md`면 검사하고, 위반이 있으면 종료 코드 2와 stderr로 Claude에게 알림. 핸들러 두 개에 `if: "Edit(**/SKILL.md)"`, `if: "Write(**/SKILL.md)"`를 걸어 SKILL.md일 때만 프로세스를 띄움 | D3, D7, D14 |
| `Stop` | Claude Code | repo `.claude/settings.json` | 몇 초 안에 끝나는 검사(타입체크·린트)만 실행. 실패하면 종료 코드 2로 종료를 막음. 그런 검사가 있는 repo만 | D1, A1, T2 |
| `PreCompact` | Claude Code | `~/.claude/settings.json` → `pre-compact.sh` | 출력이 compaction 요약의 지시가 됨. 요약에 남길 항목을 지정 | D7, A7, A8, O3, P2, P3 |
| `SessionStart` (`compact`) | Claude Code, Codex | `~/.claude/settings.json`, `~/.codex/config.toml` `[hooks]` → `session-start.sh` | 지금 작업의 intent 전문과 spec·plan 경로, 최근 커밋을 다시 넣음 | D7, D14, O6, P2, P4 |
| `SessionStart` (`startup`) | Claude Code | `~/.claude/settings.json` → `session-start.sh` | 모델이 바뀌었거나 마지막 점검 뒤 30일이 지났으면 사용자에게 점검 시점을 알림. 기록할 때까지 1일 → 2일 → 7일 간격으로 다시 알림 (4장) | D7, R5 |
| git `commit-msg` | 모든 도구 | repo `.githooks/commit-msg` | plan이 있는 작업에서 계획에 없는 파일이 바뀌면 경고하고 기록함. 기본 observe 모드라 커밋은 막지 않음 | S1, A1, R5, R6 |
| git `pre-commit` | 모든 도구 | 하네스 저장소 `.githooks/pre-commit` | 커밋되는 `SKILL.md`를 `check-skill.py`로 검사하고, 실패하면 커밋을 막음 | D3, R8, R9, R10 |

- **강제 수단은 적게 유지한다.** 훅과 deny 규칙은 모두 가끔 잘못 발동하고, 누군가 관리해야 한다. 40개쯤 됐다면 대부분은 Claude가 스스로 판단할 수 있는 취향일 가능성이 크다. (D1) 공식 문서는 "편집 후 포매터 실행"을 Claude가 거의 항상 지킨다고 하고, "거의"로 부족한 것만 훅으로 옮기라고 한다. 그래서 포매터 훅은 조건부다. (D1)
- **Antigravity에는 훅을 연결하지 않는다.** Antigravity 문서에는 compaction 이벤트가 없어 재주입을 할 수 없고, 입력 필드 이름도 달라 같은 스크립트를 쓰려면 어댑터가 필요하다. 이 구성에서 Antigravity는 `consult`로 헤드리스 호출만 한다. (AG)
- **Codex 훅 연결:**
  - `~/.codex/config.toml`의 `[hooks]`에 `SessionStart`만 등록한다. `hooks.json`과 함께 쓰면 둘 다 로드하고 경고가 뜨므로 한 곳에만 둔다. 관리형이 아닌 훅은 `/hooks`에서 신뢰해야 실행되고, 훅을 고치면 다시 신뢰한다. (O6)
  - Codex는 모델에 보이는 훅 출력을 기본 약 2,500토큰에서 자르고, 넘는 내용은 파일에 저장한 뒤 경로와 미리보기를 넣는다. (O6) intent는 짧게 쓰는 문서라 이 한도를 조정하지 않는다.
  - Codex의 `PreCompact`는 stdout을 쓰지 않으므로 요약 지시 훅은 Codex에서 효과가 없다. (O6) Windows에서는 `commandWindows`로 실행 명령을 따로 적을 수 있다.
- **훅 스크립트는 입력 JSON의 `cwd`에서 git을 실행한다.** 훅의 실행 위치는 worktree를 따라가지 않고, 입력 JSON의 `cwd`만 Claude가 작업 중인 폴더를 따라간다. (D15)
- **훅 `if` 조건:** `if`는 권한 규칙 문법으로 쓰고 규칙 하나만 담는다. Edit과 Write를 모두 걸려면 핸들러를 둘로 나눈다. `if`가 맞지 않으면 스크립트를 띄우지 않아 프로세스 생성 비용을 피한다. 경로는 `**/SKILL.md`로 써서 Claude Code를 연 폴더 아래 어느 깊이의 SKILL.md든 잡는다. Claude Code CHANGELOG는 2.1.176에서 Read·Edit·Write 경로의 훅 `if`를 고쳤고, 2.1.214에서 깊이와 상관없이 맞추려면 `**/dir/**` 형태로 쓰라고 한다. 파일시스템 절대 경로(`//`) 형태는 훅 문서에 예시가 없어 쓰지 않는다. 그 폴더 밖에서 고친 SKILL.md는 하네스 저장소 `pre-commit`이 커밋 때 검사한다. (D7, D14, D11, R8)
- **점검 기록은 CR을 지우고 읽는다.** Windows 편집기가 CRLF로 저장하면 모델 이름 비교가 맞지 않아 점검을 기록해도 알림이 계속 뜬다.
- **오래 걸리는 테스트를 매번 강제하지 않는다.**
  - 과도한 필수 검증이 비용 증가의 가장 큰 원인이었다. (B3)
  - "마무리 전 lint 실행" 한 줄은 성공률은 그대로인데 시간을 88초에서 156초로 늘렸다. (P4)
  - 오래 걸리는 검증은 `check-spec`에서 마지막에 한 번 한다.
- **`Stop` 훅에 넣을 검사는 repo마다 정한다.** 턴이 끝날 때마다 실행되므로 몇 초 안에 끝나야 한다. 몇 초 안에 끝나지 않는 검사는 Stop 훅에 두지 않고 `check-spec`에서 한 번만 돌린다. (D1, B3, P4)
  - 검사가 실패하면 종료 코드 2로 끝나고 오류 내용을 stderr로 내보낸다. 종료 코드 2가 종료를 막고, stderr 내용이 Claude에게 끝낼 수 없는 이유로 전달된다. (D1) 도구 호출 없이 8번 연속으로 종료를 막으면 Claude Code가 다음 차단을 무시하고 턴을 끝낸다. (D1)
- **`PreCompact` 훅 (`pre-compact.sh`):**
  - 차단하지 않고 종료 코드 0으로 끝나면 stdout이 compaction 요약의 지시로 쓰인다. 수동 `/compact`와 자동 compaction 모두에서 실행된다. stdout은 10,000자 아래로 유지한다. (D7)
  - 요약에 남기게 할 항목(여러 출처가 공통으로 꼽는 것):
    1. 사용자 의도와 핵심 요구. 핵심 요구는 원문 인용 (A8, O3)
    2. 사용자가 교정한 내용과 금지 사항. 원문 그대로 (A8, O3, P2)
    3. 결정한 것과 그 이유 (A7, O3)
    4. 완료한 작업과 정확한 파일 경로·명령·값 (A8, P3)
    5. 미해결 버그, 실패한 접근, 에러 원문 (A7, A8)
    6. 진행 중이던 작업의 정확한 상태와 다음 단계 (D13, A8, O3)
  - 반복된 도구 출력과 원본 로그는 요약하지 않게 한다. (A7) 작업 문서 경로 문장은 그 문서가 실제로 있을 때만 출력한다. 공식 문서는 `additionalContext`를 명령조 시스템 지시가 아니라 사실 문장으로 쓰라고 한다. 명령조는 프롬프트 인젝션 방어에 걸릴 수 있다. (D7) PreCompact 출력은 요약 지시라 이 안내의 대상이 아니지만 같은 방식으로 쓴다(근거 없음). `SessionStart`의 점검 기록 안내(`additionalContext`)도 사실 문장으로 쓴다.
- **`SessionStart` (`compact`) 훅 (`session-start.sh`):**
  - 공식 훅 가이드는 compaction에서 세부 사항을 잃을 수 있으므로 `compact` matcher를 건 `SessionStart` 훅으로 핵심 컨텍스트를 다시 넣으라고 안내한다. 매 세션 넣을 내용은 훅이 아니라 CLAUDE.md로 넣는다. (D14) 그래서 문서 재주입은 `compact`에서만 한다.
  - 훅은 대화를 이해하지 못하므로 "직전 작업"을 스스로 판단할 수 없다. 작업 이름 규칙으로 문서를 찾는다. 포인터 파일 방식은 같은 폴더에서 세션이 여럿일 때 compaction 뒤 다른 작업의 plan으로 바뀌는 문제가 공개 저장소에서 보고됐다. (R5)
  - 넣는 것: intent·spec·plan 경로, spec의 `## 범위 밖`·`## 완료 기준`, intent 전문, `git log --oneline -5`. compaction에서 가장 많이 빠진 것은 범위 제외(36.8%)와 작업 방식 지시(35.9%)였으므로(P2) spec의 두 섹션을 먼저 넣고, 9,000자 안에 남으면 intent 전문을 넣는다. Claude Code 훅 출력은 10,000자를 넘으면 파일로 저장되고 경로와 미리보기만 들어가므로 머리말과 커밋 목록 몫을 뺀 9,000자를 기준으로 한다(기준값은 사용자 결정). 글자 수는 UTF-8 기준(`wc -m`)으로 센다. (D7)
  - 다음 경우에는 아무것도 출력하지 않는다: git 저장소가 아님, 작업 문서 폴더가 없음(`work-docs.sh`), detached HEAD, 기본 브랜치에서 맞는 intent가 없음. 기본 브랜치가 아닌데 맞는 파일이 없으면 한 줄만 출력한다.
  - plan mode의 plan은 compaction 뒤 Claude Code가 다시 넣는다. 그래서 출력 문장에 "plan mode 초안과 저장된 plan이 다르면 저장된 plan이 기준이다"를 적는다.
  - 아무 지침도 가리키지 않은 파일은 한 번도 쓰이지 않았다. (P4) 그래서 문서가 디스크에 있어도 위치를 알려 주는 단계가 필요하다.
- **git `commit-msg` 훅:**
  - Claude Code 팀은 새 커밋 게이트를 off, observe, enforce 세 모드로 두고 observe로 시작한다. enforce에서도 커밋 메시지에 이유를 적으면 통과하고, 한 세션에서 두 번 막히면 다음 커밋은 통과시켜 Claude가 멈추지 않게 한다. (A1) 이 구성도 같은 방식을 쓴다. 모드는 `git config harness.planSync off|observe|enforce`로 정하고, 기본은 observe다.
  - 플레이북은 plan과 구현의 동기화를 훅으로 강제하는 것을 "고려하라"고 한다. (S1) 공개 저장소 중 커밋마다 막는 곳은 없었다. (R6)
  - 훅은 기계적으로 알 수 있는 신호 하나만 본다. plan의 `## 바뀌는 파일`·`## 테스트`에 없는 파일이 커밋에 들어왔는데, 같은 커밋에서 plan의 `## 바뀌는 파일`이나 `## 결정·메모`가 바뀌지 않은 경우다. 체크박스만 바뀐 plan은 통과 조건이 아니다. 변경이 자기를 판정하는 검사를 고칠 수 있으면 그 검사는 깨진 것이라는 Claude Code 팀의 원칙에서 유추했다(추론, A1). 삭제한 파일도 포함한다.
  - 검사하지 않는 경우: plan 파일이 없는 브랜치, detached HEAD, merge·cherry-pick·revert 중인 커밋, 작업 문서(`intent/`·`spec/`·`plan/`)만 바뀐 커밋, lock 파일. (R5)
  - 경고 메시지는 `git commit` 명령의 출력으로 에이전트에게도 보인다. 그래서 막지 않아도 에이전트가 plan을 고칠 수 있다.
  - enforce에서는 메시지에 `plan-unchanged: <이유>` 줄이 있으면 통과한다. git 훅은 한 세션을 알 수 없으므로 "연속 두 번 막히면 세 번째는 통과"로 바꿔 적용한다. enforce를 켠 repo에서는 `/ship` 전에 직접 커밋한다. `/ship`의 첫 커밋에도 git 훅이 돌기 때문이다. (D16)
  - git 훅으로 두면 Claude Code, Codex, 사람 모두에게 같은 검사가 걸린다. clone한 뒤 `git config core.hooksPath .githooks`로 연결한다. husky나 pre-commit 프레임워크를 이미 쓰는 repo에서는 그 프레임워크에 같은 스크립트를 등록한다.
  - 파일 목록 밖의 계획 변경(접근 방식, 순서, 결정)은 훅이 잡지 못한다. 그 부분은 `check-spec`과 PR 리뷰에서 확인한다.
- **넣지 않는 훅:** 사용자 메시지를 기록하는 `UserPromptSubmit` 훅(사용자 결정). 대화 중 바뀐 결정은 plan.md에 들어간다. repo 설정의 Bash용 `PreToolUse`·`PermissionRequest` 훅. 있으면 `/ship` watch가 시작되지 않는다. (D16)

**스크립트** (임시 저장소에서 아래 경우를 실행해 확인했다. 원본: 하네스 저장소 `core/`)
- `commit-msg`: 새 plan 통과, 목록 안 파일·`## 테스트` 파일·폴더 항목·lock 파일 통과, 목록 밖 한글 파일 observe 경고, 체크박스만 바뀐 plan과 목록 밖 파일은 경고, `## 바뀌는 파일`·`## 결정·메모`를 고치면 통과, enforce 차단, 이유 적으면 통과, 연속 두 번 차단 뒤 통과, 목록 안 파일 삭제 통과, merge 커밋 통과, detached HEAD 통과, 모드 미설정 시 observe, worktree를 지워도 기록이 남음
- `session-start.sh`: 하위 폴더에서 시작해도 문서를 찾음, git 저장소가 아니면 출력 없음, 기본 브랜치에서 출력 없음, `worktree-feat/login` → `feat-login`, startup 알림 간격 1일 → 2일 → 7일, 첫 실행은 알림 없이 기준 기록, `audit-done.sh`로 기록하면 멈추고 30일 뒤 다시 시작, 새 모델이면 처음부터, CRLF로 저장된 점검 기록에서도 모델 비교가 맞음, 점검 시점이면 compact·clear 때 에이전트에게 기록 방법을 넣음, 한글 5,000자 intent는 전문·9,500자는 경로만 compaction 재주입: spec의 범위 밖·완료 기준(CRLF 포함)을 intent보다 먼저 넣음, `--local` repo는 `~/.sstack/projects/<repo 키>/`에서 찾아 절대 경로로 보여 줌, 하네스를 적용하지 않은 repo는 출력 없음. 점검 알림: 기록 파일이 없을 때만 알림 없이 기준을 적고, 모델 없이 시작한 뒤에도 30일 기준이 동작함.
- `install.sh`: 세 도구 설치, 다시 실행해도 백업이 생기지 않음, 기존 실제 폴더는 `~/.agent-harness-backup/`으로 백업, `--host` 값이 없으면 사용법을 출력하고 끝남 `--project`: repo 파일 생성, 다시 실행해도 바뀌는 것 없음, husky가 `core.hooksPath`를 쓰는 repo에서 commit-msg 훅 건너뜀. `--project --local`: repo에 만든 파일 없음, `.git/info/exclude`만 추가, 이미 `intent/`가 있는 repo에서는 멈춤. `work-docs.sh`: SSH·HTTPS origin이 같은 폴더, worktree가 같은 폴더.
- `run-skill-eval.sh`: 가짜 `claude`로 다섯 skill의 scaffold·with/without 실행·`summary.md` 생성 확인
- `pre-compact.sh`: 문서가 있을 때만 경로 문장 출력
- `check-skill.py`: 올바른 skill 통과, 이름 형식·1,536자 초과 실패, 500줄 이상·꺾쇠 경고만, `--hook`에서 SKILL.md가 아니면 조용히 통과, 위반이면 종료 코드 2. `pre-commit`: 올바른 skill 커밋 통과, 위반 skill 커밋 차단

```bash
#!/usr/bin/env bash
# core/hooks/session-start.sh — SessionStart (Claude Code matcher: startup|compact|clear, Codex: compact)
# compact: 지금 작업의 문서 경로, spec의 범위 밖·완료 기준, intent 전문, 최근 커밋을 다시 넣는다
# startup: 하네스 점검 시점을 사용자에게 알린다(다시 알리는 간격 1일 → 2일 → 7일)
# 점검 시점이면 startup·compact·clear 때 에이전트에게 점검 완료 기록 방법을 한 줄 넣는다
input=$(cat)
field() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null | tr -d '\r'; }   # Windows jq.exe는 줄바꿈을 CRLF로 낼 수 있다
src=$(field .source); cwd=$(field .cwd); [ -n "$cwd" ] || cwd=$PWD

# 점검 상태: ~/agent-harness/.state/ (git에 넣지 않음, 컴퓨터마다 다름). 샌드박스 안의 audit-done.sh가 쓸 수 있게 이 폴더만 allowWrite에 둔다.
S="$HOME/agent-harness/.state"; audit="$S/last-audit"; stamp="$S/audit-notified"; seen="$S/last-model"
today=${HARNESS_TODAY:-$(date +%F)}                                         # HARNESS_TODAY는 테스트용
dsec() { date -d "$1" +%s 2>/dev/null || date -j -f %F "$1" +%s 2>/dev/null; }
due=""; mkey=""
check_due() {   # $1 = 지금 모델(없으면 빈 값). 점검 시점이면 due에 이유를 적는다
  [ -f "$audit" ] || return
  local last models now ts days
  last=$(head -n1 "$audit" | tr -d '\r'); models=$(tail -n +2 "$audit" | tr -d '\r' | grep .)
  if [ -n "$1" ] && [ -n "$models" ] && ! printf '%s\n' "$models" | grep -qxF "$1"; then
    due="모델이 $(printf '%s\n' "$models" | tail -n1) → $1 로 바뀌었다. 예전 모델에 맞춘 지침·skill이 맞지 않을 수 있다"; mkey=$1
  fi
  now=$(dsec "$today") || return
  if ts=$(dsec "$last"); then
    days=$(( (now - ts) / 86400 ))
    [ "$days" -ge 30 ] && due="${due:+$due. }마지막 하네스 점검 뒤 ${days}일이 지났다"
  else due="${due:+$due. }점검 기록의 날짜를 읽지 못했다"; fi
}
agent_note() { echo "하네스 점검 시점이다: $due. 사용자가 하네스 점검을 마쳤다고 할 때 쓰는 기록 명령은 bash ~/agent-harness/core/scripts/audit-done.sh 이다."; }   # additionalContext는 명령이 아니라 사실 문장으로 쓴다(D7)

if [ "$src" = compact ] || [ "$src" = clear ]; then
  # 모델은 Claude Code startup 때 적어 둔 값을 쓴다(Codex compact 입력의 모델과 섞지 않는다)
  check_due "$(tr -d '\r' 2>/dev/null < "$seen")"
  [ -n "$due" ] && agent_note
fi

if [ "$src" = compact ]; then
  root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0     # git 저장소가 아니면 조용히 끝냄
  base=$(bash "$HOME/agent-harness/core/scripts/work-docs.sh" "$root") || exit 0   # 작업 문서를 쓰지 않는 repo
  [ "$base" = "$root" ] && loc="" || loc="$base/"                            # repo 밖(--local)이면 절대 경로로 보여 준다
  branch=$(git -C "$root" branch --show-current); [ -n "$branch" ] || exit 0
  slug=${branch#worktree-}; slug=${slug//\//-}
  f="$base/intent/$slug.md"; sp="$base/spec/$slug.md"
  if [ ! -f "$f" ]; then
    def=$(git -C "$root" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null); def=${def#origin/}
    [ "$branch" = "${def:-main}" ] && exit 0                                # 기본 브랜치에서는 출력하지 않음
    echo "현재 브랜치에 맞는 intent 파일이 없다. 작업 문서는 ${loc}intent/ 아래에 있다."; exit 0
  fi
  echo "현재 작업의 intent는 ${loc}intent/$slug.md, spec은 ${loc}spec/$slug.md, plan은 ${loc}plan/$slug.md 이다. 두 문서가 다르면 승인된 spec이 우선이고, plan mode 초안과 저장된 plan이 다르면 저장된 plan이 기준이다."
  # 훅 출력 한도 10,000자에서 머리말·커밋 몫을 뺀 9,000자 안에서 넣는다. compaction 때 가장 많이 빠지는 것은
  # 범위 제외와 작업 방식 지시라서(P2) spec의 범위 밖·완료 기준을 먼저 넣고, 남으면 intent 전문을 넣는다.
  chars() { local n; n=$(printf '%s\n' "$1" | LC_ALL=C.UTF-8 wc -m 2>/dev/null) || n=$(printf '%s\n' "$1" | wc -c); echo $((n)); }
  section() { [ -f "$1" ] && awk -v h="## $2" '{sub(/\r$/,"")} $0==h{p=1;print;next} /^## /{p=0} p' "$1"; }
  left=9000; out=""
  for part in "$(section "$sp" "범위 밖")" "$(section "$sp" "완료 기준")"; do
    [ -n "$part" ] || continue; n=$(chars "$part")
    [ "$n" -le "$left" ] && { out="$out$part"$'\n'; left=$((left - n)); }
  done
  [ -n "$out" ] && { echo "--- ${loc}spec/$slug.md (범위 밖·완료 기준) ---"; printf '%s' "$out"; }
  n=$(chars "$(cat "$f")")
  if [ "$n" -le "$left" ]; then echo "--- ${loc}intent/$slug.md ---"; cat "$f"
  else echo "intent 파일이 길어 경로만 넣었다."; fi
  echo "--- 최근 커밋 ---"; git -C "$root" log --oneline -5
  exit 0
fi

if [ "$src" = startup ]; then
  [ -d "$HOME/agent-harness" ] || exit 0
  mkdir -p "$S" || exit 0
  model=$(field .model)                                                     # model은 빠질 수 있다(공식 문서)
  [ -z "$model" ] || echo "$model" > "$seen"
  # 첫 실행: 점검 기록 파일이 없으면 오늘 날짜와 지금 모델을 기준으로 적고 알리지 않는다(바뀐 것이 없으므로).
  if [ ! -f "$audit" ]; then { echo "$today"; [ -z "$model" ] || echo "$model"; } > "$audit"; exit 0; fi
  # 첫 실행 때 모델을 받지 못했으면 지금 모델을 기준으로 더한다. 날짜는 그대로 두어 30일 기준이 계속 돈다.
  if [ -n "$model" ] && [ -z "$(tail -n +2 "$audit" | tr -d '\r' | grep .)" ]; then echo "$model" >> "$audit"; fi
  check_due "$model"
  [ -n "$due" ] || exit 0
  note=$(agent_note)
  # 다시 알리는 간격을 늘린다: 첫 알림 뒤 1일, 두 번째 뒤 2일, 세 번째부터 7일(gstack 업그레이드 안내와 같은 간격).
  # 점검 기록 내용이나 처음 보는 모델이 바뀌면 처음부터 다시 센다. 알리지 않는 날에도 에이전트에게는 기록 방법을 넣는다.
  key=$({ tr -d '\r' < "$audit"; printf '|%s' "$mkey"; } | cksum | cut -d' ' -f1)
  next=""; level=0; skey=""; [ -f "$stamp" ] && read -r next level skey < "$stamp"
  if [ "$skey" = "$key" ]; then
    if [[ "$today" < "$next" ]]; then
      jq -n --arg c "$note" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'; exit 0
    fi
  else level=0; fi
  case "${level:-0}" in 0) gap=1 ;; 1) gap=2 ;; *) gap=7 ;; esac
  nx=$(date -d "$today +$gap days" +%F 2>/dev/null || date -j -v+"${gap}"d -f %F "$today" +%F 2>/dev/null) || exit 0
  echo "$nx $(( ${level:-0} + 1 )) $key" > "$stamp"
  jq -n --arg m "$due. 하네스를 점검할 때다: /doctor prompt-audit, /skill-doctor를 실행한다(절차: ~/agent-harness/docs/THIN_HARNESS_DESIGN.md 4-1). 마치면 Claude에게 \"하네스 점검 끝났어\"라고 말하면 기록한다." --arg c "$note" \
    '{systemMessage: $m, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
fi
exit 0
```

```bash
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
```

```bash
#!/usr/bin/env bash
# core/git-hooks/commit-msg → 각 repo .githooks/commit-msg — plan에 없는 파일이 바뀐 커밋을 알린다.
# 모드: git config harness.planSync off|observe|enforce (기본 observe)
mode=$(git config --get harness.planSync || echo observe); [ "$mode" = off ] && exit 0
gd=$(git rev-parse --git-dir); common=$(git rev-parse --git-common-dir)   # 기록은 worktree를 지워도 남도록 공통 .git에
for h in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD; do [ -e "$gd/$h" ] && exit 0; done   # merge 등은 검사하지 않음
branch=$(git branch --show-current); [ -n "$branch" ] || exit 0                         # detached HEAD
slug=${branch#worktree-}; slug=${slug//\//-}                                            # 작업 이름 규칙
plan="plan/$slug.md"; [ -f "$plan" ] || exit 0                                          # plan 없는 작업은 검사하지 않음
cnt_file="$gd/plan-sync.blocks"
staged=$(git -c core.quotePath=false diff --cached --name-only --diff-filter=ACMRD)
sec() { awk '/^## (바뀌는 파일|결정·메모)/{f=1;print;next} /^## /{f=0} f'; }              # 계획 변경을 기록하는 두 섹션
if printf '%s\n' "$staged" | grep -qxF "$plan"; then                                      # plan을 함께 고쳤고
  [ "$(git show "HEAD:$plan" 2>/dev/null | sec)" != "$(git show ":$plan" | sec)" ] && { rm -f "$cnt_file"; exit 0; }  # 두 섹션이 바뀌었으면 통과(체크박스만 바뀐 것은 통과 아님)
fi
skip='(^|/)(package-lock\.json|pnpm-lock\.yaml|yarn\.lock|gradle\.lockfile|[^/]*\.lock)$'
listed=$(awk '/^## (바뀌는 파일|테스트)/{f=1;next} /^## /{f=0} f' "$plan" | grep -o '`[^`]*`' | tr -d '`')
off=""
while IFS= read -r p; do
  [ -z "$p" ] && continue
  case "$p" in intent/*|spec/*|plan/*) continue;; esac
  printf '%s\n' "$p" | grep -qE "$skip" && continue
  hit=""
  while IFS= read -r l; do
    [ -z "$l" ] && continue
    if [ "$p" = "$l" ] || { [ "${l%/}" != "$l" ] && [ "${p#"$l"}" != "$p" ]; }; then hit=1; break; fi
  done <<< "$listed"
  [ -n "$hit" ] || off="$off  $p"$'\n'
done <<< "$staged"
if [ -z "$off" ]; then rm -f "$cnt_file"; exit 0; fi
{ echo "$(date '+%F %T') [$mode] $branch"; printf '%s' "$off"; } >> "$common/plan-sync.log" # observe 기록
{ echo "plan에 없는 파일이 바뀌었다:"; printf '%s' "$off"
  echo "계획과 달라졌다면 $plan 의 '바뀌는 파일'과 '결정·메모'를 같은 커밋에서 고친다."; } >&2
[ "$mode" = enforce ] || exit 0
if grep -q '^plan-unchanged:' "$1"; then rm -f "$cnt_file"; exit 0; fi                       # 이유를 적으면 통과
cnt=$(cat "$cnt_file" 2>/dev/null || echo 0)
if [ "$cnt" -ge 2 ]; then rm -f "$cnt_file"; echo "연속 두 번 막혀 이번 커밋은 통과시킨다." >&2; exit 0; fi
echo $((cnt+1)) > "$cnt_file"
echo "계획과 무관한 변경이면 커밋 메시지에 'plan-unchanged: <이유>' 줄을 넣는다." >&2
exit 1
```

`check-skill.py`, `run-skill-eval.sh`와 하네스 저장소 `pre-commit`은 하네스 저장소의 `core/scripts/`, `.githooks/pre-commit`에 있다.

### 3-5. 권한·샌드박스
- **auto 모드를 항상 쓴다.**
  - 대화형 터미널 세션은 기본값이 auto 모드다. 이 기본값에 기대지 않고 `~/.claude/settings.json`에 `"permissions": { "defaultMode": "auto" }`를 적어 고정한다. `defaultMode`의 `auto` 값은 프로젝트 설정에 적으면 적용되지 않는다. (D4, D10)
  - `claude -p` 실행은 기본값이 수동 승인이므로 `--permission-mode auto`를 붙인다. (A5, D1)
  - auto 모드에서는 별도의 분류 모델이 각 동작을 실행 전에 검사한다. `curl | bash`, 운영 배포와 마이그레이션, force push, 민감한 데이터의 외부 전송처럼 사람이 멈춰 세웠을 동작을 막는다. (D1)
  - Anthropic이 공개한 통제 실험에서 유료 테스터 1,053명은 위험한 명령의 13.6%를 잡았고, auto 모드는 같은 명령의 89%를 막았다. (A5)
- **auto 모드 아래에 고정 경계를 둔다.** 분류 모델의 판단은 틀릴 수 있어서, 절대 안 되는 것은 deny 규칙과 샌드박스로 막는다. (D1, A5)
  - **deny 규칙:** `.env`, 키·인증서, `secrets/` 읽기를 막는다. deny 규칙은 분류 모델보다 먼저 적용되고, 모든 권한 모드에서 유지된다. 공통 deny 규칙은 모든 프로젝트에 적용되도록 `~/.claude/settings.json`에 둔다. (D1, D4, D11)
  - **예외 없는 보호 경로:** AGENTS.md의 "건드리면 안 되는 곳" 중 예외가 없는 경로(예: 적용된 migration)만 그 repo의 `permissions.deny`에 `Edit(경로)`로 옮긴다. 공식 문서는 "거의 항상"으로 부족한 규칙만 deny로 옮기라고 한다. (D1)
  - `.claude/` 설정 파일은 Claude Code가 이미 보호 경로로 다루므로 따로 규칙을 더하지 않는다. (D10, D12)
  - 권한 요청에 대신 답하는 플러그인이나 원격 서비스는 쓰지 않는다. 그런 응답이 deny 규칙을 지우거나 권한 모드를 바꿀 수 있다. (L7)
  - **샌드박스:** `~/.claude/settings.json`에 `"sandbox": { "enabled": true }`를 적는다. 셸 명령의 파일·네트워크 접근을 OS 수준에서 제한하고, `Read` deny 규칙을 이어받아 그 파일을 여는 스크립트까지 막는다. (D1, D12) 막힌 명령을 샌드박스 밖에서 다시 실행할지는 기본값대로 승인 흐름에 맡긴다. 처음 설계는 `allowUnsandboxedCommands: false`와 `failIfUnavailable: true`로 고정했으나, 공식 문서에서 전자는 선택 사항이고 후자는 샌드박스를 보안 관문으로 요구하는 관리형 배포용이라 뺐다(사용자 결정 2026-12-02).
  - 빌드 도구가 홈 폴더 캐시에 쓰거나 외부 저장소에서 의존성을 내려받는 프로젝트는 첫 빌드를 샌드박스 안에서 돌려 보고 막히는 경로와 도메인만 허용한다. (D12)
  - **다른 에이전트 CLI(`consult`):** 샌드박스는 작업 폴더 밖 쓰기를 막고 허용 도메인은 비어 있다. 공식 문서는 도구가 위치 하나·호스트 하나만 더 필요하면 샌드박스 안에 두고 `allowWrite`·`allowedDomains`로 허용하라고 권하고, 샌드박스 안에서 동작할 수 없는 도구만 `excludedCommands`로 빼라고 한다. (D12)
    - 먼저 `sandbox.filesystem.allowWrite`에 `~/.codex`, `~/.gemini/antigravity-cli`를 넣고, 첫 실행의 차단 메시지로 필요한 도메인을 확인해 `allowedDomains`에 넣는다. 접속 도메인은 로컬 자료에 없다.
    - 그래도 동작하지 않으면 `excludedCommands`에 `"codex exec *"`, `"agy -p *"`를 넣는다. 리다이렉트나 `$(...)`가 섞인 호출은 샌드박스 안에 남으므로 `consult`는 그런 형태 없이 부른다. (D12)
- **`/ship`과 맞는 설정:** repo 설정에 deny `Bash(git push *)`를 두면 watch가 시작되지 않고, ask `Bash(git *)`를 두면 auto 모드에서도 watch가 매번 멈춘다. 둘 다 두지 않는다. push 전 확인 규칙(ask `Bash(git push *)`)은 `/ship`의 push와 watch에는 걸리지 않으므로 넣지 않고, 마지막 확인은 PR merge에서 사람이 한다. (D16, D1)
- **대화로 말한 경계는 규칙으로 옮긴다.** "리뷰 전에는 push하지 마" 같은 말은 compaction으로 대화에서 빠지면 함께 사라진다. 계속 지켜야 하는 경계는 `permissions.deny`나 `permissions.ask` 규칙으로 적는다. (D1, D10, D11)
- **분류 모델이 평소 하는 작업을 반복해서 막을 때:**
  - 막힌 동작은 `/permissions`의 Recently blocked에서 확인하고 승인한다. 3번 연속 또는 합계 20번 막히면 auto 모드가 멈추고 다시 승인을 묻는다. (D1, D10)
  - `/auto-mode-setup`으로 `autoMode.environment` 초안을 만들거나 `autoMode.allow`에 문장으로 적는다. 목록마다 `"$defaults"`를 남긴다. `autoMode`는 `~/.claude/settings.json`에 둔다. (D11)
- **"다시 묻지 않기"로 넓은 허용 규칙을 쌓지 않는다.** repo에 심어 둔 내용 때문에 에이전트가 넓은 허용 규칙을 요청한 경우가 58%였고, 승인 뒤 공격 목표가 몰래 성공한 경우가 81%였다. (P10) 명령 문자열만 보고 승인하는 방식은 스크립트 안의 위험을 놓쳤다. (P11) `settings.local.json`은 커밋하지 않는다. (C2)
- **Codex:** 다른 에이전트는 헤드리스로만 부르므로, 헤드리스 호출은 `codex exec`의 기본 read-only 샌드박스를 그대로 쓴다. (O8) 사용자가 Codex를 직접 열 때를 위해 `~/.codex/config.toml`에 `approval_policy = "on-request"`, `approvals_reviewer = "auto_review"`를 둔다. (O2)

### 3-6. 컨텍스트 운영
- **세션 단위:** 한 세션에서는 작업 하나만 한다. 동시에 여러 작업을 할 때는 `claude -w <이름>`으로 worktree를 나눈다. 브랜치는 `worktree-<이름>`으로 만들어지고, 문서 이름은 `<이름>`이 된다. (D1, D15, T7)
  - worktree에서는 `claude`를 worktree 루트에서 시작한다. 샌드박스를 켠 채 하위 폴더에서 시작하면 `git commit`이 `index.lock` 오류로 실패한다. (D15)
- **구현은 새 컨텍스트로 시작한다.** spec을 저장한 세션에서 바로 plan mode로 넘어가 plan을 만들고(`EnterPlanMode`는 승인이 필요 없는 도구다. D27), plan이 승인될 때 "Yes, clear context and …"로 컨텍스트를 비운다(3-2). 공식 문서가 새 세션을 권하는 시점은 spec이 생긴 뒤 구현을 시작할 때다. 처음 설계에서는 spec과 plan 사이에도 `/clear`나 새 세션을 두었으나, 출처보다 강하고 사용자가 세션을 직접 열어야 해서 뺐다(사용자 결정 2026-12-02). (D1) 이어 가는 세션은 "`plan/<작업 이름>.md`를 읽고 이어서 진행"으로 시작한다. 공식 문서는 SPEC 파일이 생기면 새 세션에서 구현을 시작하라고 한다. (D1) 요약만으로 이어 간 작업은 성공하던 작업의 5~64%가 망가졌다. (P3) 관련 없는 작업으로 넘어갈 때도 `/clear`로 비운다. (D1, T7)
- **구현: 서브에이전트는 공식 문서가 말하는 경우에만 쓴다.** Claude는 넓은 탐색과 곁가지 작업을 스스로 서브에이전트에 맡기므로 따로 지시할 일이 드물다. 서브에이전트가 이득인 경우는 독립 작업을 동시에 돌릴 때, 긴 출력을 본 대화에서 떼어 낼 때, 코드를 쓴 과정을 보지 않은 리뷰어가 필요할 때, 도구를 줄여야 할 때다. 서브에이전트마다 사용량이 들고, 컨텍스트를 다시 모아야 해서 오히려 느릴 수 있다. (D1) 그래서 plan 항목마다 새 서브에이전트에 맡기라는 지시는 두지 않는다. 처음 설계에서는 이 지시를 넣었으나 공식 문서보다 강한 규칙이라 뺐다(2026-12-02). fork 모드도 기본값(켜짐)대로 둔다.
  - **확인과 체크는 구현하는 세션이 한다.** 항목을 끝내면 그 항목의 테스트를 다시 돌린 뒤 plan을 체크한다. 서브에이전트가 구현한 항목도 결과 보고만 믿지 않고 다시 돌린다. 표본 작업 보고 435건 중 37%에 사실과 다른 주장이 있었다. (B6)
  - **기본은 순차로 실행한다.** 같은 코드를 건드리는 작업을 병렬로 돌리면 성공률이 62%에서 16%로 떨어졌고, 순차로 돌리거나 미리 담당 범위를 정해 주면 상당 부분 회복됐다. (P12) Claude Code를 동시 실행하면 짧은 과제(SWE-Verified 59.0 대 83.0)와 RepoZero(26.7 대 42.7)에서 나빴고, 긴 과제(NL2Repo 65.4 대 57.7)에서만 나았다. 저자들은 동시 실행을 선택적으로 켜라고 한다. (P13) 공개 저장소 한 곳은 구현 서브에이전트를 병렬로 보내지 말라고 한다. (R12)
  - **병렬은 조건이 맞을 때만 쓴다.** 공식 문서는 독립적인 작업을 동시에 돌려 전체를 빨리 끝내는 것을 서브에이전트의 쓸모로 든다. (D1, D19) 진행 중인 작업을 worktree로 격리하려면 `worktree.baseRef: "head"`가 필요한데(D15) 이 설정을 기본값으로 되돌렸으므로, 병렬 서브에이전트의 worktree 격리 지시는 두지 않는다(2026-12-02).
    - 조건: plan에 적힌 항목별 바뀌는 파일이 서로 겹치지 않고, 서로 의존하지 않는다. 항목별 파일 목록이 P12가 말한 "미리 정한 담당 범위" 역할을 한다.
  - **`/goal`은 사람이 지켜보지 않는 긴 구현에서만 쓴다.** `/goal <spec의 완료 기준, 같은 검사가 세 번 실패하면 멈추고 보고>`처럼 멈춤 조항을 함께 적는다. 지켜보는 세션에서는 Claude가 계속 진행하므로 필요 없다. 평가 모델은 대화에 드러난 것만 보고, `/clear`를 하면 goal도 지워진다. (D1, D18)
  - 항목 테스트 재실행은 공통 지침의 작업 문서 규칙에 적는다(3-1). plan 승인 때 컨텍스트를 비우면 시작 문장을 줄 수 없기 때문이다.
- **잘못된 방향으로 갔을 때:** 계속 고쳐 나가지 말고 `/rewind`로 되돌린다. (T1) 같은 것을 두 번 교정해도 틀리면 세 번째 교정 대신 `/clear` 뒤 배운 점을 담은 새 프롬프트로 시작한다. (D1)
- **의도와 결정은 문서를 기준으로 한다.** 의도·제약은 intent·spec에, 결정과 진행은 plan.md에 두고 compaction 뒤에는 그 문서를 다시 읽게 한다. (S1, P2)
  - compaction 직전: `PreCompact` 훅이 요약에 남길 항목을 지정한다. (3-4)
  - compaction 직후: `SessionStart`(`compact`) 훅이 지금 작업의 intent와 문서 경로를 다시 넣는다. (3-4)
  - 평소: 결정이 바뀌면 그때 plan.md의 `## 결정·메모`에 적는다. (S1)
- **auto compaction 시점:** `~/.claude/settings.json`에 `"autoCompactWindow": 500000`을 적는다(1M 창의 약 50%). 사용자가 직접 써 본 경험(50%를 넘으면 성능 저하)에 따른 사용자 결정이다(2026-12). 이 값을 지지하는 공식 문서·논문 근거는 없다. (설정 방법: D21)
  - 참고: 1M 창 모델은 시험한 임계값(160K~380K) 사이에서 성능 차이가 뚜렷하지 않았고, 500K와 기본값은 비교하지 않았다. 같은 연구에서 요약을 거칠수록 규칙을 잃었으므로 임계값을 낮추면 compaction 횟수와 손실이 늘 수 있다. (P2) Claude Code 팀 Thariq는 1M 모델에서 대략 300~400K부터 context rot가 생기고 작업마다 다르다고 했다(보조 근거). (R14) 기본값은 1M 창 모델에서 약 967K다. (D21)
  - `/autocompact`로 모델별 값을 저장하지 않는다. 그 값이 `autoCompactWindow`보다 우선한다. (D21)
  - 훅으로는 compaction을 일으킬 수 없다. compaction 원인은 `manual`과 `auto` 둘뿐이다. (D7) 그래서 작업 경계는 위의 단계 전환으로 처리하고, 같은 단계 안에서 출력이 쌓였을 때는 `/compact <다음 방향>`을 쓴다. (D1, D22)
  - 기본 요약보다 나은 compaction 방식은 없었다. 요약 방식은 바꾸지 않는다. (P2)
- **서브에이전트 일반:** 역할별 서브에이전트를 따로 만들지 않는다. Claude는 넓은 탐색 같은 일을 스스로 서브에이전트에 넘기고, 그렇게 하라고 따로 요청할 일은 드물다. (D1) 서브에이전트는 입출력이 분명한 작업에서만 도움이 됐다. (B10) 요청을 따로 보내 사용량을 더 쓴다. (D1)
- **auto memory:** 기본값대로 켜 둔다. auto memory는 그 컴퓨터에만 남고 강제되지 않는 컨텍스트이므로, 지켜야 하는 규칙은 AGENTS.md에 적는다. 적힌 내용은 `/memory`로 확인하고 틀린 것은 지운다. (D2)
- **MCP:** 쓰지 않는 MCP는 끈다. 쓰지 않아도 도구 설명이 컨텍스트를 차지한다. (D1, R9) 쓰지 않는 도구를 빼는 것이 토큰을 가장 많이 줄였다. (B2)
- **로드 확인:** 새 세션에서 `/context all`로 `~/.claude/CLAUDE.md`, repo의 CLAUDE.md·AGENTS.md, rules가 로드됐는지와 빈 세션의 기본 사용량을 확인한다. (D1, D2, T1)

### 3-7. 검증
- 에이전트의 완료 보고를 그대로 믿지 않는다. 표본 작업 보고 435건 중 37%에 사실과 다른 주장이 있었다. (B6)
- **핵심층 (모든 도구):**
  - 항목 단위: 항목 테스트를 구현 세션이 다시 돌린다(3-6).
  - 작업 단위: `check-spec`이 완료 기준·plan 파일 목록을 대조하고 근거를 붙인다. 판단은 새 컨텍스트에서 한다(3-3).
  - 리뷰: 작업한 대화를 보지 않은 리뷰어 하나. 같은 에이전트의 자기 검토는 숨은 결함을 더 찾았지만 원래 작업의 성공률을 매번 낮췄다. (P8, D1)
  - 같은 검사를 세 번 고쳐도 실패하면 멈추고 보고한다(3-1). (A1)
  - 리뷰를 반영해 코드를 고쳤으면 전체 테스트를 다시 돌린다. (P8)
  - 리뷰어를 여러 겹으로 쌓지 않는다. 리뷰 에이전트를 여러 개 쓰면 버그 발견은 4.7% 늘고 비용은 5.55배가 됐다. (B7, A1)
- **Claude Code 연결층:**
  - 앱 동작 확인: 기본 제공 `/verify`. 표준 실행으로 뜨지 않는 앱(DB·env 파일·여러 단계 빌드)은 실행 방법을 반복해서 설명하게 되었을 때 `/run-skill-generator`로 `.claude/skills/run-<이름>/`에 기록하고 커밋한다. 그 뒤 `/run`과 `/verify`가 그 기록을 따른다. (D3, A1)
  - 코드 리뷰: 기본 제공 `/code-review`. 대화를 보지 않은 새 서브에이전트가 diff를 검토한다. `/ship`이 리뷰 단계에서 실행한다. (D1, D17)
- **대상 repo의 CI:** 대상 repo에 PR마다 테스트를 돌리는 CI와 필수 status check branch rule이 있는지 확인한다. `/ship` watch의 커밋에는 git 훅이 돌지 않으므로 필수 검사는 CI에 있어야 한다. auto-merge는 켜지 않는다. 하네스가 CI를 만들지는 않는다. (D16, A9, D1, A2)

### 3-8. PR과 `/ship` (Claude Code 연결층)
- **흐름:** `check-spec` → `/ship`. `/ship`은 PR이 없으면 커밋·push하고 PR을 연 뒤, `/code-review`로 리뷰하고 맞다고 판단한 지적을 고치며, 최대 7일 동안 PR을 지켜본다(watch). 실패한 검사, 충돌, 리뷰 코멘트를 처리하고 fix를 push한다. merge는 사람이 한다. PR이 이미 열려 있고 리뷰가 필요 없으면 `/steward`로 watch만 시작한다. (D16, A9)
- **구현한 세션에서 실행한다.** 커밋 메시지를 그 세션의 대화로 쓴다. `/clear`, `/resume`, `/branch`, 다른 브랜치 checkout은 watch를 끝낸다. (D16)
- **실행 전:** `git status`로 PR에 넣을 파일만 남긴다. `/ship`은 `git add -A`처럼 커밋한다. 규칙 파일(CLAUDE.md, `.claude/`, `.github/`, git 훅)은 `/ship`이 커밋하지 않으므로 먼저 직접 커밋한다. (D16, A9)
- **watch 지시:** 중요한 검사와 테스트 명령을 반복해서 설명하게 되면 `.claude/skills/steward/SKILL.md`에 적는다. watch는 이 파일을 따른다. (D16, A9)
- **조건:** Claude Code v2.1.330 이상, GitHub CLI 2.63 이상(`gh auth login`), git 2.38 이상. 세션과 컴퓨터를 켜 두고 해당 브랜치를 체크아웃한 상태로 둔다. native Windows에서는 PR 열기와 리뷰만 되고 watch는 시작되지 않는다. base branch에 merge할 수 있는 사람을 모두 신뢰하는 repo에서만 watch를 돌린다. watch는 구독 사용량을 쓴다. (D16)
- **다른 도구:** `/ship`이 없으므로 `check-spec` → `gh pr create` → 리뷰(필요하면 `consult`) → 사람이 merge. (R13)

---

## 4. 하네스 개선 루프

### 4-1. 언제 하나

| 언제 | 무엇을 | 근거 |
|---|---|---|
| **같은 지적을 두 번째 했을 때** | 기계적으로 검사할 수 있으면 훅·린트를 먼저 만들고, 안 될 때만 지침 한 줄을 더한다. 지침 때문에 생긴 실패인지 먼저 확인한다 | D1, D2, T2, P1, P4, L1, L4 |
| **기능 하나가 끝났을 때** (`check-spec`이 완료 기준 전부 통과를 확인) | `retro`로 수정안을 받고, 오래 쓸 만한 것만 골라 적용한다 | R10, P4 |
| **skill을 고칠 때** | skill-creator로 eval을 돌려 skill이 있을 때와 없을 때를 비교한 뒤 남긴다(4-4) | D3, E1 |
| **모델이나 Claude Code를 크게 업데이트했을 때** | ① `/doctor prompt-audit` ② `/skill-doctor`로 안 쓰는 skill 확인. 필요하면(선택) skill eval과 하네스 평가 재실행(4-4) | D2, D3, P9, L5, T3 |
| **한 달에 한 번** | 위 ①·② 반복. 공식 문서는 낡거나 충돌하는 지침을 주기적으로 지우라고 한다. 다음은 선택: `/context all`로 로드와 기본 사용량 확인, 한동안 발동하지 않은 훅·규칙을 빼 보고 비교, 각 repo의 `plan-sync.log`(공통 `.git` 폴더)로 commit-msg 훅 모드 정하기(4-2), `HARNESS_CHANGELOG.md` "결과" 칸 채우기 | D2, D3, T3, T4, A1, B1, E3, D1 |
| **세션이 이상하게 느리거나 사용량이 많을 때** | `/usage`로 어떤 skill·MCP·서브에이전트가 플랜 사용량을 쓰는지 확인한다 | D1, D23 |

- `/doctor prompt-audit`, `/skill-doctor`, `/context all`, `/usage`는 Claude Code 기능이다. 다른 도구의 같은 기능은 로컬 문서에 없다.
- **매 세션 자동으로 하네스를 고치지 않는다.** 하네스 변경이 오히려 작업을 늘린 경우가 있었고, 한 작업에서 나온 교훈은 다른 작업에 맞지 않았다. (P4)
- **한 번 지적한 것을 바로 규칙으로 만들지 않는다.** 지침이 원인이었는지 먼저 확인해야 한다. (L1) Claude Code 팀도 같은 문제가 PR 두 개 이상에서 나오고 diff로 찾을 수 있을 때만 규칙으로 만든다. (A1)

### 4-2. 자동으로 알려 주는 계기
감지와 제안은 자동으로 하고 적용은 사람이 승인한다. 회사 실무와 연구도 감지·제안을 자동화하고 적용은 사람이 리뷰하는 구조다. (O4, B2, E2, E3)

- **기능이 끝났을 때 `retro` 권유:** 자동 호출이 허용된 `check-spec`이 완료 기준을 모두 통과한 것을 확인하면 사용자에게 `retro` 실행을 권한다. `retro` 자체는 수동으로 둔다. (3-3)
- **모델 변경·정기 점검 알림:** `SessionStart`(`startup`) 훅이 지금 모델 식별자와 `~/agent-harness/.state/last-audit`을 비교한다. 모델이 기록된 모델과 달라졌거나 마지막 점검 뒤 30일이 지났으면, 무엇이 바뀌었는지(예: "모델이 A → B로 바뀌었다", "마지막 하네스 점검 뒤 N일이 지났다")와 할 일을 알린다. 모델 기록이 비어 있는 첫 실행에서는 오늘 날짜와 지금 모델을 기준으로 적고 알리지 않는다. 비교한 안내(Codex 모델 이전 안내, oh-my-claudecode 업데이트 안내)는 저장된 이전 상태와 달라졌을 때만 변화를 알린다. 점검을 기록하지 않으면 첫 알림 뒤 1일, 두 번째 뒤 2일, 세 번째부터 7일 뒤에 다시 알린다. 다음 알림 날짜·횟수·상태 값은 `~/agent-harness/.state/audit-notified`에 적고, 점검 기록 내용이나 처음 보는 모델이 바뀌면 처음부터 다시 센다.
  - 점검 기록(`.state/last-audit`) 형식: 첫 줄에 점검 날짜(`2026-12-01`), 그다음 줄부터 점검한 모델 식별자(`claude-opus-5-5`)를 한 줄씩 적는다. 첫 실행 때 훅이 기준을 적는다. 첫 실행 때 알리지 않고 기준만 적는 동작의 공개 사례는 찾지 못했다(근거 없음, 사용자 결정 2026-12-02).
  - **점검 완료 기록은 에이전트가 한다(사용자 결정 2026-12-02).** 점검 시점이면 훅이 `systemMessage`(사용자)와 함께 `additionalContext`(Claude 컨텍스트)에 "사용자가 점검을 마쳤다고 하면 `audit-done.sh`를 실행해 기록한다"를 넣는다. 사용자는 "하네스 점검 끝났어"라고만 말하고, 스크립트가 날짜와 훅이 마지막으로 본 모델(`.state/last-model`)을 적는다. 두 필드를 한 출력에 함께 넣는 방식은 공식 문서와 oh-my-claudecode가 쓰고, 사용자 답에 따라 에이전트가 상태 파일을 쓰는 방식은 gstack 업그레이드 흐름이 쓴다. startup 때 넣은 내용이 compaction 요약에 남는다는 공식 설명은 없어서, 점검 시점이면 `compact`·`clear` 때도 같은 한 줄을 다시 넣는다(공식 문서: SessionStart는 compact·resume 때 컨텍스트를 다시 넣는 데 쓴다). Codex `compact` 때는 Claude Code가 적어 둔 모델을 써서 Codex 모델과 섞지 않는다.
  - 상태 파일은 git에 넣지 않는 `~/agent-harness/.state/`에 둔다. 컴퓨터마다 값이 다르고, 샌드박스 안의 명령은 작업 폴더 밖에 쓸 수 없으므로 이 폴더만 `sandbox.filesystem.allowWrite`에 더한다. 훅은 샌드박스 밖에서 실행된다(D 샌드박스 문서).
  - 사용자에게 보이게 하려면 `systemMessage`로 출력한다. Claude Code는 `systemMessage`를 Claude가 아니라 사용자에게 보여 준다. (R5)
  - **점검 용도와 30일의 근거:** 지침·skill이 낡았는지 정기적으로 점검하라는 권고와, 낡음을 찾아 사람에게 보고하고 수정은 사람이 하는 장치는 공식 문서(D2 "periodically", D3 `/skill-doctor`), 공식 플러그인(R8 champion-kit: 매달 1일 CLAUDE.md·skill의 낡은 줄 보고), 공개 저장소(R9 ECC `config-gc`: 약 30일마다 점검), 블로그(G8 Addy Osmani: 2주~한 달마다 `/doctor`)에 공통이다. 사람이 손으로 하는 점검 주기로 30일보다 나은 수치를 제시한 자료는 없다. 같은 형태(경과일·모델 변경 기준으로 시작 때 점검 시점을 알리는 훅)의 사례는 찾지 못했다.
  - **다시 알리는 간격:** 하루마다 다시 알리는 근거는 없었다. 인접 사례는 상태가 바뀔 때까지 한 번만 알리거나(Claude Code 시작 경고), 간격을 늘려 가며 다시 묻는다(gstack 업그레이드: 24시간 → 48시간 → 1주, R10). 둘 다 업데이트·설정 안내용이다. 이 중 gstack 방식(1일 → 2일 → 7일)을 쓴다(사용자 결정 2026-12-01). 간격 값은 gstack과 같지만, gstack은 사용자가 미룰 때 단계가 오르고 이 훅은 알림을 보여 줄 때마다 오른다.
  - **안내로 둔다(사용자 결정 2026-12-01).** 시작할 때 저장한 상태와 지금 값을 비교해 다를 때만 보여 주고, 반복을 막는 기록을 두는 방식은 공개 하네스(oh-my-claudecode `SessionStart` `systemMessage` 업데이트 안내), Codex(모델 이전 안내와 `notice.model_migrations` 기록), Claude Code(startup notice)가 공통으로 쓴다. 사람에게 되묻는 방식(gstack의 AskUserQuestion, Codex 시작 화면)은 skill·지침·기록 파일이 더 필요해 넣지 않는다. 안내 문구는 무엇이 바뀌었는지와 할 일(`/doctor prompt-audit`, `/skill-doctor`, eval 재실행, 마치면 Claude에게 말하기)을 직접 적는다.
  - 모델 정보는 `SessionStart` 훅만 받을 수 있지만 항상 들어오지는 않는다. (D7) 그래서 날짜 기준 점검을 함께 둔다.
- **commit-msg 훅 모드 정하기:** 한 달 점검 때 `plan-sync.log`를 본다. 잘못 잡은 경우가 많으면 스크립트의 목록 읽기나 제외 규칙을 고친다. 잘못 잡은 경우가 적은데 경고가 계속 무시됐다면 그 repo만 `enforce`로 올린다. (A1)
- **넣지 않는 것:** 대시보드, 매 세션 자동 학습 훅. 가벼운 공개 저장소들은 개선 루프를 손으로 부르는 skill로 돌린다. (R8, R10)

### 4-3. 기록과 반영
- **`HARNESS_CHANGELOG.md`:** 하네스를 써 본 뒤 고칠 때마다 한 줄 남긴다. 하네스를 처음 만드는 단계의 변경은 이 구성안 본문과 7장, 커밋 메시지에 남긴다. `retro`나 에이전트가 초안을 제안하고 사용자가 승인한다. "결과" 칸은 몇 번 써 본 뒤 채운다. (E1, G1)
  ```text
  2026-12-03 | check-spec skill에 "실행한 명령과 결과를 붙인다" 추가 | 이유: 완료 보고에 근거가 없었음 | 예상: 근거 없는 완료 보고 감소 | 결과: 3개 세션에서 모두 명령 첨부됨 | 모델: claude-opus-5-5
  ```
  - 남겨 둔 변경도 계속 다시 평가해야 한다. 효과가 없었거나 시간만 늘린 변경이 있었다. (P4)
  - 변경 이유와 당시 모델을 적어 두면 모델이 바뀌었을 때 예전 모델용 규칙을 골라 걷어 낼 수 있다. (T3, E3)
- **점검 기록(`.state/last-audit`):** CHANGELOG와 분리해 둔다.
- **적용하는 곳:** `retro` 제안은 `~/agent-harness`에서 연 세션에서 적용한다. skill·rules·훅은 symlink라 다른 repo의 세션에서는 Edit·Write가 대상 파일을 직접 고치지 않고, 샌드박스 명령은 작업 폴더 밖에 쓰지 못한다. (D2, D12) 어느 프로젝트에서나 쓸 것은 하네스 저장소에, 그 프로젝트에서만 맞는 것은 프로젝트 저장소에 반영한다. (2장)
- **요약 품질 점검 (선택):** `PreCompact` 지시가 잘 동작하는지 확인하고 싶을 때만 `PostCompact` 훅으로 생성된 요약(`compact_summary`)을 파일에 저장한다. `PostCompact`는 아무것도 막거나 바꿀 수 없다. (D7) Anthropic은 compaction 지시를 실제 기록으로 다듬되, 처음에는 넓게 담고 그다음 불필요한 것을 덜어 내라고 권한다. (A7)

### 4-4. 평가 방법
- 맞는 하네스는 모델과 과제마다 달라서, 하네스는 자기 모델과 자기 작업으로 평가해야 한다. (P9) 환경이 바뀌면 예전에 도움이 되던 skill이 성공률을 10%p 넘게 떨어뜨렸다. (B8) 너무 많이 걷어 내지 않는다. 도움이 된 규칙은 주로 금지 규칙이었다. (B1)
- 빠른 검사를 먼저 두고, 무거운 검사는 위험을 줄일 때만 더한다. (E1) 형식 검사(`check-skill.py`)가 빠른 검사, eval이 무거운 검사다.
- **skill 평가:**
  - 도구: 공식 skill-creator plugin(`/plugin install skill-creator@claude-plugins-official`). 케이스는 각 skill 폴더의 `evals/evals.json`, 작업 결과는 skill 폴더 옆 `<이름>-workspace/`(gitignore)에 쌓인다. skill이 있을 때와 없을 때의 통과율·시간·토큰을 비교한다. (D3, R8) Python과 `claude` CLI가 필요하다.
  - skill을 만들 때 현실적인 테스트 프롬프트 2~3개를 함께 쓴다. 결과가 주관적인 `retro`·`handoff`는 케이스 1~2개로 가볍게 둔다. (R8)
  - **git 상태가 필요한 skill:** `check-spec`은 브랜치 이름과 `git diff`를, `handoff`·`consult`는 브랜치 이름을 입력으로 쓴다. skill-creator 형식에는 입력 파일(`files`)만 있고 git 상태를 준비하는 방법이 없다. (R8) 그래서 케이스마다 `evals/scaffold/<id>.sh`가 임시 git 저장소에 브랜치·작업 문서·커밋을 만들고, `core/scripts/run-skill-eval.sh`가 그 폴더에서 `claude -p`를 skill이 있을 때와 없을 때 한 번씩 실행해 결과를 남긴다. 실행 전 셋업 스크립트로 저장소를 만드는 방식은 공식 문서(D8 `scaffold_script`, E1 `git init` 뒤 실행), 평가 프레임워크(R15), 벤치마크(R16, R17), 공개 저장소(R10, R12)가 공통으로 쓴다. 판정은 사람이 `summary.md`의 기대 항목을 보고 한다.
  - **skill을 고치는 동안:** 로컬에서 skill-creator로 반복한다. skill을 고칠 때마다 테스트 케이스 전부를 다시 돌리고 사람이 결과를 검토한다. (D3, R8) 실제로 실패를 만날 때마다 케이스를 늘린다. (E1)
  - **하네스 저장소에 PR을 올릴 때와 매주 정기 실행:** GitHub Actions(`skill-eval.yml`)에서 `run-skill-eval.sh`로 eval한다. PR에서는 바뀐 skill만, 매주 실행에서는 모든 skill을 돌린다. 정기 자동 실행은 공식 문서 예시(Codex automations, 매일), 공개 저장소(gstack `evals-periodic.yml`, 매주 eval), 발표(Warp, 24시간마다)가 공통으로 쓰고, 주기는 출처마다 다르다. 매주는 사용자 결정이다(2026-12-01). Claude Code는 공식 npm 패키지로 설치한다. (D24) 인증은 로컬에서 `claude setup-token`으로 만든 1년짜리 OAuth 토큰을 `CLAUDE_CODE_OAUTH_TOKEN` 시크릿으로 둔다(구독 사용량을 씀). (D9, D23) PR과 정기 실행에서 바뀐 skill을 eval하는 방식은 공개 저장소에서도 쓴다. (R10, R5, R9)
    - skill-creator의 품질 eval은 대화하며 사람이 검토하는 흐름이라 통과·실패를 종료 코드로 돌려주지 않는다. `run-skill-eval.sh`도 판정하지 않는다. 그래서 CI eval은 PR을 막지 않고 결과를 artifact로 보고만 한다.
    - 워크플로는 저장소 변수 `SKILL_EVAL_ENABLED`가 `true`일 때만 실행한다. job의 `if`에 설정 변수를 쓰는 방식은 GitHub 공식 문서 예시와 같다. (G3)
    - 워크플로를 만들기 전에 로컬에서 `claude -p` 헤드리스 실행이 사람 입력 없이 끝나는지 먼저 확인한다.
    - `--bare`를 쓰지 않는다. bare 모드는 구독 로그인을 쓰지 않는다. `--max-turns`로 상한을 둔다. (D9)
    - 이 토큰은 만든 사람의 구독에 묶이고, 시크릿을 지워도 토큰 자체는 유효하다. 개인 저장소 하나에서만 쓴다. (D9)
- **하네스 평가 (`harness-evals/`):**
  - 선택 사항이다. 근거가 되는 연구도 제안일 뿐 검증된 개선이 아니라고 한다(P9). 하려면 끝난 실제 작업을 케이스로 두고(intent·spec·plan과 시작 커밋), 모델이나 하네스를 크게 바꿨을 때 `claude -p --permission-mode auto`로 다시 실행해 완료 기준 통과, 사람이 끼어든 횟수, 시간, 토큰을 비교한다. (P9, B11, D1, D9)
  - `autoCompactWindow` 500K와 기본값의 차이도 이때 함께 기록한다. 판정 기준은 두지 않는다.
- `claude plugin eval`은 plugin으로 묶은 skill을 평가하는 명령이라 이 구성에서는 쓰지 않는다. (D8)

---

## 5. 넣지 않는 것
- 항상 켜진 skill 라우터. 도구들이 이미 skill 설명을 보고 고른다. (R4)
- 역할 에이전트 수십 개, 모델 등급 라우팅, 비용 추적기, 대시보드. 무거운 하네스(R9, R10, R11)만 가진 것이다.
- skill·규칙 모음 통째 설치. (L3, R9) 설치 방법을 겹쳐 쓰는 것. skill과 훅이 중복된다. (R9, R11)
- 지침 파일의 아키텍처 설명, 대문자 강조, 서브에이전트 위임 지시. (D1)
- 자동으로 하네스를 고치는 학습 훅. 바뀐 내용이 특정 사례에만 맞춰지거나 일을 늘릴 수 있다. (P4, L4)
- 에이전트 혼자 쓰고 아무도 승인하지 않는 진행 파일. 진행 기록은 plan.md가 맡는다. (B6, S1)
- 사용자 메시지를 기록하는 `UserPromptSubmit` 훅. (사용자 결정. 플레이북에는 이 훅 이야기가 없다)
- 커밋마다 plan 수정을 요구하는 규칙과 plan.md 내용 형식 검사. 플레이북보다 강하다. (S1, R6)
- Antigravity 훅 연결층. compaction 이벤트가 없고 헤드리스 호출만 한다. (AG)
- 다른 에이전트 리뷰(`consult`)를 기본 흐름에 넣는 것. (D1, B7)
- `.claude/settings.json`에 대한 ask 규칙. 이미 보호 경로다. (D10)
- push 전 확인 ask 규칙. `/ship`·watch에는 걸리지 않고, 마지막 확인은 PR merge다. (D16)
- 형식 검사 실패 때 eval을 자동으로 다시 돌리는 장치, PR을 막는 CI eval. (D3, E1)
- 훅으로 compaction을 일으키는 장치. 공식적으로 불가능하다. (D7)

---

## 6. 적용 순서
1. `agent-harness` 저장소를 만들어 `~/agent-harness`에 clone한다. OS별 준비물을 설치한다(모든 OS: `git`, `jq`, Python·PyYAML / Linux·WSL2: `bubblewrap`, `socat` / Windows: Git for Windows). `install.sh --host claude`(필요하면 `codex`, `agy`도)를 실행한다. 하네스 저장소에 `git config core.hooksPath .githooks`를 설정한다.
2. `~/.claude/settings.json`에 auto 모드 기본값, deny 규칙, 샌드박스(`allowWrite`에 `~/agent-harness/.state`), `autoCompactWindow: 500000`, `showClearContextOnPlanAccept: true`, `permissions.additionalDirectories`에 `~/.sstack`, 훅(`PreCompact`, `SessionStart` `startup|compact|clear`, `PostToolUse` skill 검사)을 shell form으로 적는다. `~/.codex/config.toml`에 승인 정책과 `[hooks]` `SessionStart`를 적고 Codex `/hooks`에서 신뢰한다. `/compact`를 한 번 실행해 두 훅이 동작하는지, `/context all`로 지침이 로드되는지 확인한다.
3. 대상 repo 하나(원격과 CI가 있는 repo)에 AGENTS.md(+CLAUDE.md 한 줄, 작업 문서 규칙), deny 규칙, 조건부 포매터 훅, 조건부 Stop 훅, `.githooks/commit-msg`(실행 권한), `.gitattributes`, `.worktreeinclude`를 넣고, `.gitignore`에 `.claude/worktrees/`, `CLAUDE.local.md`, `.claude/settings.local.json`을 넣는다. 샌드박스 안에서 빌드와 테스트가 도는지, PR마다 테스트를 돌리는 CI와 필수 status check branch rule이 있는지, auto-merge가 꺼져 있는지 확인한다. 포매터·Stop 훅은 몇 초 안에 끝날 때만 둔다. 기본 브랜치가 `main`이 아니면 `git remote set-head origin -a`로 `origin/HEAD`를 맞춘다. 훅과 `check-spec`이 `origin/HEAD`가 없으면 `main`을 기본 브랜치로 본다.
4. 3단계 변경을 직접 커밋한다(규칙 파일은 `/ship`이 커밋하지 않는다). `git config core.hooksPath .githooks`는 사용자가 터미널에서 직접 실행한다. 샌드박스 안에서는 `.git/config`에 쓰지 못할 수 있다.
5. 구성 요소를 한 번에 모두 만든다: skill 5개(`spec`, `check-spec`, `handoff`, `retro`, `consult`)와 수동 skill의 `agents/openai.yaml`, skill별 `evals/evals.json`, `check-skill.py`와 하네스 저장소 pre-commit, `skill-eval.yml`(로컬 헤드리스 확인 뒤), `harness-evals/` 폴더. 구성 요소는 동작 방식만 다르다.
   - 설치하면 바로 계속 동작하는 것: 지침 파일, Claude Code 훅, Codex `SessionStart` 훅, commit-msg 훅(observe), 하네스 pre-commit, auto 모드·deny·샌드박스
   - 필요할 때 부르는 것: skill 5개, skill eval, 하네스 평가
   - 설정 하나로 켜는 것: commit-msg 훅의 enforce 모드(`git config harness.planSync enforce`). observe 기록으로 잘못 잡는 경우가 없는지 확인한 뒤 켠다. (A1)
6. 다 만든 하네스로 작업 하나를 끝까지 진행하며 사용 확인을 한다: 작업용 브랜치 → `spec`(intent·spec) → 같은 세션에서 plan mode(plan.md) → "Yes, clear context and …"로 승인하면 비워진 컨텍스트에서 plan 저장·커밋 뒤 구현 → `check-spec` → `/ship` → 사람이 merge. 진행하면서 다음을 확인한다.
   - compaction 뒤에도 intent가 유지되는가
   - plan이 정한 형식으로 쓰이고, 항목마다 테스트가 있으며, commit-msg 경고와 기록이 제대로 남는가
   - 병렬 항목이 worktree에서 앞 항목 결과를 보고, merge가 순서대로 되는가
   - `check-spec`이 새 컨텍스트에서 실행한 명령과 결과를 근거로 붙이는가
   - `/ship` watch가 시작되는가
   - `consult`가 샌드박스 설정으로 `codex exec`·`agy -p`를 부를 수 있는가(macOS·Linux)
   - plan을 "Yes, clear context and …"로 승인한 뒤 구현 모드로 넘어가는가
   - `--local` repo에서 Claude가 `~/.sstack/projects/<repo 키>/`의 작업 문서를 묻지 않고 읽고 쓰는가(`permissions.additionalDirectories`)
   - 사람이 몇 번 끼어들었는가
7. 사용 확인에서 걸리는 점은 `HARNESS_CHANGELOG.md`에 남기고, 4장의 시점에만 하네스를 고친다.

---

## 7. 쟁점별 확정 결론

| 쟁점 | 출처가 말하는 것 | 결론 | 추가로 넣을 것 |
|---|---|---|---|
| auto 모드와 고정 규칙 | Anthropic은 auto 모드가 사람의 승인보다 위험한 명령을 더 많이 잡는다고 본다(A5). HN과 논문은 결정적인 차단을 원한다(C2, P10). 공식 문서는 둘을 함께 쓰라고 한다(D1) | auto 모드를 항상 쓴다. 절대 안 되는 것은 deny 규칙과 샌드박스로 막는다 | `defaultMode: "auto"`를 `~/.claude/settings.json`에 고정(D4, D10). 샌드박스 밖 재시도 끄기(D12). 다른 에이전트 CLI는 `allowWrite`·`allowedDomains` 먼저, 안 되면 `excludedCommands`(D12) |
| 검증을 얼마나 할지 | Claude Code 팀은 여러 겹으로 검증하되 싼 검사를 먼저 돌린다(A1, A2). 과도한 필수 검증이 비용만 늘린다는 결과(B3, P4)가 있다 | 수정할 때 포매터(조건부), 턴이 끝날 때 빠른 검사(조건부), 항목이 끝날 때 항목 테스트, 작업이 끝날 때 `check-spec`에서 전체 테스트 한 번 | 포매터·Stop 훅은 몇 초 안에 끝나는 repo만(D1). 같은 검사 세 번 실패하면 멈춤(A1) |
| 모델이 잘하는 일을 하네스로 강제할지 | 공식 문서는 기본값을 믿고 "거의 항상" 지키는 것은 훅으로 옮기지 말라고 한다(D1). 강한 하네스에서는 지침 파일 이득이 없었다(B11). 과한 필수 검증과 지시가 비용만 늘렸다(B3, P4) | 공식 문서·논문 근거가 있을 때만 뺀다. 근거가 없으면 그대로 둔다 | 위임 지시, 구조 설명 빼기. 포매터 훅은 조건부. `/goal`은 지켜보지 않는 실행에서만(D1) |
| compaction 시점 | 1M 모델은 임계값이 성능에 뚜렷한 차이를 내지 않았다(P2). 요약을 거칠수록 규칙을 잃는다(P2). 기본값은 약 967K(D21). Claude Code 팀원은 300~400K부터 context rot을 말한다(R14) | `autoCompactWindow: 500000`(사용자 결정, 근거 없음). 작업 경계는 단계 전환 새 세션으로 처리. 상태는 intent·spec·plan에 | `PreCompact` 요약 항목 지정(D7, A8, O3). `SessionStart`(`compact`) 재주입(D7, D14). `/autocompact`로 모델별 값 저장하지 않기(D21) |
| 의도와 결정을 compaction 뒤에 어떻게 이어 갈지 | 요약은 작업 방식 지시와 범위 제외를 요구사항보다 약 6배 자주 잃었다(P2). 플레이북은 산출물을 커밋하고 다음 단계가 읽게 한다(S1). 아무것도 가리키지 않은 파일은 쓰이지 않았다(P4) | 대화에서 찾지 않고 문서를 기준으로 한다. 훅은 작업 이름 규칙으로 문서를 찾아 넣는 역할만 한다 | 한 세션(worktree)에는 작업 하나(D1). 훅은 입력의 `cwd`에서 git 실행(D15) |
| 작업 문서를 누가 만들지 | 플레이북은 에이전트 초안을 사람이 검토·승인한다(S1). 에이전트 혼자 만든 문서는 의도를 19.4%만 담았다(L1). 작은 작업은 첫 프롬프트로 충분하다(D1) | 하네스가 제안하고, 에이전트가 초안을 쓰고, 사용자가 승인한다. 여러 파일에 걸친 작업에서만 만든다 | `spec` skill 설명에 제안 조건 적기. 끝난 문서는 `archive/`로(R6) |
| plan 항목 크기 | 공개 저장소들은 "항목마다 자기 테스트로 확인되는 결과"를 기준으로 쓴다(R12, R4, R13, T9). 크기 숫자 기준은 공식 문서·논문에 없고 저장소 한 곳에만 있다(R4) | "항목마다 자기 테스트, 항목별 바뀌는 파일" 규칙만 AGENTS.md에 둔다 | 파일 수는 참고로만. 사람은 승인 때 테스트 유무만 본다 |
| plan과 구현의 동기화를 얼마나 강제할지 | 플레이북은 같은 커밋에서 plan.md를 고치고 훅을 고려하라고 한다(S1). Claude Code 팀은 새 게이트를 observe로 시작한다(A1). 공개 저장소는 커밋마다 막지 않는다(R6, R12) | 플레이북 규칙 그대로 둔다. 벗어날 때 기록 → 커밋 때 경고(observe) → 끝날 때 `check-spec`이 diff 대조 → PR에서 사람이 승인 | commit-msg 통과 조건은 `## 바뀌는 파일`·`## 결정·메모` 변경(체크박스만은 아님). enforce는 한 달 점검 때 repo별로 |
| 구현을 어떻게 나눌지(병렬) | 공식 문서는 독립 작업 동시 실행을 안내한다(D1, D19). 겹치는 작업의 병렬은 62%→16%(P12), Claude Code 동시 실행은 긴 과제에서만 나았다(P13). 공개 저장소 한 곳은 병렬 금지(R12) | 서브에이전트는 공식 문서가 말하는 경우에만. 기본 순차, 파일이 겹치지 않고 의존이 없는 항목만 병렬 | worktree 격리 지시는 두지 않음(`baseRef` 기본값). plan.md는 구현하는 세션만 |
| worktree 기준 | 기본값 `"fresh"`는 원격 기본 브랜치에서 시작, `"head"`는 진행 중인 작업을 다루는 서브에이전트 격리용(D15) | 기본값 `"fresh"`(사용자 결정 2026-12-02) | worktree는 동시에 여러 작업을 할 때만 |
| 같은 에이전트의 자기 검토 | 자기 검토는 숨은 결함을 더 찾지만 원래 작업의 성공률을 낮췄다(P8). 공식 문서는 작성 과정을 보지 않은 리뷰어를 권한다(D1) | 리뷰와 spec 대조 판단은 작업 대화를 보지 않은 새 컨텍스트에서. 리뷰어는 하나 | `check-spec`에 `context: fork`(D3). 리뷰는 `/ship` 안의 `/code-review`(D16, D17). 리뷰 반영 뒤 `check-spec` 재실행(P8) |
| 지침 파일이 도움이 되나 | 규칙 파일이 +7~14%p를 냈다는 결과(B1)와, 도구가 강한 하네스에서는 군더더기였다는 결과(B11)가 있다 | 둔다. 200줄 미만으로, 도구가 스스로 알아낼 수 없는 것만 적는다 | 정확한 명령과 "하지 말 것" 위주(B1, D2). 짧은 구조 지도를 권하는 의견(O1, T7)은 Claude Code 공식 문서(D1)를 따라 넣지 않는다 |
| 도구 중립 | 공개 저장소는 핵심을 도구와 무관하게 두고 설치·훅만 도구별로 나눈다(R1, R2, R4, R5, R10, R13). 훅 강제 수준은 도구마다 다르다(R10) | 핵심층 + 도구별 연결층 + `install.sh --host` | skill 본문에 도구 이름 쓰지 않기, 수동 전용 표시는 한 폴더에 함께(R10, R13). Antigravity는 skill·AGENTS.md만 |
| 다른 에이전트를 어떻게 쓸지 | 공개 저장소는 메인 도구의 skill이 다른 CLI를 헤드리스로 부른다(R10, R11). 같은 일을 다른 에이전트에 맡겨도 답이 나아지지 않는다(D1). 리뷰어 추가는 비용 5.55배(B7) | `consult` skill, 수동 전용, 기본 흐름 밖 | `codex exec` 기본 read-only(O8). 샌드박스 설정(3-5) |
| skill 검증과 평가 시점 | 공개 저장소는 SKILL.md를 커밋·PR 때 검증하고(R8, R9, R10, R5) 바뀐 skill을 PR·정기 실행으로 eval한다(R10, R5, R9). 공식 skill-creator는 고칠 때마다 다시 돌린다(D3). 빠른 검사 먼저, 무거운 검사는 위험을 줄일 때만(E1) | 형식 검사는 pre-commit과 `PostToolUse`. eval은 고치는 동안 로컬, PR·정기 실행은 GitHub Actions에서 구독 토큰으로 보고만 | `check-skill.py`(D3 한도). `CLAUDE_CODE_OAUTH_TOKEN`, `--bare` 금지, `--max-turns`(D9) |
| PR 단계 | 공식 `/ship`은 PR, 리뷰, watch를 맡고 merge는 사람이 한다(D16, A9) | Claude Code는 `check-spec` → `/ship`. 다른 도구는 `gh pr create` | watch를 막는 설정을 두지 않기, 필수 검사는 CI에(D16) |
| 서브에이전트를 얼마나 쓸지 | 무거운 하네스는 역할 에이전트를 수십 개 둔다(R9, R11). 공식 문서는 Claude가 스스로 위임한다고 한다(D1). 서브에이전트는 입출력이 분명한 작업에서만 도움이 됐다(B10) | 역할 에이전트를 만들지 않는다. 위임은 Claude가 스스로 판단한다(D1) | plan 항목은 입출력(파일·테스트)이 분명해 B10의 조건에 맞는다 |
| auto memory | auto memory는 강제되지 않는 컨텍스트이고 그 컴퓨터에만 남는다(D2) | 켜 둔다. 지켜야 하는 규칙은 AGENTS.md에 적는다 | `/memory`로 적힌 내용 확인, 틀린 것은 삭제(D2) |
| 하네스를 얼마나 갖출지 | 공식 문서는 기본값을 믿고 비용이 드러날 때만 바꾸라고 한다(D1). 맞는 하네스는 모델과 작업마다 다르다(P9) | skill 5개, Claude Code 훅 4종(`PostToolUse` SKILL.md 검사, `SessionStart`, `PreCompact`, repo마다 정하는 조건부 `Stop`), git 훅 2개(`commit-msg`, 하네스 저장소 `pre-commit`), 스크립트 8개(`session-start.sh`, `pre-compact.sh`, `commit-msg`, `check-skill.py`, `pre-commit`, `run-skill-eval.sh`, `work-docs.sh`, `audit-done.sh`)로 시작한다. 같은 실패가 반복될 때만 하나씩 더한다 | 더할 때마다 `HARNESS_CHANGELOG.md`에 기록(E1, G1). 한 달에 한 번 안 쓰는 것 빼기(T3, E3) |
| 개인 설정 배포 방식 | 공식 문서는 skill 폴더와 rules의 symlink를 지원한다(D2, D3, O5). plugin은 여러 repo에 같은 설정이 필요할 때 권한다(D5) | 핵심층은 symlink, 연결층 설정은 복사. 개인 범위로 충분하므로 plugin으로 만들지 않는다 | 설정 복사 전 `diff`(D4). Windows는 `mklink`(G2) |
| 개선 루프를 언제 돌릴지 | 공식 도구는 손으로 실행한다(D2, D3, R10). 회사 실무와 연구는 감지·제안을 자동화하고 적용은 사람이 리뷰한다(O4, B2, E2, E3). 자동 적용은 사례에 과하게 맞춰질 수 있다(P4, L1) | 점검과 적용은 손으로, 시점 알림만 자동으로 한다 | 완료 기준을 모두 통과하면 `check-spec`이 `retro`를 권함. `SessionStart`(`startup`) 훅이 다시 알리는 간격 1일 → 2일 → 7일(D7, R5, R10) |
| 지원 OS | 샌드박스는 macOS·Linux·WSL2에서만, Windows 훅은 Git Bash로 실행(D7, D12). native Windows는 `/ship` watch 없음(D16) | macOS, Linux, Windows(WSL2 포함). 훅은 같은 bash 스크립트 | `failIfUnavailable`은 OS별. Windows는 native 기준(샌드박스·watch 없음) |
| plan 승인 뒤 구현 시작 | 공식 설정 `showClearContextOnPlanAccept`는 승인과 함께 컨텍스트를 비우고 plan만으로 구현을 시작한다(D4). 플레이북은 승인된 plan을 `plan.md`로 커밋한다(S1). 공개 저장소도 plan을 파일로 저장하고 fresh 컨텍스트에서 실행한다(R9, R12) | 설정을 켜고 "Yes, clear context and …"로 승인한다. 비워진 세션이 먼저 plan을 `plan/<작업 이름>.md`로 저장·커밋한다 | AGENTS.md 작업 문서 규칙 두 줄(3-1) |
| fork 모드 | 기본으로 켜져 있고, fork는 대화 전체를 물려받는다(D19) | 기본값대로 둔다(항목별 서브에이전트 지시를 빼면서 끌 이유가 없어짐) | 없음 |
| eval 전 git 상태 | skill-creator 형식에는 입력 파일만 있다(R8). 실행 전 셋업 스크립트로 저장소를 만드는 방식은 공식 문서·평가 프레임워크·벤치마크·공개 저장소가 공통으로 쓴다(D8, E1, R15, R16, R17, R10, R12) | 케이스별 `evals/scaffold/<id>.sh`와 `run-skill-eval.sh` | CI도 같은 스크립트로 실행 |
| 설치 방식 | 공개 하네스는 plugin, `npx skills add`, 고정 위치 clone + 설치 스크립트를 쓴다(R4, R5, R10, R11, R12, R13). plugin은 사용자 설정을 담지 못한다(D25) | 고정 위치 clone + `install.sh --host` (gstack과 같은 방식, R10) | 백업은 `~/.agent-harness-backup/` |

---

## 8. 출처

로컬 경로 기준: `thin-harness/`. 논문은 저자 신뢰도를 확인했다(`credible-papers/_NOTES.md`, `bigtech-papers/_NOTES.md`, `notes/paper-credibility.md`). 이해충돌이 있는 논문은 표시하고 단독 근거로 쓰지 않는다. 검토 기록: `notes/design-review-fable.md`, `notes/review-precommit-sessionstart.md`, `notes/readiness-review-fable.md`, `notes/readiness-review-fable-2.md`, `notes/coverage-readiness-review-opus.md`, `notes/readiness-review-main-2026-12-01.md`, `notes/readiness-review-opus-3.md`, `notes/decision-review-opus-4.md`, `notes/decision-review-fable-5.md`, `notes/compaction-threshold.md`, `notes/provider-neutral-design.md`.

### 공식 문서 (Claude Code · Claude API, 2026-11~12 기준, `official-docs/`는 2026-12-01 내려받은 사본)
| 코드 | 문서 |
|---|---|
| D1 | Best practices — `blogs/2026-11-29_claude-code-docs_best-practices.md` |
| D2 | Memory (CLAUDE.md, rules, `@` import, AGENTS.md 로드 조건, symlink 편집) — `blogs/2026-11-30_claude-code-docs_memory.md` |
| D3 | Skills (`/skill-doctor`, `disable-model-invocation`, `context: fork`, 설명 1,536자, 500줄, compaction 뒤 5,000토큰, skill-creator, `/run-skill-generator`, `/verify` 기록) — `official-docs/skills.md` |
| D4 | Settings (범위, `/config`가 쓰는 파일) — `official-docs/settings.md`, `official-docs/settings-reference.md` |
| D5 | Features overview — `blogs/2026-11-25_claude-code-docs_features-overview.md` |
| D6 | Plugins — `blogs/2026-11-25_claude-code-docs_plugins.md` |
| D7 | Hooks reference (shell form, 기본 timeout, `SessionStart`·`PreCompact`·`PostCompact`, `PostToolUse` 종료 코드 2, 출력 10,000자) — `official-docs/hooks.md` |
| D8 | Plugin evals — https://code.claude.com/docs/en/plugin-evals |
| D9 | Headless·GitHub Actions·Authentication (`--bare`, `claude setup-token`, `CLAUDE_CODE_OAUTH_TOKEN`) — `official-docs/headless.md`, `official-docs/github-actions.md`, `official-docs/authentication.md` |
| D10 | Permission modes — `official-docs/permission-modes.md` |
| D11 | Configure auto mode — `official-docs/auto-mode-config.md`, `official-docs/permissions.md` |
| D12 | Sandboxing (`allowWrite`, `allowedDomains`, `excludedCommands`, `failIfUnavailable`) — `official-docs/sandboxing.md` |
| D13 | Claude API — Compaction at a token threshold — https://platform.claude.com/docs/en/build-with-claude/compaction-threshold |
| D14 | Automate actions with hooks — `official-docs/hooks-guide.md` |
| D15 | Worktrees (`claude -w`, `worktree.baseRef`, 서브에이전트 격리, `.worktreeinclude`, `index.lock`) — `official-docs/worktrees.md` |
| D16 | `/ship`·`/steward` — `official-docs/ship-command.md`, `official-docs/ship-command-troubleshooting.md` |
| D17 | Review code locally (`/code-review`) — `official-docs/code-review-local.md` |
| D18 | `/goal` — `official-docs/goal.md` |
| D19 | Subagents (`isolation: worktree`) — `official-docs/sub-agents.md`, dynamic workflows — `official-docs/workflows.md` |
| D21 | Model config (`autoCompactWindow`, 기본 임계값) — `official-docs/model-config.md` |
| D22 | Context window (compaction 뒤 다시 넣는 것) — `official-docs/context-window.md` |
| D23 | Costs (`/usage`, 구독 사용량) — `official-docs/costs.md` |
| D24 | Advanced setup (설치 명령, npm 패키지 `@anthropic-ai/claude-code`) — https://code.claude.com/docs/en/setup |
| D25 | Plugin manifest reference (`plugin.json` 필드) — https://code.claude.com/docs/en/plugins-reference |
| D26 | Commands (`/insights`) — `official-docs/commands.md` |
| D27 | Tools reference (`EnterPlanMode`, `ExitPlanMode`) — https://code.claude.com/docs/en/tools-reference |

### Anthropic · OpenAI · Google 자료
| 코드 | 자료 |
|---|---|
| S1 | The AI-native SDLC playbook (Louis Claxton, Anthropic, 2026-08-21) — https://claude.com/resources/articles/the-ai-native-sdlc-playbook |
| S2 | Claude Academy, The AI-native SDLC playbook: Capture intent — https://academy.claude.com/courses/ai-native-sdlc-playbook/capture-intent |
| A1 | How the Claude Code team thinks about verification (Addy Osmani, 2026-11-16) — `blogs/2026-11-16_claude-dev-addy-osmani_how-claude-code-team-thinks-about-verification.md` |
| A2 | How the Claude Code team does code review (2026-10-15) — `blogs/2026-10-15_claude-dev-osmani-lunt-wang_how-claude-code-team-does-code-review.md` |
| A5 | The enterprise guide to securing coding agents (2026-11-23) — `blogs/2026-11-23_claude-com_enterprise-guide-to-securing-coding-agents.md` |
| A6 | The components of agent memory (Lance Martin, 2026-11-06) — `blogs/2026-11-06_anthropic_components-of-agent-memory.md` |
| A7 | Effective context engineering for AI agents (Anthropic, 2025-09-29) — https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents |
| A8 | Claude Cookbook — Session memory compaction (2026-01-16) — https://platform.claude.com/cookbook/misc-session-memory-compaction |
| A9 | A practical guide to shipping with Claude Code (Addy Osmani, 2026-11-24) — `blogs/2026-11-24_claude-dev-addy-osmani_practical-guide-to-shipping-with-claude-code.md` |
| O1 | Inside the Codex sandbox (Michael Bolin, OpenAI, 2026-11-18) — `blogs/2026-11-18_openai-michael-bolin_inside-the-codex-sandbox.md` |
| O2 | Codex 공식 문서: Agent approvals & security, Auto-review — https://learn.chatgpt.com/docs/agent-approvals-security, https://learn.chatgpt.com/docs/sandboxing/auto-review |
| O3 | Codex compaction 프롬프트 — `repos/openai__codex` `codex-rs/prompts/templates/compact/prompt.md` |
| O4 | Codex app scheduled tasks — https://learn.chatgpt.com/docs/automations?surface=app, `notes/improvement-loop.md` |
| O5 | Codex 공식 문서: Skills (`$HOME/.agents/skills`, symlink, `agents/openai.yaml`) — `official-docs/codex-skills.txt` |
| O6 | Codex 공식 문서: Hooks (`SessionStart` `compact`, `PreCompact` stdout 무시, 출력 약 2,500토큰, `/hooks` 신뢰, `commandWindows`) — `official-docs/codex-hooks.txt` |
| O7 | Codex 공식 문서: AGENTS.md (루트→시작 폴더, 32 KiB) — `official-docs/codex-agents-md.txt` |
| O8 | Codex 공식 문서: Non-interactive (`codex exec` 기본 read-only) — `official-docs/codex-noninteractive.txt` |
| E1 | Testing Agent Skills Systematically with Evals (OpenAI, 2026-01-22) — https://developers.openai.com/blog/eval-skills |
| AG | Antigravity 공식 문서 요약(hooks, skills, rules, features; 원문이 아닌 요약본) — `official-docs/antigravity-docs-summary.md` |

### 그 밖의 블로그·문서
| 코드 | 글 |
|---|---|
| K1 | Are Harnesses Worth the Cost? (Naresh Jain, martinfowler.com, 2026-10-13; 측정 없이 제시한 권고) — `blogs/2026-10-13_martinfowler-naresh-jain_are-harnesses-worth-the-cost.md` |
| G1 | 하네스 수정 기록 실험 (이전 가이드 G1) — `../AI_NATIVE_CODING_AGENT_GUIDE.md` |
| G2 | Git for Windows: Symbolic links — `official-docs/gitforwindows-symbolic-links.html` |
| G3 | GitHub Actions 공식 문서: Workflow syntax(Windows에서 `shell: bash`는 Git for Windows bash), Variables(`if: vars.X == 'true'` 예시) — https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax, https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-variables |
| G4 | Python 공식 문서: Using Python on Windows (권장 명령 `python`, `python3`는 권장하지 않음) — https://docs.python.org/3/using/windows.html |
| G5 | MSYS2: Filesystem paths (인자 경로 변환과 `MSYS2_ARG_CONV_EXCL`) — https://www.msys2.org/docs/filesystem-paths/ |
| G6 | jq 공식 다운로드(Windows: winget·scoop·choco·바이너리), Git for Windows 번들 요청 거절 이슈 #2124·#3374 — https://jqlang.org/download/ |
| G7 | Microsoft Learn: Enable Developer Mode, CreateSymbolicLinkW(`SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE`) — https://learn.microsoft.com/en-us/windows/advanced-settings/developer-mode |
| G8 | Addy Osmani, Audit your Agent files (2026-08-27) — https://addyosmani.com/blog/audit-your-agent-files/ |
| G9 | git 공식 문서: gitignore (`$GIT_COMMON_DIR/info/exclude`는 한 사용자의 작업 방식용 패턴, 모든 worktree에 적용), git-config `core.hooksPath` — https://git-scm.com/docs/gitignore, https://git-scm.com/docs/git-config |

### 빅테크 저자 논문 (`bigtech-papers/`)
| 코드 | 논문 |
|---|---|
| B1 | 2604.11088 Guardrails Beat Guidance (AWS) |
| B2 | 2610.22732 TokenEconomizer (Microsoft Research) |
| B3 | 2608.11888 Agent Skills Can Be Harmful (Microsoft Research) |
| B4 | 2608.00267 LoopsBench (Microsoft) |
| B5 | 2610.26632 When the harness decides success (Microsoft) |
| B6 | 2611.25760 Unfaithful work reports (Microsoft) |
| B7 | 2610.13668 Code review agents (Microsoft) |
| B8 | 2611.22525 When Agent Skills Go Stale (AWS) |
| B9 | Measuring agent autonomy (Anthropic 연구 보고서) |
| B10 | 2609.09233 Subagents vs Agent Skills (Microsoft Research) |
| B11 | 2604.01527 REAP (Meta) |

### 저자 신뢰도를 확인한 논문 (2026-10-01 이후, `credible-papers/`, `papers/`, `../papers/`)
| 코드 | 논문 |
|---|---|
| P1 | 2610.06193 SWE-CC 정책 준수 (SMU) |
| P2 | 2610.31778 compaction-friendly benchmarks (Tübingen: Andriushchenko, Bethge) |
| P3 | 2610.31710 Compact-Bench (USTC) |
| P4 | 2610.34938 harness-retro (Treude, Baltes) |
| P5 | 2610.18206 SWE misbehavior boundaries (NUS) |
| P6 | 2610.17616 StateHarness (Notre Dame) |
| P7 | 2611.36197 Waypoint plan review (TUM) |
| P8 | 2611.01181 Foresight-SWE (NYU·Princeton·Stanford) |
| P9 | 2610.00917 Model–harness fit (NTU) |
| P10 | 2610.22987 Allow-rule privilege escalation (NUS) |
| P11 | 2610.40753 CAPER (SMU) |
| P12 | 2611.00314 ParallACT (UT Austin) |
| P13 | 2610.10263 Dynamic concurrency in long-horizon coding (Nanjing Univ.·UIUC) — `../papers/2610.10263.md` |
| L1 | 2611.02383 지침 파일 템플릿 (Windsor) |
| L2 | 2611.04367 규칙 문구와 준수율 (NAIST) |
| L3 | 2610.11647 skill 충돌 (UNSW) |
| L4 | 2611.09802 낡은 지침 파일 (NCSU) — `../papers/` |
| L5 | 2611.04456 skill의 변화 (저장대·HKUST) |
| L6 | 2611.33480 Context health (DX, 이해충돌 있음, 단독 근거로 쓰지 않음) |
| L7 | 2611.32195 권한 응답이 정책을 바꾸는 문제 (UTS·NUS) |

### 발표 (`transcripts/`, 이전 조사 `../transcripts/`)
| 코드 | 발표 |
|---|---|
| T1 | Gui Ferreira, What Claude Code Can Do That You Haven't Tried (NDC Oslo, 2026-10-28) — `P3TCZ2xrvbo.md` |
| T2 | Lauren Tan, All Code Is Slop (Except Mine) (2026-11-14) — `O_zcc6Xl12g.md` |
| T3 | Lance Martin (Anthropic), Your Old Prompts Are Making Claude Worse (2026-11-06) — `ys6YQ2yfBpM.md` |
| T4 | Steve Yegge, Software Factories (2026-11-24) — `SRhXgeNluIk.md` |
| T5 | Ryan Carson, How One Founder Manages 20 AI Coding Agents (2026-11-09) — `BTtyguoPvBU.md` |
| T6 | Matt Pocock · Mario Zechner · Armin Ronacher (2026-11-16) — `ZBTegd8DUZM.md` |
| T7 | Legare Kerrison (IBM), Context-Aware Coding (2026-11-02) — `EkdIZXDnRK8.md` |
| T9 | Lydia Hallie (Anthropic), Rethinking Claude Code Best Practices (2026-11-11) — `../transcripts/vlfCjWuv4es.md` |
| E2 | Warp 발표의 skill 점검 루프 — `../transcripts/pz74r-4dGfQ.md` |
| E3 | Cursor 발표의 guardrail 제거 — `../transcripts/7Y4sbZgBdnc.md` |

### 공개 저장소 (`repos/`, stars 1k 이상)
| 코드 | 저장소 |
|---|---|
| R1 | t3dotgg/tstack |
| R2 | michaelshimeles/rstack |
| R3 | benjitaylor/skills |
| R4 | addyosmani/agent-skills (`planning-and-task-breakdown` 크기 표, `spec-driven-development`) |
| R5 | OthmanAdi/planning-with-files (`systemMessage` 표시, 포인터 파일 문제 #240, Git Bash 훅 지연 v3.17.0, `tests/test_skill_frontmatter_valid.py`, `skill-review.yml`) |
| R6 | Fission-AI/OpenSpec (계획·구현 일치 확인은 권고, 항목 체크, 브랜치와 change 폴더 이름, archive) |
| R7 | openai/codex |
| R8 | anthropics/claude-plugins-official (skill-creator `quick_validate.py`·`package_skill.py`, `validate-frontmatter.ts`), anthropics/claude-code, champion-kit `routines` (매달 stale guidance check) |
| R9 | affaan-m/ECC (경고 사항, `validate-skills.js`, `taste-skills.yml`), `config-gc` (약 30일 주기 설정 점검) |
| R10 | garrytan/gstack (`--host` 설치, `/codex`, `evals.yml`·`evals-periodic.yml`, "Earn Its Place"), mattpocock/skills (`/retro`, `check-frontmatter.mjs`, 수동 표시를 한 폴더에) |
| R11 | Yeachan-Heo/oh-my-claudecode (경고 사항, `sdd` 브랜치 기반 spec 폴더, `ask`, `team` worktree merge) |
| R12 | obra/superpowers (결정 ledger, `subagent-driven-development`, `writing-plans` 항목 크기, `executing-plans` 체크, `using-git-worktrees`) |
| R13 | cursor/plugins (pstack 원본, Claude Code 대응표, `principle-sequence-verifiable-units`), backnotprop/pstack (도구 중립 미러, `agents/openai.yaml`) |
| R14 | shanraisshan/claude-code-best-practice (Thariq의 세션 관리 글 사본 `tips/claude-thariq-tips-16-apr-26.md`) |
| R15 | UKGovernmentBEIS/inspect_ai (`Sample`의 `files`·`setup` 스크립트) — docs/sandboxing.qmd, docs/datasets.qmd |
| R16 | SWE-bench (`git clone` 뒤 `base_commit`으로 reset) — swebench/image_builder/docker_utils.py |
| R17 | laude-institute/terminal-bench (task별 셋업 스크립트로 git 상태 생성) — original-tasks/git-leak-recovery/challenge-setup.sh |
| R18 | typicode/husky (`index.js`가 `core.hooksPath`를 덮어씀), pre-commit (`install_uninstall.py`: `core.hooksPath`가 있으면 설치 거부), evilmartians/lefthook (`internal/command/install.go`) |
| R19 | github/spec-kit (`scripts/bash/common.sh`: `.specify`를 프로젝트 표시로 위로 올라가며 찾음) — https://github.com/github/spec-kit |

### 커뮤니티 (`community/`)
| 코드 | 스레드 |
|---|---|
| C1 | Ask HN: What's your current AI agentic setup? (2026-11-04, 573점) |
| C2 | Claude Code "Don't Ask Again" exposes passwords (2026-11-07, 629점) |
