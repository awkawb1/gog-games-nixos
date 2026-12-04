#!/usr/bin/env nix-shell
#!nix-shell -i python3 -p python3
"""Update Anachronox's settings directly in its settings.cfg files.

Rather than going through the in-game menu (and rather than hardcoding
a flag per setting), this takes arbitrary Key=Value pairs matching the
engine's own cvar names (e.g. u_vid_fullscreen, u_gl_mode), so it
covers any cvar written by `set name "value"` lines, not just a
handful.

The engine splits settings across two files, both under the same
persisted SAVE directory (see package.nix's fileMap):
  GLOBAL/settings.cfg    - video/audio cvars (u_vid_*, u_gl_*, u_msound_*)
  <username>/settings.cfg - per-user input/camera cvars (u_e_*, u_i_*)
<username> is your plain $USER - Wine maps it straight through, it's
not some fixed Windows default. This script searches both files for
each key and edits whichever one actually has it; key binds (`bind ...`
lines in the per-user file) use a different format and aren't covered.

The files only exist after the game has been run at least once (the
whole SAVE directory is persisted outside the Wine prefix via
package.nix's fileMap). Pass --run to launch anachronox first if it's
missing, so it gets created - the script waits for that run to exit,
then proceeds.

Usage: scripts/set-anachronox-settings.py [--run] Key=Value [Key=Value ...]

Examples:
  scripts/set-anachronox-settings.py u_vid_fullscreen=0
  scripts/set-anachronox-settings.py u_gl_gamma=1.0 u_msound_mastervolume=0.8
  scripts/set-anachronox-settings.py --run u_vid_fullscreen=0

Known useful keys (see GLOBAL/settings.cfg for the full list):
  u_vid_fullscreen (0/1), u_gl_mode, gl_driver
  u_gl_gamma, u_msound_mastervolume/_musicvolume/_dialogvolume/_ambientvolume/_interfacevolume

Edits $HOME/.local/share/anachronox/save/{GLOBAL,<username>}/settings.cfg
in place (each file backed up to settings.cfg.bak before its first edit).
"""

import getpass
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

SAVE_DIR = Path.home() / ".local/share/anachronox/save"
GLOBAL_CFG = SAVE_DIR / "GLOBAL/settings.cfg"
USER_CFG = SAVE_DIR / (os.environ.get("USER") or getpass.getuser()) / "settings.cfg"
REPO_ROOT = Path(__file__).resolve().parent.parent

USE_COLOR = sys.stdout.isatty()


def color(code: str, text: str) -> str:
    return f"\033[{code}m{text}\033[0m" if USE_COLOR else text


def bold(text: str) -> str:
    return color("1", text)


def green(text: str) -> str:
    return color("32", text)


def yellow(text: str) -> str:
    return color("33", text)


def red(text: str) -> str:
    return color("31", text)


def cyan(text: str) -> str:
    return color("36", text)


def usage(message: str | None = None) -> None:
    if message:
        print(f"error: {message}", file=sys.stderr)
    print(f"Usage: {sys.argv[0]} [--run] Key=Value [Key=Value ...]", file=sys.stderr)
    sys.exit(1)


def print_help() -> None:
    script = sys.argv[0]
    print(bold("Update Anachronox's settings directly in its settings.cfg files."))
    print()
    print("Rather than going through the in-game menu (and rather than hardcoding")
    print("a flag per setting), this takes arbitrary Key=Value pairs matching the")
    print(f"engine's own cvar names (e.g. {cyan('u_vid_fullscreen')}, {cyan('u_gl_mode')}), so it")
    print("covers any cvar written by `set name \"value\"` lines, not just a handful.")
    print()
    print("Settings are split across two files, both under the same persisted SAVE")
    print("directory (see package.nix's fileMap):")
    print(f"  {cyan('GLOBAL/settings.cfg')}      - video/audio cvars (u_vid_*, u_gl_*, u_msound_*)")
    print(f"  {cyan('<username>/settings.cfg')}  - per-user input/camera cvars (u_e_*, u_i_*)")
    print("<username> is your plain $USER. This script searches both files for each")
    print("key and edits whichever one actually has it; key binds (`bind ...` lines")
    print("in the per-user file) use a different format and aren't covered.")
    print()
    print("The files only exist after the game has been run at least once (the")
    print("whole SAVE directory is persisted outside the Wine prefix via")
    print(f"package.nix's fileMap). Pass {cyan('--run')} to launch anachronox first if")
    print("it's missing, so it gets created - the script waits for that run to")
    print("exit, then proceeds.")
    print()
    print(bold("Usage:"), f"{script} [{cyan('--run')}] {cyan('Key=Value')} [{cyan('Key=Value')} ...]")
    print()
    print(bold("Examples:"))
    print(f"  {green(f'{script} u_vid_fullscreen=0')}")
    print(f"  {green(f'{script} u_gl_gamma=1.0 u_msound_mastervolume=0.8')}")
    print(f"  {green(f'{script} --run u_vid_fullscreen=0')}")
    print()
    print(bold("Known useful keys") + " (see GLOBAL/settings.cfg for the full list):")
    print(f"  {cyan('u_vid_fullscreen')} (0/1), {cyan('u_gl_mode')}, {cyan('gl_driver')}")
    print(f"  {cyan('u_gl_gamma')}, {cyan('u_msound_mastervolume')}/_musicvolume/_dialogvolume/")
    print("    _ambientvolume/_interfacevolume")
    print()
    print(f"Edits {GLOBAL_CFG.parent.parent}/{{GLOBAL,<username>}}/settings.cfg")
    print("in place (each file backed up to settings.cfg.bak before its first edit).")


