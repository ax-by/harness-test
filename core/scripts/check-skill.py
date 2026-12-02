#!/usr/bin/env python3
"""SKILL.md 형식·분량 검사.

검사 기준(출처):
- skill-creator scripts/quick_validate.py: frontmatter, YAML, name·description, name 형식·64자,
  description 꺾쇠 금지·1,024자, compatibility 500자. 허용 키 목록 검사는 따르지 않는다
  (Claude Code 공식 필드 disable-model-invocation, when_to_use, context를 막기 때문).
- Claude Code skills 문서: description + when_to_use는 1,536자에서 잘림(실패), SKILL.md 500줄 미만 권장(경고).

사용:
  check-skill.py <SKILL.md 또는 skill 폴더> ...   실패가 있으면 종료 코드 1 (git pre-commit)
  check-skill.py --hook                           PostToolUse 입력(stdin JSON)의 파일이 SKILL.md일 때만 검사,
                                                  실패가 있으면 stderr와 종료 코드 2 (Claude에게 보임)
"""
import json
import re
import sys
from pathlib import Path

try:
    import yaml
except ImportError:  # skill-creator와 같은 의존성(PyYAML)
    print("check-skill: PyYAML이 필요하다 (pip install pyyaml)", file=sys.stderr)
    sys.exit(1)


def check(path: Path):
    errors, warnings = [], []
    text = path.read_text(encoding="utf-8")
    m = re.match(r"^---\r?\n(.*?)\r?\n---\r?\n?(.*)$", text, re.DOTALL)
    if not m:
        return ["YAML frontmatter가 없거나 형식이 잘못됐다"], warnings
    try:
        fm = yaml.safe_load(m.group(1))
    except yaml.YAMLError as e:
        return [f"frontmatter YAML 오류: {e}"], warnings
    if not isinstance(fm, dict):
        return ["frontmatter는 YAML 사전이어야 한다"], warnings

    name, desc = fm.get("name"), fm.get("description")
    if not isinstance(name, str) or not name.strip():
        errors.append("name이 없거나 문자열이 아니다")
    else:
        name = name.strip()
        if not re.match(r"^[a-z0-9-]+$", name) or name.startswith("-") or name.endswith("-") or "--" in name:
            errors.append(f"name '{name}'은 소문자·숫자·하이픈만 쓰고, 하이픈으로 시작·끝나거나 연속되면 안 된다")
        if len(name) > 64:
            errors.append(f"name이 {len(name)}자다 (최대 64자)")
    if not isinstance(desc, str) or not desc.strip():
        errors.append("description이 없거나 문자열이 아니다")
    else:
        desc = desc.strip()
        if "<" in desc or ">" in desc:
            warnings.append("description의 꺾쇠(< >)는 &lt; &gt;로 표시된다")
        if len(desc) > 1024:
            warnings.append(f"description이 {len(desc)}자다 (skill-creator 패키징 기준 1,024자)")
        when = fm.get("when_to_use") or ""
        total = len(desc) + len(str(when).strip())
        if total > 1536:
            errors.append(f"description + when_to_use가 {total}자다 (1,536자를 넘으면 skill 목록에서 잘린다)")
    comp = fm.get("compatibility")
    if comp and len(str(comp)) > 500:
        errors.append(f"compatibility가 {len(str(comp))}자다 (최대 500자)")

    lines = text.count("\n") + 1
    if lines >= 500:
        warnings.append(f"SKILL.md가 {lines}줄이다 (500줄 미만 권장, 자세한 내용은 별도 파일로)")
    return errors, warnings


def targets_from_args(args):
    for a in args:
        p = Path(a)
        yield p / "SKILL.md" if p.is_dir() else p


def report(paths):
    failed = False
    out = []
    for p in paths:
        if p.name != "SKILL.md" or not p.is_file():
            continue
        errors, warnings = check(p)
        out += [f"{p}: 오류: {e}" for e in errors] + [f"{p}: 경고: {w}" for w in warnings]
        failed |= bool(errors)
    return failed, out


def main():
    for stream in (sys.stdin, sys.stdout, sys.stderr):   # Windows는 파이프를 시스템 코드 페이지(cp949 등)로 다룬다
        try:
            stream.reconfigure(encoding="utf-8")
        except (AttributeError, ValueError):
            pass
    if sys.argv[1:] == ["--hook"]:
        try:
            data = json.load(sys.stdin)
        except json.JSONDecodeError:
            sys.exit(0)
        fp = (data.get("tool_input") or {}).get("file_path") or ""
        if not fp.endswith("SKILL.md"):
            sys.exit(0)
        failed, out = report([Path(fp)])
        if out:
            print("\n".join(out), file=sys.stderr)
        sys.exit(2 if out else 0)  # 경고도 Claude에게 보이도록 2. PostToolUse는 이미 실행된 편집을 되돌리지 않는다
    failed, out = report(targets_from_args(sys.argv[1:]))
    if out:
        print("\n".join(out), file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
