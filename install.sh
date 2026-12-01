#!/usr/bin/env bash
# install.sh --host claude|codex|agy [--yes]   컴퓨터에 설치한다(도구마다 한 번).
# install.sh --project [--local]              지금 있는 git repo에 적용한다(repo마다 한 번).
# 핵심층(core/)은 도구의 위치로 symlink하고, 연결층 설정(hosts/)은 복사한다.
#   --yes    기존 설정 파일과 다르면 diff를 보여 준 뒤 백업하고 덮어쓴다.
#            없으면 덮어쓰지 않고 옆에 <파일>.harness-new 로 둔다.
#   --project          repo에 커밋할 파일을 만든다. 나만 쓰는 repo나 팀이 하네스 사용에 합의한 repo에 쓴다.
#   --project --local  repo에 아무것도 커밋하지 않는다. 여러 사람이 쓰는데 팀이 합의하지 않은 repo에 쓴다.
#                      작업 문서는 repo 밖 ~/.sstack/projects/<repo 키>/에 둔다.
# 백업은 ~/.agent-harness-backup/<시각>/ 아래에 홈 기준 경로 그대로 둔다(skill 폴더 안에 두면 skill로 로드될 수 있음).
set -u

usage() { echo "사용법: ./install.sh --host claude|codex|agy [--yes]  또는  ./install.sh --project [--local]" >&2; exit 1; }
host=""; yes=""; project=""; local_mode=""
while [ $# -gt 0 ]; do
  case "$1" in
    --host) [ $# -ge 2 ] || usage; host=$2; shift 2 ;;
    --yes) yes=1; shift ;;
    --project) project=1; shift ;;
    --local) local_mode=1; shift ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "알 수 없는 인자: $1" >&2; usage ;;
  esac
done
if [ -n "$project" ]; then [ -z "$host" ] || usage
elif [ -n "$local_mode" ]; then echo "--local은 --project와 함께 쓴다." >&2; usage
else case "$host" in claude|codex|agy) ;; *) usage ;; esac; fi

H=$(cd "$(dirname "$0")" && pwd -P)
ts=$(date +%Y%m%d%H%M%S)
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) win=1 ;; *) win="" ;; esac

for c in git jq; do
  command -v "$c" >/dev/null && continue
  echo "$c 가 필요하다." >&2
  [ "$c" = jq ] && [ -n "$win" ] && echo "Windows: winget install jqlang.jq (또는 scoop install jq, choco install jq). Git for Windows에는 jq가 들어 있지 않다." >&2
  exit 1
done
[ "$(cd "$HOME/agent-harness" 2>/dev/null && pwd -P)" = "$H" ] || echo "주의: 하네스가 $H 에 있다. session-start.sh의 점검 알림은 ~/agent-harness/.state/ 를 쓴다."

backup() {   # 기존 파일·폴더를 ~/.agent-harness-backup/<시각>/<홈 기준 경로>로 옮긴다
  rel=${1#"$HOME"/}; b="$HOME/.agent-harness-backup/$ts/$rel"
  mkdir -p "$(dirname "$b")"; mv "$1" "$b"; echo "  백업: $b"
}
wincmd() { MSYS2_ARG_CONV_EXCL='*' cmd /c "$@"; }   # Git Bash가 /c·/d 같은 인자를 경로로 바꾸지 않게 한다

# 링크 만들기: 대상이 링크면 바꾸고, 링크가 아닌 파일·폴더면 백업한 뒤 만든다.
link() {
  src=$1; dst=$2
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ]; then
    rm -f "$dst" 2>/dev/null || { [ -n "$win" ] && wincmd rmdir "$(cygpath -w "$dst")" >/dev/null; }
  elif [ -e "$dst" ]; then
    backup "$dst"
  fi
  if [ -n "$win" ]; then
    # Git Bash의 ln -s는 복사를 만든다. mklink에는 개발자 모드, 관리자 권한, "Create symbolic links" 권한 중 하나가 필요하다.
    if [ -d "$src" ]; then wincmd mklink /d "$(cygpath -w "$dst")" "$(cygpath -w "$src")" >/dev/null
    else wincmd mklink "$(cygpath -w "$dst")" "$(cygpath -w "$src")" >/dev/null; fi \
      || { echo "mklink 실패: $dst (개발자 모드를 켜거나 관리자 권한으로 실행)" >&2; exit 1; }
  else
    ln -s "$src" "$dst"
  fi
  echo "  링크: $dst → $src"
}

