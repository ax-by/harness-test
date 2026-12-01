#!/usr/bin/env bash
# install.sh --host claude|codex|agy [--yes]
# 핵심층(core/)은 도구의 위치로 symlink하고, 연결층 설정(hosts/)은 복사한다.
#   --yes  기존 설정 파일과 다르면 diff를 보여 준 뒤 백업하고 덮어쓴다.
#          없으면 덮어쓰지 않고 옆에 <파일>.harness-new 로 둔다.
# 백업은 ~/.agent-harness-backup/<시각>/ 아래에 홈 기준 경로 그대로 둔다(skill 폴더 안에 두면 skill로 로드될 수 있음).
set -u

host=""; yes=""
while [ $# -gt 0 ]; do
  case "$1" in
    --host) [ $# -ge 2 ] || { echo "사용법: ./install.sh --host claude|codex|agy [--yes]" >&2; exit 1; }; host=$2; shift 2 ;;
    --yes) yes=1; shift ;;
    -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
    *) echo "알 수 없는 인자: $1" >&2; exit 1 ;;
  esac
done
case "$host" in claude|codex|agy) ;; *) echo "사용법: ./install.sh --host claude|codex|agy [--yes]" >&2; exit 1 ;; esac

H=$(cd "$(dirname "$0")" && pwd -P)
ts=$(date +%Y%m%d%H%M%S)
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) win=1 ;; *) win="" ;; esac

for c in git jq; do
  command -v "$c" >/dev/null && continue
  echo "$c 가 필요하다." >&2
  [ "$c" = jq ] && [ -n "$win" ] && echo "Windows: winget install jqlang.jq (또는 scoop install jq, choco install jq). Git for Windows에는 jq가 들어 있지 않다." >&2
  exit 1
done
[ "$(cd "$HOME/agent-harness" 2>/dev/null && pwd -P)" = "$H" ] || echo "주의: 하네스가 $H 에 있다. session-start.sh의 점검 알림은 ~/agent-harness/.last-audit 를 읽는다."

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
    tmp=$(mktemp)
    jq --arg py "${py:-python3}" --argjson win "$([ -n "$win" ] && echo true || echo false)" '
      (if $win then .sandbox.failIfUnavailable = false else . end)
      | .hooks.PostToolUse[0].hooks[].command |= sub("^python3 "; $py + " ")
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
if [ -f "$H/.last-audit" ] && [ "$(grep -c . "$H/.last-audit")" -lt 2 ]; then
  echo "  .last-audit 둘째 줄부터 지금 쓰는 모델 식별자(예: claude-opus-5-5)를 적는다. 적기 전까지 점검 알림이 1일, 2일, 그 뒤 7일 간격으로 뜬다."
fi
echo "완료."
