#!/usr/bin/env python3
"""
run_tests.py — runs tests/test_suite.lua inside the Luau interpreter with a
mocked Roblox runtime (tests/mock_roblox.lua). The real server modules are
loaded from src/ and exercised: parties, player data, matchmaking, combat
validation, objectives/extraction, results and the match lifecycle.

Usage: python3 tests/run_tests.py [--luau /path/to/luau]
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)


def luau_string(text: str) -> str:
    level = 1
    while ("]" + "=" * level + "]") in text:
        level += 1
    return "[" + "=" * level + "[" + text + "]" + "=" * level + "]"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--luau", default=os.environ.get("LUAU", "/tmp/luau-bin-old/luau"))
    args = parser.parse_args()
    sources = {}
    for pattern, prefix in (("src/ReplicatedStorage/Shared/*.lua", "ReplicatedStorage/Shared/"),
                            ("src/ServerScriptService/Server/*.lua", "ServerScriptService/Server/"),
                            ("src/ServerScriptService/Server/Match/*.lua", "ServerScriptService/Server/Match/")):
        for path in sorted(glob.glob(os.path.join(ROOT, pattern))):
            name = os.path.basename(path)[:-4]
            sources[prefix + name] = open(path, encoding="utf-8").read()
    mock = open(os.path.join(HERE, "mock_roblox.lua"), encoding="utf-8").read()
    suite = open(os.path.join(HERE, "test_suite.lua"), encoding="utf-8").read()
    # The mock returns its stand-in libraries; publish them as globals so the game
    # sources (which expect Roblox globals such as Vector3/CFrame/Instance) resolve them.
    parts = ["local Mock = (function()\n" + mock + "\nend)()\n",
             "Vector3 = Mock.Libs.Vector3\nCFrame = Mock.Libs.CFrame\nColor3 = Mock.Libs.Color3\n"
             "Instance = Mock.Libs.Instance\nworkspace = Mock.Libs.workspace\n",
             "local SOURCES = {\n"]
    for key, text in sorted(sources.items()):
        parts.append(f"  [{json.dumps(key)}] = {luau_string(text)},\n")
    parts.append("}\nMock.LoadSources(SOURCES)\n")
    parts.append("local TESTS, results, runTest = (function()\n" + suite + "\nend)()\n")
    parts.append("""
local names = {}
for name in pairs(TESTS) do table.insert(names, name) end
table.sort(names)
print(string.format("Running %d logic tests in the mocked Roblox runtime", #names))
for _, name in ipairs(names) do runTest(name, TESTS[name]) end
print(string.format("RESULT: %d passed, %d failed", results.passed, results.failed))
if results.failed > 0 then
  print("FAILURES:")
  for _, failure in ipairs(results.failures) do print("  - " .. failure) end
end
""")
    program = "".join(parts)
    out_path = "/tmp/mrw_tests.luau"
    open(out_path, "w", encoding="utf-8").write(program)
    result = subprocess.run([args.luau, out_path], capture_output=True, text=True)
    print(result.stdout)
    if result.stderr:
        print(result.stderr)
    m = re.search(r"RESULT: (\d+) passed, (\d+) failed", result.stdout)
    if not m:
        print("Test runner crashed before producing a summary.")
        return 2
    return 0 if int(m.group(2)) == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
