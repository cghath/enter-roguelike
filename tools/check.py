# Checks every script before it goes into Studio: Roblox's own Luau compiler (syntax), Selene (the linter; see
# selene.toml), luau-lsp (the type checker, which knows the Roblox API; see .luaurc), and the tests of GShared's data
# and rules (tests/run.luau, run with the Luau interpreter). Run from the repo root:
#   python tools/check.py
# It prints nothing but "All checks passed" when everything is clean, and exits 1 if anything failed. GitHub runs it
# on every push too (.github/workflows/check.yml).
#
# The type checker can't follow this code's habit of adding fields to a table after making it, so it reports a few
# dozen false alarms. Those are kept in tools/typecheck-baseline.txt, and only findings beyond them fail: a typo'd
# field name, a wrong argument count, a misspelt Roblox property. When a new finding is a false alarm too, accept it
# with:  python tools/check.py --accept
#
# The tools aren't kept in the repo. They're found in the folder named by ROBLOX_TOOLS, or by default in
# ~/tools/roblox-dev, laid out as luau/luau-compile.exe and luau/luau.exe, selene/selene.exe, rojo/rojo.exe, and
# luau-lsp/luau-lsp.exe with luau-lsp/globalTypes.d.luau beside it (from the github.com/luau-lang/luau,
# Kampfkarren/selene, rojo-rbx/rojo and JohnnyMorganz/luau-lsp releases; the types file is
# scripts/globalTypes.d.luau in luau-lsp's repo). On Linux and macOS the same names without .exe. Without luau-lsp
# (or rojo) the type check is skipped.
import collections, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.environ.get("ROBLOX_TOOLS", os.path.join(os.path.expanduser("~"), "tools", "roblox-dev"))
EXE = ".exe" if os.name == "nt" else ""
COMPILE = os.path.join(TOOLS, "luau", "luau-compile" + EXE)
LUAU = os.path.join(TOOLS, "luau", "luau" + EXE)
SELENE = os.path.join(TOOLS, "selene", "selene" + EXE)
ROJO = os.path.join(TOOLS, "rojo", "rojo" + EXE)
LSP = os.path.join(TOOLS, "luau-lsp", "luau-lsp" + EXE)
TYPES = os.path.join(TOOLS, "luau-lsp", "globalTypes.d.luau")
BASELINE = os.path.join(ROOT, "tools", "typecheck-baseline.txt")

scripts = []
for folder, _, files in os.walk(os.path.join(ROOT, "src")):
    scripts += [os.path.join(folder, f) for f in files if f.endswith((".lua", ".luau"))]

failed = False
for script in sorted(scripts):
    result = subprocess.run([COMPILE, "--null", script], capture_output=True, text=True)
    if result.returncode != 0:
        failed = True
        print("Doesn't compile:", os.path.relpath(script, ROOT))
        print((result.stdout + result.stderr).strip())

result = subprocess.run([SELENE, "--display-style=quiet", "src"], cwd=ROOT, capture_output=True, text=True)
if result.returncode != 0:
    failed = True
    print("Selene found problems:")
    print((result.stdout + result.stderr).strip())


def typecheck():
    """The type checker's findings, as a count of each (file, message): line numbers are left out, since they move."""
    subprocess.run([ROJO, "sourcemap", "default.project.json", "-o", "sourcemap.json"], cwd=ROOT, capture_output=True, check=True)
    result = subprocess.run([LSP, "analyze", "--definitions=" + TYPES, "--sourcemap=sourcemap.json", "src"],
                            cwd=ROOT, capture_output=True, text=True)
    found = collections.Counter()
    for line in (result.stdout + result.stderr).splitlines():
        m = re.match(r"^(.*?)(?: \[[^\]]*\])?\(\d+,\d+\): (.*)$", line.strip())
        if m:
            file = os.path.relpath(os.path.abspath(m.group(1)), ROOT).replace("\\", "/")
            # A table's type lists all its fields, which changes whenever one is added, so it's shortened to {...}
            # (a long one comes cut off, ending in *TRUNCATED*).
            found[(file, re.sub(r"'\{\|.*?(\|\}|\*TRUNCATED\*)'", "'{...}'", m.group(2)))] += 1
    return found

if os.path.exists(LSP) and os.path.exists(ROJO):
    found = typecheck()
    if "--accept" in sys.argv:
        with open(BASELINE, "w", encoding="utf-8", newline="\n") as f:
            f.write("# Type checker false alarms that tools/check.py lets through: count, file, message.\n")
            for (file, message), n in sorted(found.items()):
                f.write("%d\t%s\t%s\n" % (n, file, message))
        print("Accepted %d type checker findings as the baseline" % sum(found.values()))
    else:
        known = collections.Counter()
        if os.path.exists(BASELINE):
            for line in open(BASELINE, encoding="utf-8"):
                if not line.startswith("#") and line.strip():
                    n, file, message = line.rstrip("\n").split("\t", 2)
                    known[(file, message)] = int(n)
        new = found - known
        if new:
            failed = True
            print("The type checker found something new (line numbers: python tools/check.py --lsp):")
            for (file, message), n in sorted(new.items()):
                print("  %s: %s%s" % (file, message, "  (x%d)" % n if n > 1 else ""))
        if "--lsp" in sys.argv:
            subprocess.run([LSP, "analyze", "--definitions=" + TYPES, "--sourcemap=sourcemap.json", "src"], cwd=ROOT)
else:
    print("(Type check skipped: no luau-lsp or rojo in %s)" % TOOLS)


def run_tests():
    """Runs tests/run.luau, printing only what failed. Returns (passed, how many tests ran)."""
    # The interpreter can't read files, so the tests get GShared's source as a module returning it in a long string
    # (one whose closing brackets don't appear in the source). The newline after the opening brackets is dropped by
    # Luau, so the line numbers stay GShared's own.
    build = os.path.join(ROOT, "tests", "build")
    os.makedirs(build, exist_ok=True)
    with open(os.path.join(ROOT, "src", "ReplicatedStorage", "GShared.lua"), encoding="utf-8") as f:
        source = f.read()
    level = 1
    while "]" + "=" * level + "]" in source:
        level += 1
    with open(os.path.join(build, "sources.luau"), "w", encoding="utf-8", newline="\n") as f:
        f.write("-- Written by tools/check.py for tests/run.luau: don't edit.\nreturn {\n")
        f.write('\t["GShared.lua"] = [%s[\n%s]%s],\n}\n' % ("=" * level, source, "=" * level))
    result = subprocess.run([LUAU, "run.luau"], cwd=os.path.join(ROOT, "tests"), capture_output=True, text=True,
                            encoding="utf-8", errors="replace")
    output = (result.stdout + result.stderr).strip()
    m = re.search(r"^(\d+) tests: ", output, re.M)
    if result.returncode != 0:
        print("The tests failed (tests/run.luau):")
        # Only the failures, each with what was wrong (indented under it), or the whole output if it didn't get going.
        lines = [l for l in output.splitlines() if not l.startswith(("PASS ", "XFAIL "))] if m else output.splitlines()
        print("\n".join("  " + l for l in lines))
    return result.returncode == 0, int(m.group(1)) if m else 0

tests_ok, test_count = run_tests()
failed = failed or not tests_ok

print("Some checks failed" if failed else "All checks passed (%d scripts, %d tests)" % (len(scripts), test_count))
sys.exit(1 if failed else 0)
