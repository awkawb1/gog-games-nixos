#!/usr/bin/env python3
"""Update Call of Cthulhu: DCoTE's display settings in settings-user.reg.

Rather than going through CoCDCoTELauncher.exe (the game's Settings
tool, skipped at launch - see package.nix) or hand-editing the
export, this takes arbitrary Key=Value pairs matching the registry
value names under HKCU\\Software\\Bethesda Softworks\\Call Of
Cthulhu DCoTE\\Settings, so it covers every value in the export,
not just a handful. Values are given in the same decimal form as
set-dao-settings (ScreenWidth=1920), never the dword:00000780 hex
the .reg file itself stores; the script converts both ways.

Display settings live in the Windows registry, not a config file:
package.nix exports that key to
~/.local/share/call-of-cthulhu-dark-corners-of-the-earth/settings-user.reg
on exit (winAppPostRun) and re-imports it on the next launch
(winAppPreRun). This script edits the export in place - same
encoding (UTF-16LE with BOM) and CRLF endings Wine wrote, so
`wine reg import` still accepts it - and the next launch picks
the change up. It deliberately does not touch the encrypted
Options\\Configuration.Data next to it (per PCGamingWiki that
file is encrypted; in-game/launcher options like audio and
mouse sensitivity live there, so there's no text format to edit).

The file only exists after the game has been run at least once
(the export happens on exit). Pass --run to launch the game first
if it's missing, so it gets created - the script waits for that
run to exit, then proceeds.

Note ScreenWidth=800 won't stick: package.nix's winAppPreRun
treats 800 as "still the installer's 800x600 default" and bumps
the resolution to the detected display mode, so set the
resolution you actually want instead.

Usage: set-call-of-cthulhu-dark-corners-of-the-earth-settings [--run] Key=Value [Key=Value ...]

Examples:
  set-call-of-cthulhu-dark-corners-of-the-earth-settings ScreenWidth=1920 ScreenHeight=1080
  set-call-of-cthulhu-dark-corners-of-the-earth-settings RefreshRate=60 ActivateSubtitles=0
  set-call-of-cthulhu-dark-corners-of-the-earth-settings --run ScreenWidth=1920

Known useful keys (see settings-user.reg's [...\\Settings] stanza):
  ScreenWidth, ScreenHeight, RefreshRate
  MultisampleMode (launcher anti-aliasing), ActivateSubtitles
  Adapter, AdapterName, Language, VideoModeSet

Edits $HOME/.local/share/call-of-cthulhu-dark-corners-of-the-earth/settings-user.reg
in place (backed up to settings-user.reg.bak first).
"""

import codecs
import re
import shutil
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path

REG_PATH = (
    Path.home()
    / ".local/share/call-of-cthulhu-dark-corners-of-the-earth/settings-user.reg"
)
FLAKE_ATTR = "call-of-cthulhu-dark-corners-of-the-earth"

INT_RE = re.compile(r"^-?\d+$")
UNSIGNED_RE = re.compile(r"^\d+$")
DWORD_MAX = 0xFFFFFFFF

Validator = Callable[[str], str | None]
# A parsed registry value: ("dword", int) | ("string", str) | ("other", raw_rhs).
ParsedValue = tuple[str, int | str]

SECTION_RE = re.compile(r"^\[(.*)\][ \t]*(\r?\n)?$")
VALUE_RE = re.compile(r'^"([^"\r\n]+)"=([^\r\n]*?)(\r?\n)?$')
DWORD_RE = re.compile(r"^dword:([0-9a-fA-F]{8})$")
STRING_RE = re.compile(r'^"((?:\\.|[^"\\])*)"$')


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


def _non_empty_line(value: str) -> str | None:
    if not value:
        return "expected non-empty value"
    if any(ch in value for ch in ("\r", "\n", "\0")):
        return "expected value with no newlines"
    return None


