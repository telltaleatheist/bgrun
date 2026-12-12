#!/usr/bin/env python3
"""Checks bgrun on this Mac: sdltest (asks for fullscreen, raise, audio), mcg (if present), the Godot test scene.
Each run must: leave the frontmost app unchanged, open no audio output, save a nonblank PNG, end normally.
Run once per change. `--break` runs sdltest with the shim's activation blocks switched off: the front check must FAIL
(proof the check catches a window taking front). On Windows the programs run on a private desktop, the break run is
`--same-desktop` (the program on the user's own desktop, shown only when the PC has had no input for 5 minutes), Godot
is BGRUN_GODOT or on PATH, and audio is the dummy driver (not counted). Visible runs take a moment of screen; run them when that's fine."""
import os, re, subprocess, sys, tempfile, shutil

WIN = sys.platform == "win32"
EXE = ".exe" if WIN else ""

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
MCG = os.environ.get("BGRUN_MCG", "")
GAME = os.environ.get("BGRUN_MCG_GAME", "")


def bgrun(name, args, env_extra=None, timeout_s=25):
    out = tempfile.mkdtemp(prefix="bgrun-check-%s-" % name)
    env = dict(os.environ, **(env_extra or {}))
    r = subprocess.run(([sys.executable] if WIN else []) + [os.path.join(ROOT, "bgrun"), "--out", out, "--poll", "0.1", "--abort-on-front"] + args,
                       capture_output=True, text=True, env=env, timeout=timeout_s + 10)
    return out, r.stderr


def evaluate(name, out, err, ok_codes=("0",)):
    res = []
    res.append(("front unchanged", "front check: PASS" in err))
    if WIN:
        plog = open(os.path.join(out, "program.log"), errors="replace").read()
        res.append(("audio is the dummy driver", "audio: dummy driver forced" in err and (name != "sdl" or "driver dummy" in plog)))
    else:
        res.append(("no audio output started", "audio: 0 output-start calls" in err))
    res.append(("png saved and nonblank", "nonblank=True" in err))
    code = re.findall(r"exit code (-?\d+)", err)
    res.append(("program ended normally", bool(code) and code[-1] in ok_codes))
    return res


def run_target(name, args, extra=None, ok_codes=("0",)):
    out, err = bgrun(name, args, extra)
    res = evaluate(name, out, err, ok_codes)
    ok = all(v for _, v in res)
    print("%-6s %s" % (name, "PASS" if ok else "FAIL"))
    for k, v in res:
        print("   %-26s %s" % (k, "ok" if v else "FAILED"))
    if not ok:
        print(err)
    shutil.rmtree(out, ignore_errors=True) if ok else print("   kept", out)
    return ok


def main():
    if "--break" in sys.argv and WIN:
        sys.path.insert(0, ROOT)
        idle = subprocess.run([sys.executable, "-c", "import ctypes as c;from ctypes import wintypes as w\n"
            "class L(c.Structure): _fields_=[('s',w.UINT),('t',w.DWORD)]\n"
            "l=L(); l.s=8; c.windll.user32.GetLastInputInfo(c.byref(l)); print((c.windll.kernel32.GetTickCount()-l.t)/1000)"],
            capture_output=True, text=True).stdout.strip()
        if not idle or float(idle) < 300:
            print("break check refused: it shows a window on the real desktop and needs 5 minutes without input (idle: %s s)" % idle)
            return 2
        out, err = bgrun("break", ["--same-desktop", "--shot-at", "1.5", "--timeout", "6", "--", os.path.join(ROOT, "build/sdltest.exe"), "3000"])
        caught = "front check: FAIL" in err or "FRONT TAKEN" in err
        print("break check (sdltest on the user's own desktop, no private desktop): front check %s" % ("FAILED as it should: the checks catch it" if caught else "still passed: the checks do NOT catch it"))
        return 0 if caught else 1
    if "--break" in sys.argv:
        out, err = bgrun("break", ["--shot-at", "1.5", "--timeout", "6", "--", os.path.join(ROOT, "build/sdltest"), "3000"],
                         {"BGRUN_BREAK_ACTIVATION": "1", "BGRUN_NO_LSUIELEMENT": "1"})
        caught = "front check: FAIL" in err or "FRONT TAKEN" in err
        print("break check (wrapper without LSUIElement and the shim's activation blocks off): front check %s" % ("FAILED as it should: the checks catch it" if caught else "still passed: the checks do NOT catch it"))
        return 0 if caught else 1
    ok = True
    ok &= run_target("sdl", ["--shot-at", "2", "--timeout", "9", "--", os.path.join(ROOT, "build/sdltest" + EXE), "4000"])
    if MCG and GAME:
        w = tempfile.mkdtemp(prefix="bgrun-mcgwrite-")
        ok &= run_target("mcg", ["--shot-at", "3", "--timeout", "8", "--", MCG, "--game", GAME, "--write-dir", w, "--show-window"], ok_codes=("0", "124"))  # mcg's window demo runs until the timeout
        shutil.rmtree(w, ignore_errors=True)
    else:
        print("mcg    skipped (set BGRUN_MCG and BGRUN_MCG_GAME)")
    godot = os.environ.get("BGRUN_GODOT") or shutil.which("godot")
    if godot:
        ok &= run_target("godot", ["--shot-at", "4", "--timeout", "14", "--", godot, "--path", os.path.join(ROOT, "tests/godot-scene")])
    else:
        print("godot  skipped (not on PATH)")
    print("ALL PASS" if ok else "SOME FAILED")
    return 0 if ok else 1


sys.exit(main())
