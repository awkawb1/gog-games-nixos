#!/usr/bin/env nix-shell
#!nix-shell -i python3 -p python3
"""Update Dragon Age: Origins' settings directly in DragonAge.ini.

Rather than going through DAOriginsConfig.exe or the in-game menu
(and rather than hardcoding a flag per setting), this takes arbitrary
Key=Value pairs matching DragonAge.ini's own key names, so it covers
every setting in the file, not just a handful.

Useful for setting things once outside the game - e.g. to test
windowed mode, or to avoid the in-game resolution-change crash
documented in MEMORY.md by never triggering a live device reset.

The file only exists after the game has been run at least once (it's
persisted outside the Wine prefix via package.nix's fileMap). Pass
--run to launch dragon-age-origins first if it's missing, so it gets
created - the script waits for that run to exit, then proceeds.

Usage: scripts/set-dao-settings.py [--run] Key=Value [Key=Value ...]

Examples:
  scripts/set-dao-settings.py ResolutionWidth=1920 ResolutionHeight=1080
  scripts/set-dao-settings.py FullScreen=0
  scripts/set-dao-settings.py DisableAspectRatioCorrection=1
  scripts/set-dao-settings.py --run FullScreen=0

Known useful keys (see DragonAge.ini's [VideoOptions]/[Movies] sections
for the full list):
  ResolutionWidth, ResolutionHeight, FullScreen (0/1)
  DisableAspectRatioCorrection (0/1) - fixes cutscenes/movies rendering
    below or off the visible screen at widescreen resolutions (a known
    DA:O bug, not just a Wine issue)

Edits $HOME/.local/share/dragon-age-origins/saves/Settings/DragonAge.ini
in place (backed up to DragonAge.ini.bak first).
"""

import re
import shutil
import subprocess
import sys
from pathlib import Path

INI_PATH = Path.home() / ".local/share/dragon-age-origins/saves/Settings/DragonAge.ini"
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
    print(bold("Update Dragon Age: Origins' settings directly in DragonAge.ini."))
    print()
    print("Rather than going through DAOriginsConfig.exe or the in-game menu")
    print("(and rather than hardcoding a flag per setting), this takes arbitrary")
    print(f"{cyan('Key=Value')} pairs matching DragonAge.ini's own key names, so it covers")
    print("every setting in the file, not just a handful.")
    print()
    print("Useful for setting things once outside the game - e.g. to test")
    print("windowed mode, or to avoid the in-game resolution-change crash")
    print("documented in MEMORY.md by never triggering a live device reset.")
    print()
    print("The file only exists after the game has been run at least once (it's")
    print("persisted outside the Wine prefix via package.nix's fileMap). Pass")
    print(f"{cyan('--run')} to launch dragon-age-origins first if it's missing, so it gets")
    print("created - the script waits for that run to exit, then proceeds.")
    print()
    print(bold("Usage:"), f"{script} [{cyan('--run')}] {cyan('Key=Value')} [{cyan('Key=Value')} ...]")
    print()
    print(bold("Examples:"))
    print(f"  {green(f'{script} ResolutionWidth=1920 ResolutionHeight=1080')}")
    print(f"  {green(f'{script} FullScreen=0')}")
    print(f"  {green(f'{script} DisableAspectRatioCorrection=1')}")
    print(f"  {green(f'{script} --run FullScreen=0')}")
    print()
    print(bold("Known useful keys") + " (see DragonAge.ini's [VideoOptions]/[Movies] sections")
    print("for the full list):")
    print(f"  {cyan('ResolutionWidth')}, {cyan('ResolutionHeight')}, {cyan('FullScreen')} (0/1)")
    print(f"  {cyan('DisableAspectRatioCorrection')} (0/1) - fixes cutscenes/movies rendering")
    print("    below or off the visible screen at widescreen resolutions (a known")
    print("    DA:O bug, not just a Wine issue)")
    print()
    print(f"Edits {Path.home()}/.local/share/dragon-age-origins/saves/Settings/DragonAge.ini")
    print("in place (backed up to DragonAge.ini.bak first).")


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

    if not INI_PATH.exists():
        if not run_first:
            usage(
                f"{INI_PATH} doesn't exist yet - run dragon-age-origins at least "
                "once first, or pass --run to do that now."
            )
        print(f"{INI_PATH} doesn't exist yet - launching dragon-age-origins to create it...")
        result = subprocess.run(["nix", "run", f"{REPO_ROOT}#dragon-age-origins"])
        if result.returncode != 0:
            usage(f"dragon-age-origins exited with status {result.returncode}")
        if not INI_PATH.exists():
            usage(f"{INI_PATH} still doesn't exist after running the game.")

    lines = INI_PATH.read_text().splitlines(keepends=True)

    # Map each requested key to every line index where "Key=" starts a
    # line, across all sections - DragonAge.ini has no duplicate key
    # names across its sections, but this still checks rather than
    # silently picking the first/wrong match if that ever changes.
    matches: dict[str, list[int]] = {key: [] for key in updates}
    for i, line in enumerate(lines):
        for key in updates:
            if line.startswith(f"{key}="):
                matches[key].append(i)

    for key, idxs in matches.items():
        if len(idxs) > 1:
            usage(f"'{key}=' appears on {len(idxs)} lines - can't tell which one you mean")

    backup_path = INI_PATH.with_suffix(INI_PATH.suffix + ".bak")
    shutil.copy2(INI_PATH, backup_path)

    print(bold(f"Updating {INI_PATH.name} (backup: {backup_path.name}):"))

    for key, value in updates.items():
        idxs = matches[key]
        if not idxs:
            print(f"  {key}: {red('not found - left unchanged')}")
            continue

        i = idxs[0]
        eol = "\r\n" if lines[i].endswith("\r\n") else "\n" if lines[i].endswith("\n") else ""
        old = lines[i][len(key) + 1 : len(lines[i]) - len(eol)]

        if old == value:
            print(f"  {key}: {yellow(f'already {value}')}")
            continue

        lines[i] = f"{key}={value}{eol}"
        print(f"  {key}: {old} -> {green(value)}")

    INI_PATH.write_text("".join(lines))


if __name__ == "__main__":
    main()