def main() -> None:
    args = sys.argv[1:]

    if not args or args[0] in ("-h", "--help"):
        print_help()
        sys.exit(0)

    run_first = "--run" in args
    args = [a for a in args if a != "--run"]
    if not args:
        usage("no Key=Value pairs given")

    updates: dict[str, str] = {}
    for arg in args:
        match = re.match(r"^([A-Za-z0-9_]+)=(.*)$", arg)
        if not match:
            usage(f"'{arg}' isn't in Key=Value form")
        key, value = match.group(1), match.group(2)
        updates[key] = value

    if not SAVE_DIR.exists():
        if not run_first:
            usage(
                f"{SAVE_DIR} doesn't exist yet - run anachronox at least "
                "once first, or pass --run to do that now."
            )
        print(f"{SAVE_DIR} doesn't exist yet - launching anachronox to create it...")
        result = subprocess.run(["nix", "run", f"{REPO_ROOT}#anachronox"])
        if result.returncode != 0:
            usage(f"anachronox exited with status {result.returncode}")
        if not SAVE_DIR.exists():
            usage(f"{SAVE_DIR} still doesn't exist after running the game.")

    cfg_paths = [p for p in (GLOBAL_CFG, USER_CFG) if p.exists()]
    if not cfg_paths:
        usage(f"Neither {GLOBAL_CFG} nor {USER_CFG} exists.")

    file_lines: dict[Path, list[str]] = {p: p.read_text().splitlines(keepends=True) for p in cfg_paths}

    cvar_re = re.compile(r'^set\s+([A-Za-z0-9_]+)\s+"([^"]*)"[ \t]*(\r?\n)?$')

    # Map each requested key to every (path, line index) where it's set,
    # across both files - a key could in principle appear more than
    # once, or (incorrectly) in both files, so this checks rather than
    # silently picking a match if that ever happens.
    matches: dict[str, list[tuple[Path, int]]] = {key: [] for key in updates}
    for path, lines in file_lines.items():
        for i, line in enumerate(lines):
            m = cvar_re.match(line)
            if m and m.group(1) in updates:
                matches[m.group(1)].append((path, i))

    for key, hits in matches.items():
        if len(hits) > 1:
            where = ", ".join(f"{p.name}:{i + 1}" for p, i in hits)
            usage(f"'{key}' appears on {len(hits)} lines ({where}) - can't tell which one you mean")

    backed_up: set[Path] = set()

    def backup(path: Path) -> None:
        if path not in backed_up:
            backup_path = path.with_suffix(path.suffix + ".bak")
            shutil.copy2(path, backup_path)
            backed_up.add(path)
            print(bold(f"Updating {path} (backup: {backup_path.name}):"))

    for key, value in updates.items():
        hits = matches[key]
        if not hits:
            print(f"  {key}: {red('not found - left unchanged')}")
            continue

        path, i = hits[0]
        backup(path)
        lines = file_lines[path]
        m = cvar_re.match(lines[i])
        old, eol = m.group(2), m.group(3)

        if old == value:
            print(f"  {key}: {yellow(f'already {value}')}")
            continue

        lines[i] = f'set {key} "{value}"{eol}'
        print(f"  {key}: {old} -> {green(value)}")

    for path, lines in file_lines.items():
        if path in backed_up:
            path.write_text("".join(lines))


if __name__ == "__main__":
    main()
