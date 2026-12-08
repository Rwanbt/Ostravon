#!/usr/bin/env python3
"""Checks the deployment rule against the workflow triggers (docs/adr/0001).

For each simulated push, evaluates GitHub's on.push branches / branches-ignore /
tags filters and prints which workflows run. Fails when a personal or feature
branch could publish a release, or when dev / main would not publish theirs.
"""
import pathlib
import re
import sys

import yaml

WORKFLOWS = pathlib.Path(__file__).resolve().parents[1] / "workflows"
# ref -> workflows expected to start on push (CI runs inside the release ones).
EXPECTED = {
    "refs/heads/dev_erwan": {"ci.yml"},
    "refs/heads/dev_scott": {"ci.yml"},
    "refs/heads/feat/infra-v1": {"ci.yml"},
    "refs/heads/dev": {"release-dev.yml"},
    "refs/heads/main": {"release-stable.yml"},
    "refs/tags/v0.6.4.2": {"release-stable.yml"},
    "refs/tags/dev-123": set(),
}


def glob_to_regex(pattern: str) -> re.Pattern:
    """GitHub filter glob: ** crosses '/', * does not, ? is one character."""
    regex = ""
    index = 0
    while index < len(pattern):
        if pattern.startswith("**", index):
            regex += ".*"
            index += 2
        elif pattern[index] == "*":
            regex += "[^/]*"
            index += 1
        elif pattern[index] == "?":
            regex += "[^/]"
            index += 1
        else:
            regex += re.escape(pattern[index])
            index += 1
    return re.compile(f"^{regex}$")


def matches(name: str, patterns: list) -> bool:
    return any(glob_to_regex(str(p)).match(name) for p in patterns)


def push_triggers(workflow: dict, ref: str) -> bool:
    on = workflow.get("on", workflow.get(True))  # PyYAML reads `on:` as True
    if not isinstance(on, dict) or "push" not in on:
        return False
    push = on["push"] or {}
    kind, _, name = ref.removeprefix("refs/").partition("/")
    branch_filters = "branches" in push or "branches-ignore" in push
    tag_filters = "tags" in push or "tags-ignore" in push
    if kind == "heads":
        if "branches" in push:
            return matches(name, push["branches"])
        if "branches-ignore" in push:
            return not matches(name, push["branches-ignore"])
        return not tag_filters
    if "tags" in push:
        return matches(name, push["tags"])
    if "tags-ignore" in push:
        return not matches(name, push["tags-ignore"])
    return not branch_filters


def main() -> int:
    workflows = {p.name: yaml.safe_load(p.read_text()) for p in sorted(WORKFLOWS.glob("*.yml"))}
    failures = 0
    for ref, expected in EXPECTED.items():
        started = {name for name, body in workflows.items() if push_triggers(body, ref)}
        verdict = "ok  " if started == expected else "FAIL"
        failures += started != expected
        print(f"{verdict} push {ref:<28} -> {', '.join(sorted(started)) or 'nothing'}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
