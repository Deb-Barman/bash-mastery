#!/usr/bin/env python3
"""Lesson 1 - The Claude loop in Python.

explore -> plan -> edit -> run -> verify -> report
Usage: python3 Code.py DEMO_DIR
"""
import subprocess
import sys
from pathlib import Path


def explore(demo: Path) -> list[str]:
    """Look before you touch: what is already here?"""
    return sorted(p.name for p in demo.iterdir())


def edit(demo: Path) -> Path:
    """Write a small program. Path.write_text is the Python twin of cat > file."""
    target = demo / "square.py"
    target.write_text(
        "import sys\n"
        "n = int(sys.argv[1])\n"
        "print(n * n)\n",
        encoding="utf-8",
    )
    return target


def run(script: Path, arg: str) -> subprocess.CompletedProcess:
    """Run what you just wrote. A list (not a string) means no shell is involved."""
    return subprocess.run(
        [sys.executable, str(script), arg],
        check=False,
        capture_output=True,
        text=True,
        timeout=10,
    )


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: Code.py DEMO_DIR", file=sys.stderr)
        return 2
    demo = Path(sys.argv[1])
    report: list[tuple[str, str]] = []

    before = explore(demo)
    report.append(("explore", f"{len(before)} files before"))

    plan = ["write square.py", "run it with 7", "expect 49"]
    report.append(("plan", " -> ".join(plan)))

    script = edit(demo)
    report.append(("edit", f"wrote {script.name} ({script.stat().st_size} bytes)"))

    result = run(script, "7")
    report.append(("run", f"exit code {result.returncode}"))

    ok = result.returncode == 0 and result.stdout.strip() == "49"
    report.append(("verify", "PASS (got 49)" if ok else f"FAIL (got {result.stdout!r})"))

    width = max(len(step) for step, _ in report)
    print("Claude loop report")
    for step, detail in report:
        print(f"  {step:<{width}}  {detail}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
