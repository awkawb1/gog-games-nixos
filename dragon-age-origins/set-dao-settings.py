#!/usr/bin/env python3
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

Usage: set-dao-settings [--run] Key=Value [Key=Value ...]

Examples:
  set-dao-settings ResolutionWidth=1920 ResolutionHeight=1080
  set-dao-settings FullScreen=0
  set-dao-settings DisableAspectRatioCorrection=1
  set-dao-settings --run FullScreen=0

Known useful keys (see DragonAge.ini's [VideoOptions]/[Movies] sections
for the full list):
  ResolutionWidth, ResolutionHeight, FullScreen (0/1)
  DisableAspectRatioCorrection (0/1) - fixes cutscenes/movies rendering
    below or off the visible screen at widescreen resolutions (a known
    DA:O bug, not just a Wine issue)

Edits $HOME/.local/share/dragon-age-origins/saves/Settings/DragonAge.ini
in place (backed up to DragonAge.ini.bak first).
"""

import math
import re
import shutil
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path

INI_PATH = Path.home() / ".local/share/dragon-age-origins/saves/Settings/DragonAge.ini"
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


def _int_choices(choices: tuple[int, ...], *, note: str = "") -> Validator:
    allowed = {str(c) for c in choices}
    opts = ", ".join(str(c) for c in choices)

    def check(value: str) -> str | None:
        if value not in allowed:
            return f"expected one of: {opts}{f' ({note})' if note else ''}"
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
    # [VideoOptions]
    "FullScreen": _bool_val,
    "ResolutionWidth": _int_range(320, 16384),
    "ResolutionHeight": _int_range(200, 16384),
    "RefreshRate": _int_range(1, 1000),
    "UseVSync": _bool_val,
    "UseTrilinearFiltering": _bool_val,
    "UseTripleBuffering": _bool_val,
    "UseDesktopGamma": _bool_val,
    "Gamma": _float_range(0.0, 2.0),
    "TexturePack": _int_range(0, 2, note="0=Low, 1=Medium, 2=High"),
    "EnableShadows": _bool_val,
    "EnableFrameBufferEffects": _bool_val,
    "AntialiasingLevel": _int_choices((0, 2, 4, 8)),
    "AnisotropicFilteringLevel": _int_choices((0, 1, 2, 4, 8, 16)),
    "GraphicsDetailLevel": _int_range(0, 3, note="0=Low .. 3=Very High"),
    "ForceLowSettings": _bool_val,
    "DisableMRT": _bool_val,
    "DisableAspectRatioCorrection": _bool_val,
    # [Movies]
    "DisableIntroMovies": _bool_val,
    "FirstRun": _bool_val,
    # [AudioOptions]
    "SoundDisabled": _bool_val,
    "SFXDisabled": _bool_val,
    "DialogDisabled": _bool_val,
    "MusicDisabled": _bool_val,
    "MusicSystemDisabled": _bool_val,
    "UseStereoSound": _bool_val,
    "SoundFXVolume": _float_range(0.0, 10.0),
    "DialogVolume": _float_range(0.0, 10.0),
    "MusicVolume": _float_range(0.0, 10.0),
    # [ControlOptions]
    "InvertXAxis": _bool_val,
    "InvertYAxis": _bool_val,
    "SwapMouseButtons": _bool_val,
    "MouseSensitivity": _float_range(0.0, strict_lo=True),
    "MouseZoomSensitivity": _float_range(0.0, strict_lo=True),
    # [GameOptions]
    "Locale": _non_empty_token,
    "VOLanguage": _non_empty_token,
    "DifficultyLevel": _int_range(0, 3, note="0=Casual, 1=Normal, 2=Hard, 3=Nightmare"),
    "SubtitlesLevel": _int_range(0, 2, note="0=Off, 1=On, 2=All"),
    "ShowGore": _bool_val,
    "ShowTutorials": _bool_val,
    "PlotAssist": _bool_val,
    "AutoPauseCombat": _bool_val,
    "AutoSave": _bool_val,
    "ShowPartyDamageNumbers": _bool_val,
    "ShowHostileDamageNumbers": _bool_val,
    "ShowSpecialMoveFloaties": _bool_val,
    "AchievementDisplayTime": _int_range(0),
    "LootShimmer": _bool_val,
    "SkipWelcomeMessage": _bool_val,
    "ScreenEdgePanning": _bool_val,
    # [OnlineOptions]
    "EnableOnlineTelemetry": _bool_val,
    "AutoScreenshots": _bool_val,
    "AutoScreenshotsNotification": _bool_val,
    "AutoUploadScreenshot": _bool_val,
    "AutoUploadProfile": _bool_val,
    "EnableOnlineAutoLogin": _bool_val,
    "EnableOneTimeOnlineAutoLogin": _bool_val,
    "EnableOnlineFeatures": _bool_val,
    "EnableOnlineStats": _bool_val,
    "AutoDownloadOffers": _bool_val,
    "InstallPromptInGame": _bool_val,
    "AutoDownloadOldEntitlements": _bool_val,
    "AutoUploadAchievements": _bool_val,
    "AutoUploadStats": _bool_val,
    "ScreenshotFilterOption": _bool_val,
    "ShownServerClosed": _bool_val,
}


def validate_value(key: str, value: str, existing: str | None = None) -> str | None:
    if not value:
        return "value cannot be empty"
    if any(ch in value for ch in ("\r", "\n")):
        return "value cannot contain newlines"
    validator = VALIDATORS.get(key)
    if validator is not None:
        return validator(value)
    # Fallback for keys without an explicit rule: preserve numeric types.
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
        match = re.match(r"^([A-Za-z0-9_]+)=(.*)$", arg, re.DOTALL)
        if not match:
            usage(f"'{arg}' isn't in Key=Value form")
        key, value = match.group(1), match.group(2)
        updates[key] = value

    # Validate format and known-key rules up front before touching files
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

    if not INI_PATH.exists():
        if not run_first:
            usage(
                f"{INI_PATH} doesn't exist yet - run dragon-age-origins at least "
                "once first, or pass --run to do that now."
            )
        print(f"{INI_PATH} doesn't exist yet - launching dragon-age-origins to create it...")
        result = subprocess.run(["nix", "run", f"{REPO_ROOT}#dao"])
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

    # Validate all keys against the file before backing up or modifying
    # anything, so a typo or bad value never leaves partial edits behind.
    for key, idxs in matches.items():
        if not idxs:
            errors.append(f"'{key}' not found in {INI_PATH.name}")
        elif len(idxs) > 1:
            errors.append(f"'{key}=' appears on {len(idxs)} lines - can't tell which one you mean")
        else:
            i = idxs[0]
            eol = "\r\n" if lines[i].endswith("\r\n") else "\n" if lines[i].endswith("\n") else ""
            old = lines[i][len(key) + 1 : len(lines[i]) - len(eol)]
            err = validate_value(key, updates[key], existing=old)
            if err is not None:
                errors.append(f"invalid value for '{key}': {updates[key]!r} ({err})")

    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        sys.exit(1)

    backed_up = False
    backup_path = INI_PATH.with_suffix(INI_PATH.suffix + ".bak")

    for key, value in updates.items():
        i = matches[key][0]
        eol = "\r\n" if lines[i].endswith("\r\n") else "\n" if lines[i].endswith("\n") else ""
        old = lines[i][len(key) + 1 : len(lines[i]) - len(eol)]

        if old == value:
            print(f"  {key}: {yellow(f'already {value}')}")
            continue

        if not backed_up:
            shutil.copy2(INI_PATH, backup_path)
            backed_up = True
            print(bold(f"Updating {INI_PATH.name} (backup: {backup_path.name}):"))

        lines[i] = f"{key}={value}{eol}"
        print(f"  {key}: {old} -> {green(value)}")

    if backed_up:
        INI_PATH.write_text("".join(lines))


if __name__ == "__main__":
    main()