VALIDATORS: dict[str, Validator] = {
    # [HKEY_CURRENT_USER\...\Call Of Cthulhu DCoTE\Settings]
    "ScreenWidth": _int_range(320, 16384),
    "ScreenHeight": _int_range(200, 16384),
    "RefreshRate": _int_range(1, 1000),
    "ActivateSubtitles": _int_range(0, note="2 in a fresh export; exact enum undocumented"),
    "Adapter": _int_range(0),
    "MultisampleMode": _int_range(0, note="launcher anti-aliasing setting, raw value"),
    "VideoModeSet": _int_range(0),
    "AdapterName": _non_empty_line,
    "Executable": _non_empty_line,
    "Language": _non_empty_line,
}

# Registry types the keys above are stored as in settings-user.reg -
# checked against the file, so a value whose type changed under us
# (or a hand-edited file) errors instead of being silently rewritten
# in a different type.
DWORD_KEYS = {
    "ScreenWidth",
    "ScreenHeight",
    "RefreshRate",
    "ActivateSubtitles",
    "Adapter",
    "MultisampleMode",
    "VideoModeSet",
}
STRING_KEYS = {"AdapterName", "Executable", "Language"}


def validate_value(key: str, value: str, existing: ParsedValue | None = None) -> str | None:
    if not value:
        return "value cannot be empty"
    if any(ch in value for ch in ("\r", "\n", "\0")):
        return "value cannot contain newlines"
    validator = VALIDATORS.get(key)
    if validator is not None:
        err = validator(value)
        if err is not None:
            return err
        # Known keys with a floor/cap validator can still overflow a
        # dword (Adapter, say); the file stores 32-bit values only.
        if existing is not None and existing[0] == "dword":
            if not UNSIGNED_RE.fullmatch(value) or int(value) > DWORD_MAX:
                return f"expected unsigned 32-bit integer (current value is dword:{existing[1]:08x} = {existing[1]})"
        return None
    # Fallback for values without an explicit rule: preserve whatever
    # type the export already stores them as.
    if existing is not None:
        if existing[0] == "dword":
            if not UNSIGNED_RE.fullmatch(value) or int(value) > DWORD_MAX:
                return f"expected unsigned 32-bit integer (current value is dword:{existing[1]:08x} = {existing[1]})"
        elif existing[0] == "other":
            return (
                f"stored as unsupported registry type '{existing[1]}' in "
                "settings-user.reg - edit the file by hand instead"
            )
    return None


def decode_reg(raw: bytes) -> tuple[str, bytes, str]:
    """Decode a .reg export, remembering its exact encoding.

    Wine's `reg export` writes "Windows Registry Editor Version
    5.00" files as UTF-16LE with a BOM and CRLF endings, and
    winAppPreRun re-imports the file with `wine reg import` - so
    write back byte-for-byte the same encoding we read, whatever
    it was (hand-edited UTF-8/ANSI files keep their encoding too).
    """
    for bom, codec in (
        (codecs.BOM_UTF16_LE, "utf-16-le"),
        (codecs.BOM_UTF16_BE, "utf-16-be"),
        (codecs.BOM_UTF8, "utf-8"),
    ):
        if raw.startswith(bom):
            return raw[len(bom) :].decode(codec), bom, codec
    try:
        return raw.decode("utf-8"), b"", "utf-8"
    except UnicodeDecodeError:
        return raw.decode("latin-1"), b"", "latin-1"


def encode_reg(text: str, bom: bytes, codec: str) -> bytes:
    return bom + text.encode(codec)


def unescape_reg_string(inner: str) -> str:
    return re.sub(r"\\(.)", r"\1", inner)


def escape_reg_string(value: str) -> str:
    return value.replace("\\", "\\\\").replace('"', '\\"')


def parse_value(rhs: str) -> ParsedValue:
    if m := DWORD_RE.fullmatch(rhs):
        return ("dword", int(m.group(1), 16))
    if m := STRING_RE.fullmatch(rhs):
        return ("string", unescape_reg_string(m.group(1)))
    return ("other", rhs)


def find_flake_ref() -> str:
    # The installed copy of this script lives in the Nix store, which
    # has no flake.nix next to it - so look for the checkout by
    # walking up from both the script (repo-checkout runs) and the
    # cwd (nix shell / just runs from the repo root), falling back
    # to a plain ".#<attr>" that nix resolves from the cwd upward.
    for start in (Path(__file__).resolve().parent, Path.cwd()):
        for parent in (start, *start.parents):
            if (parent / "flake.nix").is_file():
                return str(parent)
    return f".#{FLAKE_ATTR}"


