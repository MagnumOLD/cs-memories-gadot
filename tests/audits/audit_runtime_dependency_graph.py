#!/usr/bin/env python3
"""Check static GDScript preload/load cycles and stale runtime/test resource paths."""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RUNTIME_ROOTS = (ROOT / "scripts", ROOT / "addons")
SCRIPT_REF = re.compile(r"""\b(?:preload|load)\s*\(\s*["']res://([^"']+\.gd)["']\s*\)""")
SCENE_SCRIPT_REF = re.compile(r"""path\s*=\s*["']res://([^"']+\.gd)["']""")
FORBIDDEN_RUNTIME_REF = re.compile(r"""res://(?:tests|tools)/""")

runtime_files: list[Path] = []
for folder in RUNTIME_ROOTS:
    if folder.exists():
        runtime_files.extend(sorted(folder.rglob("*.gd")))

graph: dict[Path, set[Path]] = {path.resolve(): set() for path in runtime_files}
errors: list[str] = []

for source in runtime_files:
    source_text = source.read_text(encoding="utf-8")
    if FORBIDDEN_RUNTIME_REF.search(source_text):
        errors.append(f"Runtime script depends on tests/tools: {source.relative_to(ROOT)}")
    for match in SCRIPT_REF.finditer(source_text):
        target = (ROOT / match.group(1)).resolve()
        if not target.is_file():
            errors.append(f"Missing GDScript dependency in {source.relative_to(ROOT)}: res://{match.group(1)}")
        elif target in graph and target != source.resolve():
            # PMove deliberately self-loads a few scripts to expose inner classes
            # and cached GDScript references; these are not inter-script cycles.
            graph[source.resolve()].add(target)

for scene in sorted((ROOT / "scenes").rglob("*.tscn")):
    source_text = scene.read_text(encoding="utf-8")
    if "scenes/tests" not in scene.as_posix() and FORBIDDEN_RUNTIME_REF.search(source_text):
        errors.append(f"Runtime scene depends on tests/tools: {scene.relative_to(ROOT)}")
    for match in SCENE_SCRIPT_REF.finditer(source_text):
        target = ROOT / match.group(1)
        if not target.is_file():
            errors.append(f"Missing scene script in {scene.relative_to(ROOT)}: res://{match.group(1)}")

state: dict[Path, int] = {}
stack: list[Path] = []
cycles: list[str] = []


def visit(node: Path) -> None:
    marker = state.get(node, 0)
    if marker == 2:
        return
    if marker == 1:
        start = stack.index(node)
        cycles.append(" -> ".join(str(item.relative_to(ROOT)) for item in stack[start:] + [node]))
        return
    state[node] = 1
    stack.append(node)
    for dependency in sorted(graph.get(node, set())):
        visit(dependency)
    stack.pop()
    state[node] = 2


for script in sorted(graph):
    visit(script)

if cycles:
    errors.extend(f"Static preload cycle: {cycle}" for cycle in cycles)
if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)
print(f"Runtime dependency audit passed: {len(runtime_files)} GDScripts, no static preload cycles, no dangling scene script references, no runtime dependency on tests/tools.")
