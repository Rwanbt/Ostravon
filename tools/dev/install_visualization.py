"""Install optional local development visualization tools, without publishing outputs."""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import tempfile
import tarfile
from pathlib import Path

ARCHIFY_URL = "https://github.com/tt-a1i/archify.git"
ARCHIFY_TAG = "v3.3.5"
ARCHIFY_COMMIT = "9045d28304f325409b5170198633bb653fc203b9"
GRAPHIFY_VERSION = "0.9.130"
SKILLS = ("archify", "archify-pr")
AGENT_DIRS = (".agents/skills", ".claude/skills")
MARKER = ".ostr-dev-install.json"


def run(*args: str, cwd: Path | None = None) -> str:
    return subprocess.check_output(args, cwd=cwd, text=True).strip()


def require(command: str) -> str:
    executable = shutil.which(command)
    if executable is None:
        raise RuntimeError(f"{command} is required and must be on PATH")
    return executable


def verify_source(source: Path) -> None:
    if run("git", "-C", str(source), "rev-parse", "HEAD") != ARCHIFY_COMMIT:
        raise RuntimeError("Archify checkout does not match the pinned commit")


def install_source(cache: Path) -> Path:
    source = cache / "archify-source"
    if not source.exists():
        subprocess.run(["git", "clone", "--depth", "1", "--branch", ARCHIFY_TAG,
                        ARCHIFY_URL, str(source)], check=True)
    verify_source(source)
    return source


def check_destinations(repo: Path) -> list[tuple[str, Path]]:
    pending = []
    for agent_dir in AGENT_DIRS:
        for skill in SKILLS:
            target = repo / agent_dir / skill
            if target.is_symlink() or (target.exists() and not target.is_dir()):
                raise RuntimeError(f"Unmanaged skill destination: {target}")
            if target.exists():
                marker = target / MARKER
                if not marker.is_file() or json.loads(marker.read_text()) != {
                    "commit": ARCHIFY_COMMIT, "skill": skill
                }:
                    raise RuntimeError(f"Unmanaged or different skill version: {target}")
            else:
                pending.append((skill, target))
    return pending


def install_skills(repo: Path, source: Path, cache: Path) -> None:
    verify_source(source)
    pending = check_destinations(repo)
    with tempfile.TemporaryDirectory(dir=cache) as temporary:
        stage = Path(temporary)
        if pending:
            archive = stage / "skills.tar"
            subprocess.run(["git", "-C", str(source), "archive", "--format=tar",
                            f"--output={archive}", ARCHIFY_COMMIT, *SKILLS], check=True)
            with tarfile.open(archive) as bundle:
                bundle.extractall(stage, filter="data")
        for index, (skill, _) in enumerate(pending):
            copy = stage / str(index)
            shutil.copytree(stage / skill, copy)
            (copy / MARKER).write_text(json.dumps({
                "commit": ARCHIFY_COMMIT, "skill": skill
            }) + "\n", encoding="utf-8")
        for index, (_, target) in enumerate(pending):
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists() or target.is_symlink():
                raise RuntimeError(f"Destination appeared during installation: {target}")
            (stage / str(index)).rename(target)


def graphify_cli() -> str:
    existing = shutil.which("graphify")
    if existing is None:
        subprocess.run([require("uv"), "tool", "install",
                        f"graphifyy=={GRAPHIFY_VERSION}"], check=True)
        existing = require("graphify")
    version = run(existing, "--version")
    if version != f"graphify {GRAPHIFY_VERSION}":
        raise RuntimeError(f"Expected graphify {GRAPHIFY_VERSION}; found {version}")
    return existing


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archify-source", type=Path,
                        help="Use an existing checkout of the pinned Archify commit")
    parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[2])
    args = parser.parse_args()
    repo = args.repo.resolve()
    if Path(run("git", "-C", str(repo), "rev-parse", "--show-toplevel")).resolve() != repo:
        raise RuntimeError("Run against the repository root")
    node = require("node")
    # Require local-only paths to be ignored before writing any installation files.
    for path in (".dev-tools/", ".archify/", "graphify-out/",
                 *(f"{agent}/{skill}/" for agent in AGENT_DIRS for skill in SKILLS)):
        subprocess.run(["git", "-C", str(repo), "check-ignore", "-q", path], check=True)
    check_destinations(repo)
    cache = repo / ".dev-tools"
    cache.mkdir(exist_ok=True)
    source = args.archify_source.resolve() if args.archify_source else install_source(cache)
    install_skills(repo, source, cache)
    for agent in AGENT_DIRS:
        subprocess.run([node, str(repo / agent / "archify/bin/archify.mjs"),
                        "doctor"], cwd=repo, check=True)
    print(run(graphify_cli(), "--version"))
    print("Local tools installed. Generate graphs explicitly; nothing is published.")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Installation failed: {error}")
