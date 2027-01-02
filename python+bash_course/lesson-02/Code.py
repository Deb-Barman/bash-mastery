#!/usr/bin/env python3
"""Lesson 2 - Environment report.

Usage: python3 Code.py DEMO_DIR
Reads DEMO_DIR/pyproject.toml and DEMO_DIR/.env and describes the Python we run in.
"""
import shutil
import subprocess
import sys
import tomllib
from pathlib import Path

SECRET_WORDS = ("KEY", "SECRET", "TOKEN", "PASSWORD")


def in_venv() -> bool:
    """Inside a venv, sys.prefix points at the venv and base_prefix at the real Python."""
    return sys.prefix != sys.base_prefix


def parse_env_file(path: Path) -> dict[str, str]:
    """A tiny .env reader: KEY=value lines, # comments, optional quotes. No code runs."""
    values: dict[str, str] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
            value = value[1:-1]
        values[key.strip()] = value
    return values


def mask(key: str, value: str) -> str:
    """Never print secrets. Show that they exist, not what they are."""
    return "****" if any(word in key.upper() for word in SECRET_WORDS) else value


def tool_version(name: str) -> str:
    exe = shutil.which(name)
    if exe is None:
        return "not installed (optional)"
    try:
        done = subprocess.run([exe, "--version"], check=False, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return "found, but --version failed"
    return (done.stdout or done.stderr).strip().splitlines()[0]


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: Code.py DEMO_DIR", file=sys.stderr)
        return 2
    demo = Path(sys.argv[1])

    print(f"python version : {sys.version_info.major}.{sys.version_info.minor}")
    print(f"inside a venv  : {in_venv()}")

    project = tomllib.loads((demo / "pyproject.toml").read_text(encoding="utf-8"))["project"]
    print(f"project        : {project['name']} {project['version']}")
    print(f"needs python   : {project['requires-python']}")
    print(f"dependencies   : {', '.join(project.get('dependencies', [])) or 'none'}")

    env = parse_env_file(demo / ".env")
    print("from .env      :")
    for key, value in env.items():
        print(f"  {key} = {mask(key, value)}")

    print(f"node           : {tool_version('node')}")
    print(f"npm            : {tool_version('npm')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
