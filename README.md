# bgrun

Test-only: runs a game in a real window that stays in the background: never frontmost, no keyboard focus, never
fullscreen, silent, screenshots while covered. Never ship it with a game. Nothing is signed except throwaway ad hoc
copies kept in `~/.cache/bgrun`.

    make
    ./bgrun [--shot-every S] [--shot-at T1,T2] [--out DIR] [--size WxH] [--timeout S] [--poll S]
            [--abort-on-front] [--allow-sound] -- program args

The exit code is the program's (124 when the timeout stopped it). `--out` gets the PNGs, `bgrun.log`, `shim.log`
and `program.log`. Every run logs the frontmost app before, on each change and after, and whether an audio output
was started. `tests/run_checks.py` runs sdltest, mcg (set `BGRUN_MCG` and `BGRUN_MCG_GAME`) and the Godot scene,
and `--break` proves the front check can fail.

## macOS: how it works
1. bgrun copies the program into `~/.cache/bgrun/bgrun-<name>.app` (LSUIElement, ad hoc signed, so the program's
   main bundle is a background app) and runs that executable directly as its own child. Hardened-runtime programs
   (the official Godot) first get an ad hoc re-signed copy, cached by hash.
2. `build/libbgrun.dylib` is injected (DYLD_INSERT_LIBRARIES). It forces the accessory policy, blocks app
   activation, turns makeKeyAndOrderFront into orderFront, makes windows unable to become key or main, strips the
   fullscreen style bit, keeps the level normal, clamps screen-size frames to `--size`, and interposes
   CGDisplayCapture, CGDisplaySwitchToMode, gamma tables and the audio start calls (counted, blocked unless
   `--allow-sound`). SDL gets the dummy audio driver and no Spaces fullscreen; Godot gets
   `--windowed --resolution --audio-driver Dummy`.
3. Screenshots: `screencapture -l <window id>` (works while covered).

Why direct exec and not `open`: an app started with `open` is its own app for privacy prompts (files on a
removable volume, Screen Recording), so it prompts, and again for every new build. A child of the terminal uses the
terminal's grants.

## Prompts bgrun can trigger and how to avoid them
- Screen Recording for the terminal (needed for screenshots; bgrun warns once and keeps running). Grant it in
  Privacy & Security.
- Files on a removable volume, Documents and so on: granted to the terminal, once. Never launch with `open`.
- Gatekeeper/first-launch prompts: none seen when the wrapper runs as a child of the terminal.

## Findings
- Setting the activation policy inside the program is too late: unwrapped, the program was frontmost for about 2 s
  after launch with every activate call blocked. With the wrapper and the shim, the front never changed in any run.
- The check was broken on purpose: with the wrapper's LSUIElement off and the shim's activation blocks off, the
  front check fails and the program is stopped.
- Godot's `window_set_mode(FULLSCREEN)` still reports fullscreen to the script, but the window stays windowed.
- mcg's plain start crashes in Logistics::getCurrentMission on the build tested; `--show-window` works.
- Keyboard input cannot reach the program (windows cannot become key by design).

## Linux (written, untested)
A private Xvfb (`-displayfd`), `import -window root` screenshots, audio dummies. Not run: the WSL Ubuntu on the PC
has no Xvfb or ImageMagick and installing needs sudo; the pixelden box refused the login.

## Windows (coming)

Planned: the program runs on a separate desktop, so it never takes focus, with screenshots from that desktop.

## License

MIT. See LICENSE.
