#!/usr/bin/env python3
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

Usage: set-anachronox-settings [--run] Key=Value [Key=Value ...]

Examples:
  set-anachronox-settings u_vid_fullscreen=0
  set-anachronox-settings u_gl_gamma=1.0 u_msound_mastervolume=0.8
  set-anachronox-settings --run u_vid_fullscreen=0

Known useful keys (see GLOBAL/settings.cfg for the full list):
  u_vid_fullscreen (0/1), u_gl_mode, gl_driver
  u_gl_gamma, u_msound_mastervolume/_musicvolume/_dialogvolume/_ambientvolume/_interfacevolume

Edits $HOME/.local/share/anachronox/save/{GLOBAL,<username>}/settings.cfg
in place (each file backed up to settings.cfg.bak before its first edit).
"""

import getpass
import math
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path

SAVE_DIR = Path.home() / ".local/share/anachronox/save"
GLOBAL_CFG = SAVE_DIR / "GLOBAL/settings.cfg"
USER_CFG = SAVE_DIR / (os.environ.get("USER") or getpass.getuser()) / "settings.cfg"
REPO_ROOT = Path(__file__).resolve().parent.parent

INT_RE = re.compile(r"^-?\d+$")
FLOAT_RE = re.compile(r"^[+-]?(?:\d+(?:\.\d*)?|\.\d+)$")

Validator = Callable[[str], str | None]


def _bool_val(value: str) -> str | None:
    return None if value in ("0", "1") else "expected 0 or 1"


def _int_range(lo: int, hi: int | None = None, *, note: str = "") -> Validator:
    def check(value: str) -> str | None:
        if not INT_RE.fullmatch(value):
            bound = f"{lo}..{hi}" if hi is not None else f">= {lo}"
            return f"expected integer ({bound}{f', {note}' if note else ''})"
        n = int(value)
        if n < lo or (hi is not None and n > hi):
            bound = f"{lo}..{hi}" if hi is not None else f">= {lo}"
            return f"expected integer in {bound}{f' ({note})' if note else ''}"
        return None

    return check


def _float_range(lo: float | None = None, hi: float | None = None, *, strict_lo: bool = False) -> Validator:
    if lo is not None and hi is not None:
        desc = f"number in {lo:g}..{hi:g}"
    elif lo is not None:
        desc = f"number {'>' if strict_lo else '>='} {lo:g}"
    elif hi is not None:
        desc = f"number <= {hi:g}"
    else:
        desc = "number"

    def check(value: str) -> str | None:
        if not FLOAT_RE.fullmatch(value):
            return f"expected {desc}"
        n = float(value)
        if not math.isfinite(n):
            return f"expected finite {desc}"
        if lo is not None and (n <= lo if strict_lo else n < lo):
            return f"expected {desc}"
        if hi is not None and n > hi:
            return f"expected {desc}"
        return None

    return check


def _non_empty_token(value: str) -> str | None:
    if not value or any(ch.isspace() for ch in value):
        return "expected non-empty value with no whitespace"
    return None


VALIDATORS: dict[str, Validator] = {
    # GLOBAL/settings.cfg
    "u_gl_mode": _int_range(0, 9, note="0=320x240 .. 3=640x480 .. 8=1280x960, 9=1600x1200"),
    "u_gl_gamma": _float_range(0.1, 5.0),
    "u_vid_fullscreen": _bool_val,
    "u_msound_mastervolume": _float_range(0.0, 1.0),
    "u_msound_ambientvolume": _float_range(0.0, 1.0),
    "u_msound_interfacevolume": _float_range(0.0, 1.0),
    "u_msound_dialogvolume": _float_range(0.0, 1.0),
    "u_msound_musicvolume": _float_range(0.0, 1.0),
    "u_msound_3d_provider": _int_range(0),
    "u_usefancy2dgraphics": _bool_val,
    "gl_driver": _non_empty_token,
    # <username>/settings.cfg
    "u_e_sensitivity": _float_range(0.0, strict_lo=True),
    "u_e_m_yaw": _float_range(),
    "u_e_m_pitch": _float_range(),
    "u_e_pri_x_sensitivity": _float_range(),
    "u_e_pri_y_sensitivity": _float_range(),
    "u_e_sec_x_sensitivity": _float_range(),
    "u_e_sec_y_sensitivity": _float_range(),
    "u_e_cam_fardist": _float_range(),
    "u_e_cam_lift": _float_range(),
    "u_e_cam_lagfactor": _float_range(),
    "u_e_cam_fwddist": _float_range(),
    "u_i_sensitivity": _float_range(0.0, strict_lo=True),
    "u_i_m_yaw": _float_range(),
    "u_i_m_pitch": _float_range(),
    "u_i_cam_fardist": _float_range(),
    "u_i_cam_lift": _float_range(),
    "u_i_cam_lagfactor": _float_range(),
    "u_i_pri_x_sensitivity": _float_range(),
    "u_i_pri_y_sensitivity": _float_range(),
    "u_i_sec_x_sensitivity": _float_range(),
    "u_i_sec_y_sensitivity": _float_range(),
    "u_i_cam_oh": _float_range(),
    "u_i_cam_ov": _float_range(),
    "u_i_cam_ih": _float_range(),
    "u_i_cam_iv": _float_range(),
    "u_i_cam_fwddist": _float_range(),
    "u_savealways": _bool_val,
    "u_subtitles": _bool_val,
}


def validate_value(key: str, value: str, existing: str | None = None) -> str | None:
    if not value:
        return "value cannot be empty"
    if any(ch in value for ch in ('"', "\r", "\n")):
        return "value cannot contain quotes or newlines"
    validator = VALIDATORS.get(key)
    if validator is not None:
        return validator(value)
    # Fallback for cvars without an explicit rule: preserve numeric types.
    if existing is not None:
        if INT_RE.fullmatch(existing) and not INT_RE.fullmatch(value):
            return f"expected integer (current value is '{existing}')"
        if FLOAT_RE.fullmatch(existing) and not FLOAT_RE.fullmatch(value):
            return f"expected number (current value is '{existing}')"
    return None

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
    print(f"Usage: {Path(sys.argv[0]).name} [--run] Key=Value [Key=Value ...]", file=sys.stderr)
    sys.exit(1)


def print_help() -> None:
    script = Path(sys.argv[0]).name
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
        match = re.match(r"^([A-Za-z0-9_]+)=(.*)$", arg, re.DOTALL)
        if not match:
            usage(f"'{arg}' isn't in Key=Value form")
        key, value = match.group(1), match.group(2)
        updates[key] = value

    # Validate format and known-cvar rules up front before touching files
    # or launching the game via --run.
    errors: list[str] = []
    for key, value in updates.items():
        err = validate_value(key, value)
        if err is not None:
            errors.append(f"invalid value for '{key}': {value!r} ({err})")
    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        sys.exit(1)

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

    # Validate all keys against the files before backing up or modifying
    # anything, so a typo or bad value never leaves partial edits behind.
    searched = ", ".join(f"{p.parent.name}/{p.name}" for p in cfg_paths)
    for key, hits in matches.items():
        if not hits:
            errors.append(f"'{key}' not found in {searched}")
        elif len(hits) > 1:
            where = ", ".join(f"{p.parent.name}/{p.name}:{i + 1}" for p, i in hits)
            errors.append(f"'{key}' appears on {len(hits)} lines ({where}) - can't tell which one you mean")
        else:
            path, i = hits[0]
            m = cvar_re.match(file_lines[path][i])
            old = m.group(2)
            err = validate_value(key, updates[key], existing=old)
            if err is not None:
                errors.append(f"invalid value for '{key}': {updates[key]!r} ({err})")

    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        sys.exit(1)

    backed_up: set[Path] = set()

    def backup(path: Path) -> None:
        if path not in backed_up:
            backup_path = path.with_suffix(path.suffix + ".bak")
            shutil.copy2(path, backup_path)
            backed_up.add(path)
            print(bold(f"Updating {path} (backup: {backup_path.name}):"))

    for key, value in updates.items():
        path, i = matches[key][0]
        lines = file_lines[path]
        m = cvar_re.match(lines[i])
        old, eol = m.group(2), m.group(3) or ""

        if old == value:
            print(f"  {key}: {yellow(f'already {value}')}")
            continue

        backup(path)
        lines[i] = f'set {key} "{value}"{eol}'
        print(f"  {key}: {old} -> {green(value)}")

    for path, lines in file_lines.items():
        if path in backed_up:
            path.write_text("".join(lines))


if __name__ == "__main__":
    main()