# 설정 복사: 같으면 건너뛰고, 다르면 diff를 보여 준다.
copy_config() {
  src=$1; dst=$2
  mkdir -p "$(dirname "$dst")"
  if [ ! -e "$dst" ]; then cp "$src" "$dst"; echo "  복사: $dst"; return; fi
  if cmp -s "$src" "$dst"; then echo "  같음: $dst"; return; fi
  echo "  다름: $dst (- 지금 파일, + 하네스 기준본)"
  diff -u "$dst" "$src" | sed 's/^/    /'
  if [ -n "$yes" ]; then
    backup "$dst"; cp "$src" "$dst"; rm -f "$dst.harness-new"; echo "  덮어씀: $dst"
  else
    cp "$src" "$dst.harness-new"
    echo "  덮어쓰지 않았다. 지금 파일에서 지킬 값을 하네스 기준본에 옮긴 뒤 --yes로 다시 실행하거나, $dst.harness-new 를 보고 직접 합친다."
  fi
}

link_skills() {
  dir=$1
  for s in "$H"/core/skills/*/; do s=${s%/}; link "$s" "$dir/$(basename "$s")"; done
}

# repo에 적용: 지금 폴더의 git repo에 작업 문서 폴더와 repo 파일을 만든다. 이미 있는 파일은 덮어쓰지 않는다.
add_lines() {   # $1 파일에 나머지 인자 줄 중 없는 줄만 더한다(다시 실행해도 결과가 같다)
  f=$1; shift; mkdir -p "$(dirname "$f")"; [ -e "$f" ] || : > "$f"
  for l in "$@"; do
    l=${l%$'\r'}   # Windows에서 CRLF로 체크아웃된 템플릿·대상 파일도 같은 줄로 본다
    tr -d '\r' < "$f" | grep -qxF -- "$l" && continue
    [ -s "$f" ] && [ -n "$(tail -c1 "$f")" ] && echo >> "$f"
    echo "$l" >> "$f"; echo "  추가: $f ← $l"
  done
}
if [ -n "$project" ]; then
  root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "git repo 안에서 실행한다." >&2; exit 1; }
  T="$H/core/templates/project"
  if [ -n "$local_mode" ]; then
    [ -f "$root/.sstack" ] && { echo "이 repo에는 이미 .sstack이 있어 repo에 커밋하는 방식(--project)으로 동작한다." >&2; exit 1; }
    base=$(bash "$H/core/scripts/work-docs.sh" --local-path "$root") || exit 1
    echo "[repo 적용, 커밋 없음] $root"
    mkdir -p "$base/intent" "$base/spec" "$base/plan" "$base/archive" && echo "  작업 문서 폴더: $base"
    excl="$(cd "$root" && cd "$(git rev-parse --git-common-dir)" && pwd -P)/info/exclude"
    add_lines "$excl" ".claude/worktrees/"
    echo "  repo에 만든 파일이 없다. 작업 규칙은 사용자 지침(~/.claude/CLAUDE.md, ~/.codex/AGENTS.md)에 있고, commit-msg 훅은 쓰지 않는다."
    echo "완료."; exit 0
  fi
  echo "[repo 적용, 커밋 대상] $root"
  cd "$root" || exit 1
  [ -e .sstack ] || { echo "sstack을 적용한 repo다(install.sh --project). 작업 문서(intent/·spec/·plan/·archive/)는 이 repo 루트에 두고 커밋한다." > .sstack; echo "  만듦: .sstack (sstack 적용 표시. 커밋해야 worktree에서도 repo 모드로 동작한다)"; }
  if [ -e AGENTS.md ]; then echo "  있음: AGENTS.md (그대로 둔다)"; else cp "$T/AGENTS.md" AGENTS.md; echo "  만듦: AGENTS.md (명령어·주의할 점을 채운다)"; fi
  if [ ! -e CLAUDE.md ]; then cp "$T/CLAUDE.md" CLAUDE.md; echo "  만듦: CLAUDE.md"
  elif ! grep -qx '@AGENTS.md' CLAUDE.md; then echo "  있음: CLAUDE.md 에 @AGENTS.md 줄이 없다. CLAUDE.md가 있으면 Claude Code는 AGENTS.md를 직접 읽지 않으므로 이 줄을 더한다."
  else echo "  있음: CLAUDE.md"; fi
  if [ -e .claude/settings.json ]; then echo "  있음: .claude/settings.json (그대로 둔다)"; else mkdir -p .claude; cp "$T/claude/settings.json" .claude/settings.json; echo "  만듦: .claude/settings.json"; fi
  while IFS= read -r l; do [ -n "$l" ] && add_lines .gitignore "$l"; done < "$T/gitignore"
  while IFS= read -r l; do [ -n "$l" ] && add_lines .gitattributes "$l"; done < "$T/gitattributes"
  while IFS= read -r l; do [ -n "$l" ] && add_lines .worktreeinclude "$l"; done < "$T/worktreeinclude"
  # commit-msg 훅: 다른 훅 관리 도구(husky, pre-commit, lefthook)도 core.hooksPath를 쓰므로 있으면 건드리지 않는다.
  hp=$(git config --get core.hooksPath)
  if { [ -n "$hp" ] && [ "$hp" != .githooks ]; } || [ -d .husky ] || [ -e .pre-commit-config.yaml ] || ls lefthook.y*ml .lefthook.y*ml >/dev/null 2>&1; then
    echo "  건너뜀: commit-msg 훅. 이 repo는 다른 훅 관리 도구나 core.hooksPath(${hp:-없음})를 쓴다. plan 대조는 check-spec이 한다."
  else
    mkdir -p .githooks; cp "$H/core/git-hooks/commit-msg" .githooks/commit-msg; chmod +x .githooks/commit-msg
    git config core.hooksPath .githooks && echo "  commit-msg 훅: .githooks/commit-msg (core.hooksPath는 커밋되지 않아 clone마다 이 명령을 다시 실행한다)"
    hookx="git update-index --chmod=+x .githooks/commit-msg; "
  fi
  if git remote | grep -q . && [ -z "$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)" ]; then echo "  origin/HEAD가 없다: git remote set-head origin -a"; fi
  echo "  만든 파일을 확인하고 커밋한다: git add -A; ${hookx:-}git commit -m \"Add sstack project files\""
  echo "완료."; exit 0
fi

# Windows: 아무것도 건드리기 전에 symlink를 만들 수 있는지 확인한다(실패하면 기존 파일을 지운 뒤 멈추는 일을 막음).
if [ -n "$win" ]; then
  t=$(mktemp -d); mkdir "$t/src"
  if ! wincmd mklink /d "$(cygpath -w "$t/link")" "$(cygpath -w "$t/src")" >/dev/null 2>&1; then
    rm -rf "$t"; echo "symlink를 만들 수 없다. 개발자 모드를 켜거나(설정 > 시스템 > 고급 > For developers) Git Bash를 관리자 권한으로 실행한다." >&2; exit 1
  fi
  wincmd rmdir "$(cygpath -w "$t/link")" >/dev/null 2>&1; rm -rf "$t"
fi

echo "[$host] 설치 (하네스: $H)"
case "$host" in
  claude)
    link "$H/core/AGENTS.md" "$HOME/.claude/CLAUDE.md"
    link_skills "$HOME/.claude/skills"
    for r in "$H"/hosts/claude/rules/*.md; do [ -e "$r" ] && link "$r" "$HOME/.claude/rules/$(basename "$r")"; done
    link "$H/core/hooks/session-start.sh" "$HOME/.claude/hooks/session-start.sh"
    link "$H/core/hooks/pre-compact.sh"   "$HOME/.claude/hooks/pre-compact.sh"
    link "$H/core/scripts/check-skill.py" "$HOME/.claude/hooks/check-skill.py"
    # OS·Python에 맞춘 settings.json을 만든 뒤 복사한다.
    py=""
    for c in python3 python; do "$c" -c 'import yaml' >/dev/null 2>&1 && { py=$c; break; }; done
    [ -n "$py" ] || echo "주의: PyYAML이 있는 Python을 찾지 못했다. skill 검사 훅이 동작하지 않는다 (python -m pip install pyyaml)." >&2
    # --local repo의 작업 문서 폴더(~/.sstack)를 작업 폴더 밖 접근 허용 목록에 둔다. 경로는 이 컴퓨터의 절대 경로로 적는다.
    mkdir -p "$HOME/.sstack/projects"; sd="$HOME/.sstack"; [ -n "$win" ] && sd=$(cygpath -m "$sd")
    tmp=$(mktemp)
    jq --arg py "${py:-python3}" --arg sd "$sd" --argjson win "$([ -n "$win" ] && echo true || echo false)" '
      (if $win then .sandbox.failIfUnavailable = false else . end)
      | .hooks.PostToolUse[0].hooks[].command |= sub("^python3 "; $py + " ")
      | .permissions.additionalDirectories = [$sd]
    ' "$H/hosts/claude/settings.json" > "$tmp"
    copy_config "$tmp" "$HOME/.claude/settings.json"; rm -f "$tmp"
    [ -n "$win" ] && echo "  native Windows: 샌드박스가 없으므로 sandbox.failIfUnavailable 을 false로 넣었다."
    ;;
  codex)
    link "$H/core/AGENTS.md" "$HOME/.codex/AGENTS.md"
    link_skills "$HOME/.agents/skills"
    link "$H/core/hooks/session-start.sh" "$HOME/.codex/hooks/session-start.sh"
    copy_config "$H/hosts/codex/config.toml" "$HOME/.codex/config.toml"
    echo "  Codex를 열고 /hooks 에서 SessionStart 훅을 신뢰해야 실행된다."
    ;;
  agy)
    link "$H/core/AGENTS.md" "$HOME/.gemini/AGENTS.md"
    link_skills "$HOME/.gemini/config/skills"
    echo "  Antigravity에는 훅을 연결하지 않는다(compaction 이벤트 없음)."
    ;;
esac

git -C "$H" config core.hooksPath .githooks && echo "  하네스 저장소 git 훅: .githooks"
mkdir -p "$H/.state"   # 점검 상태 폴더. Linux 샌드박스의 allowWrite는 있는 경로에만 적용된다
echo "완료."