def format_value(parsed: ParsedValue) -> str:
    return str(parsed[1])


USE_COLOR = sys.stdout.isatty()


def color(code: str, text: str) -> str:
    return f"\033[{code}m{text}\033[0m" if USE_COLOR else text


def bold(text: str) -> str:
    return color("1", text)


def green(text: str) -> str:
    return color("32", text)


def yellow(text: str) -> str:
    return color("33", text)


def cyan(text: str) -> str:
    return color("36", text)


def usage(message: str | None = None) -> None:
    if message:
        print(f"error: {message}", file=sys.stderr)
    print(
        f"Usage: {Path(sys.argv[0]).name} [--run] Key=Value [Key=Value ...]",
        file=sys.stderr,
    )
    sys.exit(1)


def print_help() -> None:
    script = Path(sys.argv[0]).name
    print(bold("Update Call of Cthulhu: DCoTE's display settings in settings-user.reg."))
    print()
    print("Rather than going through CoCDCoTELauncher.exe (the game's Settings")
    print("tool, skipped at launch - see package.nix) or hand-editing the")
    print("export, this takes arbitrary Key=Value pairs matching the registry")
    print("value names under HKCU\\Software\\Bethesda Softworks\\Call Of Cthulhu")
    print("DCoTE\\Settings, so it covers every value in the export, not just")
    print("a handful. Values are decimal (ScreenWidth=1920), never the")
    print("dword:00000780 hex the .reg file itself stores.")
    print()
    print("Display settings live in the Windows registry, not a config file:")
    print("package.nix exports that key to settings-user.reg on exit")
    print("(winAppPostRun) and re-imports it on the next launch (winAppPreRun).")
    print("This script edits the export in place - same UTF-16LE-with-BOM")
    print("encoding and CRLF endings Wine wrote, so `wine reg import` still")
    print("accepts it. It deliberately does not touch the encrypted")
    print("Options\\Configuration.Data next to it (in-game/launcher options")
    print("like audio and mouse sensitivity live there).")
    print()
    print("The file only exists after the game has been run at least once")
    print(f"(the export happens on exit). Pass {cyan('--run')} to launch the")
    print("game first if it's missing, so it gets created - the script waits")
    print("for that run to exit, then proceeds.")
    print()
    print(f"Note {cyan('ScreenWidth=800')} won't stick: winAppPreRun treats 800")
    print("as the installer's 800x600 default and bumps it to the detected")
    print("display mode, so set the resolution you actually want instead.")
    print()
    print(bold("Usage:"), f"{script} [{cyan('--run')}] {cyan('Key=Value')} [{cyan('Key=Value')} ...]")
    print()
    print(bold("Examples:"))
    print(f"  {green(f'{script} ScreenWidth=1920 ScreenHeight=1080')}")
    print(f"  {green(f'{script} RefreshRate=60 ActivateSubtitles=0')}")
    print(f"  {green(f'{script} --run ScreenWidth=1920')}")
    print()
    print(bold("Known useful keys") + " (see settings-user.reg's [...\\Settings] stanza):")
    print(f"  {cyan('ScreenWidth')}, {cyan('ScreenHeight')}, {cyan('RefreshRate')}")
    print(f"  {cyan('MultisampleMode')} (launcher anti-aliasing), {cyan('ActivateSubtitles')}")
    print(f"  {cyan('Adapter')}, {cyan('AdapterName')}, {cyan('Language')}, {cyan('VideoModeSet')}")
    print()
    print(f"Edits {REG_PATH}")
    print("in place (backed up to settings-user.reg.bak first).")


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

    # Validate format and known-key rules up front before touching
    # files or launching the game via --run.
    errors: list[str] = []
    for key, value in updates.items():
        err = validate_value(key, value)
        if err is not None:
            errors.append(f"invalid value for '{key}': {value!r} ({err})")
    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        sys.exit(1)

    if not REG_PATH.exists():
        if not run_first:
            usage(
                f"{REG_PATH} doesn't exist yet - run "
                "call-of-cthulhu-dark-corners-of-the-earth at least once "
                "first, or pass --run to do that now."
            )
        print(f"{REG_PATH} doesn't exist yet - launching the game to create it...")
        result = subprocess.run(["nix", "run", f"{find_flake_ref()}#{FLAKE_ATTR}"])
        if result.returncode != 0:
            usage(f"call-of-cthulhu-dark-corners-of-the-earth exited with status {result.returncode}")
        if not REG_PATH.exists():
            usage(f"{REG_PATH} still doesn't exist after running the game.")

    text, bom, codec = decode_reg(REG_PATH.read_bytes())
    lines = text.splitlines(keepends=True)

    # Map each requested key to every line where `"Key"=...` appears,
    # across all stanzas - the export has one [...\Settings] stanza,
    # but this still checks rather than silently picking the
    # first/wrong match if that ever changes (like set-dao-settings).
    # Each hit keeps the value name as written in the file, so
    # rewriting preserves its exact spelling.
    matches: dict[str, list[tuple[int, str, str, ParsedValue]]] = {key: [] for key in updates}
    section = ""
    for i, line in enumerate(lines):
        if m := SECTION_RE.match(line):
            section = m.group(1)
            continue
        m = VALUE_RE.match(line)
        if m and m.group(1) in updates:
            matches[m.group(1)].append((i, m.group(1), section, parse_value(m.group(2))))

    # Validate all keys against the file before backing up or
    # modifying anything, so a typo or bad value never leaves
    # partial edits behind.
    for key, hits in matches.items():
        if not hits:
            errors.append(f"'{key}' not found in {REG_PATH.name}")
        elif len(hits) > 1:
            where = ", ".join(f"{s.rsplit(chr(92), 1)[-1]}:{i + 1}" for i, _, s, _ in hits)
            errors.append(f"'{key}' appears on {len(hits)} lines ({where}) - can't tell which one you mean")
        else:
            _, _, _, existing = hits[0]
            if key in DWORD_KEYS and existing[0] != "dword":
                errors.append(f"'{key}' is stored as {existing[0]} in {REG_PATH.name}, expected dword")
            elif key in STRING_KEYS and existing[0] != "string":
                errors.append(f"'{key}' is stored as {existing[0]} in {REG_PATH.name}, expected a string")
            else:
                err = validate_value(key, updates[key], existing=existing)
                if err is not None:
                    errors.append(f"invalid value for '{key}': {updates[key]!r} ({err})")

    if errors:
        for err in errors:
            print(f"error: {err}", file=sys.stderr)
        sys.exit(1)

    backed_up = False
    backup_path = REG_PATH.with_suffix(REG_PATH.suffix + ".bak")

    for key, value in updates.items():
        i, file_key, _section, existing = matches[key][0]
        eol = "\r\n" if lines[i].endswith("\r\n") else "\n" if lines[i].endswith("\n") else ""
        kind, old = existing

        unchanged = (kind == "dword" and int(value) == old) or (
            kind == "string" and value == old
        )
        if unchanged:
            print(f"  {key}: {yellow(f'already {value}')}")
            continue

        if not backed_up:
            shutil.copy2(REG_PATH, backup_path)
            backed_up = True
            print(bold(f"Updating {REG_PATH.name} (backup: {backup_path.name}):"))

        if kind == "dword":
            lines[i] = f'"{file_key}"=dword:{int(value):08x}{eol}'
        else:  # string - "other" was rejected in validation above
            lines[i] = f'"{file_key}"="{escape_reg_string(value)}"{eol}'
        print(f"  {key}: {format_value(existing)} -> {green(value)}")

    if backed_up:
        REG_PATH.write_bytes(encode_reg("".join(lines), bom, codec))

    if "ScreenWidth" in updates and UNSIGNED_RE.fullmatch(updates["ScreenWidth"]) and int(updates["ScreenWidth"]) == 800:
        print(
            yellow("  note: ScreenWidth=800 reads as the installer's default, so")
            + " winAppPreRun will bump it to the detected display mode next launch."
        )


if __name__ == "__main__":
    main()
