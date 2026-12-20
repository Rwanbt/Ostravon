#!/usr/bin/env python3
"""Lightweight maintenance checks for docs/knowledge (stdlib only, no network).

Checks:
- every relative Markdown link inside docs/knowledge resolves;
- every literal `REA-Game:<path>` reference resolves in the REA-Game checkout
  (skipped with a warning when no checkout is available);
- the reference commit recorded in SOURCE_REGISTRY.md still matches REA-Game
  HEAD (reported as a warning; fails only with --strict);
- required integration files exist and AGENTS.md sections are present;
- no machine-specific absolute paths were committed in the Knowledge Bridge.

Usage:
    python tools/check_knowledge_bridge.py [--rea-root PATH] [--strict] [--quiet]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

REQUIRED_DOCS = (
    "INDEX.md",
    "SOURCE_REGISTRY.md",
    "ROUTING_MATRIX.md",
    "TECHNOLOGY_REGISTRY.md",
    "TOOL_SELECTION.md",
    "PROVENANCE_REGISTRY.md",
    "OPENCODE_SKILLS.md",
    "INVENTORY.md",
    "CAPABILITY_MATRIX.md",
    "APPLICATION_MAP.md",
    "BACKLOG.md",
    "OPENCODE_INTEGRATION.md",
    "VALIDATION.md",
    "VALIDATION_V02.md",
    "GAPS.md",
    "REPORT.md",
    "REPORT_V02.md",
    "MAINTENANCE.md",
)

PROVENANCE_REQUIRED_FIELDS = (
    "id",
    "nom",
    "categorie",
    "source",
    "auteur",
    "version",
    "licence_code",
    "licence_poids",
    "licence_assets",
    "conditions_redistribution",
    "conditions_commerciales",
    "restrictions_territoriales",
    "dependances",
    "assets_ostravon_concernes",
    "niveau_preuve",
    "statut",
    "date_verification",
)
PROVENANCE_STATUSES = (
    "Compatible selon les informations vérifiées",
    "Attribution nécessaire",
    "À vérifier",
    "Usage expérimental uniquement",
    "Incompatible avec l'usage envisagé",
    "Informations insuffisantes",
)

REQUIRED_DOMAINS = (
    "construction.md",
    "character-rigging.md",
    "animation.md",
    "locomotion.md",
    "camera.md",
    "gunplay.md",
    "harvesting.md",
    "environment.md",
    "performance.md",
    "inventory.md",
    "networking.md",
)

REQUIRED_WORKFLOWS = (
    "construction-development.md",
    "character-development.md",
    "animation-development.md",
    "movement-development.md",
    "asset-development.md",
)

MARKDOWN_LINK = re.compile(r"\[[^\]]*\]\(([^)]+)\)")
REA_REFERENCE = re.compile(r"REA-Game:([A-Za-z0-9_./\-]+)")
PERSONAL_PATH = re.compile(
    r"(?<![A-Za-z])[A-Za-z]:\\|/home/|/mnt/|Documents\\ChatGPT|ChatGPT\\"
)


def discover_rea_root(script: Path, explicit: str | None) -> Path | None:
    if explicit:
        candidate = Path(explicit).expanduser().resolve()
        return candidate if candidate.is_dir() else None
    env = os.environ.get("REA_GAME_PATH")
    if env:
        candidate = Path(env).expanduser().resolve()
        if candidate.is_dir():
            return candidate
    repo_root = script.resolve().parent.parent
    for base in (repo_root.parent, repo_root.parent.parent):
        try:
            children = list(base.iterdir())
        except OSError:
            continue
        for child in children:
            if not child.is_dir():
                continue
            if (child / "games" / "INDEX.md").is_file() and (
                child / "research" / "systems" / "README.md"
            ).is_file() and "rea" in child.name.lower():
                return child
    return None


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def iter_knowledge_docs(docs_root: Path):
    for path in sorted(docs_root.rglob("*.md")):
        yield path


def check_links(docs_root: Path, errors: list[str]) -> int:
    count = 0
    for path in iter_knowledge_docs(docs_root):
        text = read_text(path)
        for match in MARKDOWN_LINK.finditer(text):
            target = match.group(1).split("#")[0].strip()
            if not target or target.startswith(("http://", "https://", "mailto:")):
                continue
            count += 1
            resolved = (path.parent / target).resolve()
            if not resolved.exists():
                rel = path.relative_to(docs_root.parent.parent).as_posix()
                errors.append(f"broken link: {rel} -> {target}")
    return count


def check_rea_paths(docs_root: Path, rea_root: Path | None, errors: list[str], warnings: list[str]) -> int:
    total = 0
    for path in iter_knowledge_docs(docs_root):
        text = read_text(path)
        for match in REA_REFERENCE.finditer(text):
            rel = match.group(1).rstrip(".,;:)`")
            if any(token in rel for token in ("<", ">", "*", "...", "…")):
                continue
            total += 1
            if rea_root is None:
                continue
            candidate = rea_root / rel.replace("/", os.sep)
            if not candidate.exists():
                doc_rel = path.relative_to(docs_root.parent.parent).as_posix()
                errors.append(f"missing REA-Game path: {doc_rel} -> {rel}")
    if rea_root is None:
        warnings.append("REA-Game checkout not found: external path checks skipped")
    return total


def check_reference_commit(docs_root: Path, rea_root: Path | None, warnings: list[str]) -> None:
    if rea_root is None:
        return
    registry = docs_root / "SOURCE_REGISTRY.md"
    if not registry.is_file():
        return
    text = read_text(registry)
    match = re.search(r"origin/main`\s*=\s*`([0-9a-f]{40})`", text)
    if not match:
        warnings.append("SOURCE_REGISTRY.md: reference commit not found in expected format")
        return
    recorded = match.group(1)
    try:
        head = subprocess.check_output(
            ["git", "-C", str(rea_root), "rev-parse", "HEAD"],
            text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
    except (OSError, subprocess.CalledProcessError):
        warnings.append("REA-Game git HEAD unavailable: stale-commit check skipped")
        return
    if head != recorded:
        warnings.append(
            f"REA-Game reference commit changed: recorded {recorded[:12]}, "
            f"HEAD {head[:12]} - review SOURCE_REGISTRY.md and affected cards"
        )


def check_required_files(repo_root: Path, docs_root: Path, errors: list[str]) -> None:
    for name in REQUIRED_DOCS:
        if not (docs_root / name).is_file():
            errors.append(f"missing required document: docs/knowledge/{name}")
    for name in REQUIRED_DOMAINS:
        if not (docs_root / "domains" / name).is_file():
            errors.append(f"missing domain card: docs/knowledge/domains/{name}")
    for name in REQUIRED_WORKFLOWS:
        if not (docs_root / "workflows" / name).is_file():
            errors.append(f"missing workflow: docs/knowledge/workflows/{name}")
    for rel in (
        "provenance-registry.json",
        ".agents/skills/ostravon-knowledge/SKILL.md",
        ".opencode/commands/knowledge.md",
    ):
        target = (docs_root / rel) if rel == "provenance-registry.json" else (repo_root / rel)
        if not target.is_file():
            errors.append(f"missing required file: {rel}")
    for rel in ("AGENTS.md", "prototypes/fps-sandbox/AGENTS.md"):
        path = repo_root / rel
        if not path.is_file():
            errors.append(f"missing instruction file: {rel}")
        elif "Knowledge Bridge" not in read_text(path):
            errors.append(f"Knowledge Bridge section missing in {rel}")


def check_provenance_registry(docs_root: Path, errors: list[str]) -> None:
    path = docs_root / "provenance-registry.json"
    if not path.is_file():
        return
    try:
        data = json.loads(read_text(path))
    except json.JSONDecodeError as exc:
        errors.append(f"provenance-registry.json: invalid JSON: {exc}")
        return
    entries = data.get("entrees") if isinstance(data, dict) else None
    if not isinstance(entries, list) or not entries:
        errors.append("provenance-registry.json: 'entrees' must be a non-empty list")
        return
    seen_ids: set[str] = set()
    for index, entry in enumerate(entries):
        if not isinstance(entry, dict):
            errors.append(f"provenance-registry.json: entry {index} must be an object")
            continue
        for field in PROVENANCE_REQUIRED_FIELDS:
            value = entry.get(field)
            if not isinstance(value, str) or not value.strip():
                errors.append(
                    f"provenance-registry.json: entry {index} missing/non-string field '{field}'"
                )
        entry_id = entry.get("id")
        if isinstance(entry_id, str):
            if entry_id in seen_ids:
                errors.append(f"provenance-registry.json: duplicate id '{entry_id}'")
            seen_ids.add(entry_id)
        status = entry.get("statut")
        if status not in PROVENANCE_STATUSES:
            errors.append(
                f"provenance-registry.json: entry {entry_id or index} has invalid status '{status}'"
            )


def check_portability(repo_root: Path, docs_root: Path, errors: list[str]) -> None:
    targets = list(iter_knowledge_docs(docs_root))
    targets.extend(
        [
            repo_root / ".agents" / "skills" / "ostravon-knowledge" / "SKILL.md",
            repo_root / ".opencode" / "commands" / "knowledge.md",
        ]
    )
    for path in targets:
        if not path.is_file():
            continue
        for line_number, line in enumerate(read_text(path).splitlines(), 1):
            if PERSONAL_PATH.search(line):
                rel = path.relative_to(repo_root).as_posix()
                errors.append(
                    f"machine-specific path in {rel}:{line_number}: {line.strip()[:120]}"
                )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rea-root", help="Local REA-Game checkout (or REA_GAME_PATH)")
    parser.add_argument("--strict", action="store_true", help="Treat warnings as failure")
    parser.add_argument("--quiet", action="store_true", help="Only print summary/errors")
    args = parser.parse_args()

    script = Path(__file__)
    repo_root = script.resolve().parent.parent
    docs_root = repo_root / "docs" / "knowledge"
    rea_root = discover_rea_root(script, args.rea_root)
    errors: list[str] = []
    warnings: list[str] = []

    links = check_links(docs_root, errors)
    rea_paths = check_rea_paths(docs_root, rea_root, errors, warnings)
    check_reference_commit(docs_root, rea_root, warnings)
    check_required_files(repo_root, docs_root, errors)
    check_provenance_registry(docs_root, errors)
    check_portability(repo_root, docs_root, errors)

    if not args.quiet:
        print(f"Knowledge Bridge check: {docs_root}")
        print(f"REA-Game root: {rea_root if rea_root else 'not found (external checks skipped)'}")
        print(f"Markdown links checked: {links}")
        print(f"REA-Game path references checked: {rea_paths}")
    for warning in warnings:
        print(f"WARNING: {warning}")
    for error in errors:
        print(f"ERROR: {error}")
    failed = bool(errors) or (args.strict and bool(warnings))
    print(
        f"RESULT: {'FAIL' if failed else 'OK'} "
        f"({len(errors)} error(s), {len(warnings)} warning(s))"
    )
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
