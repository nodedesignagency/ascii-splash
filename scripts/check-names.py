#!/usr/bin/env python3
"""Finds uses of a shared name that nothing declares (Theme.dot, removed while still used, broke
the build on 22 December). Parsing alone doesn't see it, and SwiftUI can't be compiled on Linux."""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent / "Foal"
code = {p: re.sub(r"//[^\n]*", "", p.read_text()) for p in root.rglob("*.swift")}
everything = "\n".join(code.values())
SYNTHESIZED = {"allCases", "init", "self", "rawValue"}

def body(text, start):
    depth = 0
    for at in range(text.index("{", start), len(text)):
        depth += {"{": 1, "}": -1}.get(text[at], 0)
        if depth == 0:
            return text[start:at]
    return text[start:]

members = {}
for found in re.finditer(r"\b(?:struct|enum|class|extension)\s+([A-Z]\w*)[^{\n]*\{", everything):
    inside = body(everything, found.start())
    names = set(re.findall(r"\b(?:let|var|func|struct|enum|class|typealias)\s+`?(\w+)", inside))
    for line in re.findall(r"\bcase\s+([^:\n]+)$", inside, re.M):
        names |= set(re.findall(r"(\w+)(?:\([^)]*\))?(?:\s*=\s*[^,]+)?(?:,|$)", line.strip()))
    members.setdefault(found.group(1), set()).update(names)

ours = {n for n in members if re.search(r"\b(?:struct|enum|class)\s+" + n + r"\b", everything)}
bad = 0
for path, text in code.items():
    for number, line in enumerate(text.split("\n"), 1):
        for owner, name in re.findall(r"(?<![\w.])([A-Z]\w*)\.(\w+)", line):
            if owner in ours and name not in members[owner] | SYNTHESIZED:
                print(f"{path.relative_to(root.parent)}:{number}: {owner} has no '{name}'")
                bad += 1
print("names ok" if not bad else f"{bad} missing")
sys.exit(bool(bad))
