# Checks every script before it goes into Studio: Roblox's own Luau compiler (syntax), Selene (the linter; see
# selene.toml) and luau-lsp (the type checker, which knows the Roblox API; see .luaurc). Run from the repo root:
#   python tools/check.py
# It prints nothing but "All checks passed" when everything is clean, and exits 1 if anything failed.
#
# The type checker can't follow this code's habit of adding fields to a table after making it, so it reports a few
# dozen false alarms. Those are kept in tools/typecheck-baseline.txt, and only findings beyond them fail: a typo'd
# field name, a wrong argument count, a misspelt Roblox property. When a new finding is a false alarm too, accept it
# with:  python tools/check.py --accept
#
# The tools aren't kept in the repo. They're found in the folder named by ROBLOX_TOOLS, or by default in
# ~/tools/roblox-dev, laid out as luau/luau-compile.exe, selene/selene.exe, rojo/rojo.exe, and luau-lsp/luau-lsp.exe
# with luau-lsp/globalTypes.d.luau beside it (from the github.com/luau-lang/luau, Kampfkarren/selene, rojo-rbx/rojo
# and JohnnyMorganz/luau-lsp releases; the types file is scripts/globalTypes.d.luau in luau-lsp's repo).
import collections, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.environ.get("ROBLOX_TOOLS", os.path.join(os.path.expanduser("~"), "tools", "roblox-dev"))
EXE = ".exe" if os.name == "nt" else ""
COMPILE = os.path.join(TOOLS, "luau", "luau-compile" + EXE)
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
            # A table's type lists all its fields, which changes whenever one is added, so it's shortened to {...}.
            found[(file, re.sub(r"'\{\|.*?\|\}'", "'{...}'", m.group(2)))] += 1
    return found

if os.path.exists(LSP):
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
    print("(Type check skipped: no luau-lsp in %s)" % os.path.dirname(LSP))

print("Some checks failed" if failed else "All checks passed (%d scripts)" % len(scripts))
sys.exit(1 if failed else 0)
