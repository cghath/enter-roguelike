# Checks every script before it goes into Studio: Roblox's own Luau compiler (syntax) and Selene (the linter; see
# selene.toml). Run from the repo root:  python tools/check.py
# It prints nothing but "All checks passed" when everything is clean, and exits 1 if anything failed.
#
# The tools aren't kept in the repo. They're found in the folder named by ROBLOX_TOOLS, or by default in
# ~/tools/roblox-dev, laid out as luau/luau-compile.exe and selene/selene.exe (from github.com/luau-lang/luau and
# github.com/Kampfkarren/selene releases).
import os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.environ.get("ROBLOX_TOOLS", os.path.join(os.path.expanduser("~"), "tools", "roblox-dev"))
EXE = ".exe" if os.name == "nt" else ""
COMPILE = os.path.join(TOOLS, "luau", "luau-compile" + EXE)
SELENE = os.path.join(TOOLS, "selene", "selene" + EXE)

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

print("Some checks failed" if failed else "All checks passed (%d scripts)" % len(scripts))
sys.exit(1 if failed else 0)
