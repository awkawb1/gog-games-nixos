#!/usr/bin/env python3
"""View and edit Fallout Community Edition config files for Fallout 1 and 2."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import sys
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Game:
    title: str
    data_directory: str
    display_file: str
    config_file: str

    @property
    def files(self) -> tuple[str, str]:
        return (self.display_file, self.config_file)


GAMES = {
    "fallout": Game(
        title="Fallout",
        data_directory="fallout-ce",
        display_file="f1_res.ini",
        config_file="fallout.cfg",
    ),
    "fallout-2": Game(
        title="Fallout 2",
        data_directory="fallout2-ce",
        display_file="f2_res.ini",
        config_file="fallout2.cfg",
    ),
}

SECTION_RE = re.compile(r"^\s*\[([^\]\r\n]+)\]\s*(?:[;#].*)?$")
NAME_RE = re.compile(r"^[A-Za-z0-9_-]+$")
INTEGER_RE = re.compile(r"^[+-]?\d+$")
FLOAT_RE = re.compile(r"^[+-]?(?:\d+(?:\.\d*)?|\.\d+)$")
BOOLEAN_KEYS = {"windowed", "scale_2x"}
POSITIVE_INTEGER_KEYS = {"scr_width", "scr_height"}


@dataclass(frozen=True)
class Entry:
    line_number: int
    section: str | None
    key: str
    left: str
    value_prefix: str
    value: str
    line_ending: str


@dataclass
class SectionSpan:
    name: str
    end: int


@dataclass(frozen=True)
class Assignment:
    section: str | None
    key: str
    value: str


class SettingsError(Exception):
    pass


def data_directory(game: Game) -> Path:
    data_home = Path(
        os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
    ).expanduser()
    return data_home / game.data_directory


def split_line_ending(line: str) -> tuple[str, str]:
    if line.endswith("\r\n"):
        return line[:-2], "\r\n"
    if line.endswith(("\n", "\r")):
        return line[:-1], line[-1:]
    return line, ""


def parse_config(lines: list[str]) -> tuple[list[Entry], list[SectionSpan]]:
    entries: list[Entry] = []
    sections: list[SectionSpan] = []
    current_section: str | None = None
    current_span: SectionSpan | None = None

    for line_number, line in enumerate(lines):
        body, line_ending = split_line_ending(line)
        section_match = SECTION_RE.fullmatch(body)
        if section_match:
            if current_span is not None:
                current_span.end = line_number
            current_section = section_match.group(1).strip()
            current_span = SectionSpan(current_section, len(lines))
            sections.append(current_span)
            continue

        stripped = body.lstrip()
        if not stripped or stripped.startswith(("#", ";")) or "=" not in body:
            continue

        left, right = body.split("=", 1)
        key = left.strip()
        if not key:
            continue
        value_prefix = right[: len(right) - len(right.lstrip())]
        entries.append(
            Entry(
                line_number=line_number,
                section=current_section,
                key=key,
                left=left,
                value_prefix=value_prefix,
                value=right[len(value_prefix) :],
                line_ending=line_ending,
            )
        )

    return entries, sections


def parse_assignment(argument: str) -> Assignment:
    if "=" not in argument:
        raise SettingsError(f"{argument!r} is not in KEY=VALUE form")

    left, value = argument.split("=", 1)
    if not value:
        raise SettingsError(f"{left!r} has an empty value")
    if any(character in value for character in ("\r", "\n", "\x00")):
        raise SettingsError(f"{left!r} contains a newline or NUL in its value")

    section: str | None = None
    key = left
    if "." in left:
        section, key = left.split(".", 1)
        if not section:
            raise SettingsError(f"{left!r} has an empty section name")
    if not NAME_RE.fullmatch(key):
        raise SettingsError(
            f"{left!r} must use KEY or SECTION.KEY "
            "(letters, numbers, underscores, and hyphens)"
        )
    if section is not None and (
        not section.strip() or any(c in section for c in "[]\r\n")
    ):
        raise SettingsError(f"{left!r} has an invalid section name")

    return Assignment(section=section, key=key, value=value)


def validate_value(key: str, value: str, current: str | None) -> str | None:
    normalized_key = key.casefold()

    if normalized_key in BOOLEAN_KEYS and value not in ("0", "1"):
        return "expected 0 or 1"
    if normalized_key in POSITIVE_INTEGER_KEYS:
        if (
            not INTEGER_RE.fullmatch(value)
            or value.startswith("-")
            or not value.lstrip("+0")
        ):
            return "expected a positive integer"

    if current is not None:
        if INTEGER_RE.fullmatch(current) and not INTEGER_RE.fullmatch(value):
            return f"expected an integer (current value is {current!r})"
        if FLOAT_RE.fullmatch(current) and not FLOAT_RE.fullmatch(value):
            return f"expected a number (current value is {current!r})"
    return None


def read_lines(path: Path) -> list[str]:
    with path.open("r", encoding="utf-8", newline="") as handle:
        return handle.readlines()


def write_lines(path: Path, lines: list[str]) -> None:
    with path.open("w", encoding="utf-8", newline="") as handle:
        handle.writelines(lines)


def default_line_ending(lines: list[str]) -> str:
    for line in lines:
        _, line_ending = split_line_ending(line)
        if line_ending:
            return line_ending
    return "\n"


def show_files(game: Game, directory: Path, filenames: list[str]) -> int:
    existing = 0
    print(f"{game.title} settings in {directory}:")
    for filename in filenames:
        path = directory / filename
        print(f"\n--- {filename} ---")
        if not path.is_file():
            print(f"Not found: {path}")
            print("Launch the game once to create its settings files.")
            continue

        existing += 1
        content = path.read_text(encoding="utf-8")
        if content:
            sys.stdout.write(content)
            if not content.endswith("\n"):
                print()
        else:
            print("(empty)")

    return 0 if existing else 1


def apply_assignments(path: Path, assignments: list[Assignment]) -> int:
    lines = read_lines(path)
    entries, sections = parse_config(lines)
    replacements: dict[int, str] = {}
    insertions: dict[int, list[str]] = {}
    seen_targets: set[tuple[object, ...]] = set()
    messages: list[str] = []
    changed = False
    line_ending = default_line_ending(lines)

    for assignment in assignments:
        key_folded = assignment.key.casefold()
        section_folded = (
            assignment.section.casefold() if assignment.section is not None else None
        )
        matches = [
            entry
            for entry in entries
            if entry.key.casefold() == key_folded
            and (
                section_folded is None
                or (
                    entry.section is not None
                    and entry.section.casefold() == section_folded
                )
            )
        ]

        if len(matches) > 1:
            if assignment.section is None:
                raise SettingsError(
                    f"{assignment.key!r} appears more than once in {path.name}; "
                    "qualify it as SECTION.KEY=VALUE"
                )
            raise SettingsError(
                f"{assignment.section}.{assignment.key} appears more than once "
                f"in {path.name}"
            )

        if matches:
            entry = matches[0]
            target = ("line", entry.line_number)
            current = entry.value
            label = f"{entry.section}.{entry.key}" if entry.section else entry.key
        else:
            if assignment.section is None:
                raise SettingsError(
                    f"{assignment.key!r} was not found in {path.name}; "
                    "use SECTION.KEY=VALUE to add it to an existing section"
                )
            section_matches = [
                section
                for section in sections
                if section.name.casefold() == section_folded
            ]
            if not section_matches:
                raise SettingsError(
                    f"section {assignment.section!r} was not found in {path.name}"
                )
            if len(section_matches) > 1:
                raise SettingsError(
                    f"section {assignment.section!r} appears more than once "
                    f"in {path.name}"
                )

            section = section_matches[0]
            target = ("new", section.name.casefold(), key_folded)
            current = None
            label = f"{section.name}.{assignment.key}"

        if target in seen_targets:
            raise SettingsError(f"{label} was specified more than once")
        seen_targets.add(target)

        error = validate_value(assignment.key, assignment.value, current)
        if error is not None:
            raise SettingsError(
                f"invalid value for {label}: {assignment.value!r} ({error})"
            )

        if current == assignment.value:
            messages.append(f"  {label}: already {current}")
            continue

        changed = True
        old_value = current if current is not None else "(new)"
        messages.append(f"  {label}: {old_value} -> {assignment.value}")

        if matches:
            entry = matches[0]
            replacements[entry.line_number] = (
                f"{entry.left}={entry.value_prefix}{assignment.value}{entry.line_ending}"
            )
        else:
            section = section_matches[0]
            insertions.setdefault(section.end, []).append(
                f"{assignment.key}={assignment.value}{line_ending}"
            )

    if not changed:
        print(f"{path.name}: no changes needed.")
        for message in messages:
            print(message)
        return 0

    updated_lines: list[str] = []
    for line_number in range(len(lines) + 1):
        if line_number in insertions:
            if updated_lines and not updated_lines[-1].endswith(("\n", "\r")):
                updated_lines[-1] += line_ending
            updated_lines.extend(insertions[line_number])
        if line_number == len(lines):
            break
        updated_lines.append(replacements.get(line_number, lines[line_number]))

    backup_path = path.with_name(path.name + ".bak")
    try:
        shutil.copy2(path, backup_path)
        write_lines(path, updated_lines)
    except (OSError, UnicodeError) as error:
        raise SettingsError(f"could not update {path}: {error}") from error

    print(f"Updated {path} (backup: {backup_path.name}):")
    for message in messages:
        print(message)
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "View or edit Fallout Community Edition settings. Use --view to "
            "display both config files. Assignments default to the resolution "
            "file. SCR_WIDTH and SCR_HEIGHT take positive "
            "integers; WINDOWED=1 means windowed and WINDOWED=0 means fullscreen. "
            "SCALE_2X=1 doubles game graphics, but does not scale intro movies."
        ),
        epilog=(
            "Examples:\n"
            "  set-fallout-settings --view\n"
            "  set-fallout-settings SCR_WIDTH=1920 SCR_HEIGHT=1080 WINDOWED=0\n"
            "  set-fallout-settings MAIN.SCALE_2X=1\n"
            "  set-fallout-2-settings MAIN.SCALE_2X=1\n"
            "  set-fallout-2-settings --file fallout2.cfg language=english"
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
        allow_abbrev=False,
    )
    parser.add_argument(
        "--game",
        choices=tuple(GAMES),
        help="choose the game when running this shared script directly",
    )
    parser.add_argument(
        "--file",
        metavar="FILE",
        help="view/edit one of this game's config files (default for edits: resolution file)",
    )
    parser.add_argument(
        "--view",
        action="store_true",
        help="display both config files (or the selected --file)",
    )
    parser.add_argument(
        "assignments",
        nargs="*",
        metavar="KEY=VALUE",
        help="setting assignments; use SECTION.KEY=VALUE to target/add a section key",
    )
    return parser


def main() -> int:
    parser = build_parser()
    arguments = parser.parse_args()

    if (
        not arguments.assignments
        and not arguments.view
        and arguments.file is None
    ):
        parser.print_help()
        return 0

    if arguments.game is None:
        parser.error("pass --game when running the shared script directly")
    game = GAMES[arguments.game]
    directory = data_directory(game)

    if arguments.view and arguments.assignments:
        parser.error("--view cannot be combined with setting assignments")

    if arguments.file is not None and arguments.file not in game.files:
        parser.error(
            f"{arguments.file!r} is not a config file for {game.title}; "
            f"choose {', '.join(game.files)}"
        )

    try:
        if not directory.is_dir():
            raise SettingsError(
                f"{game.title} data directory does not exist: {directory}\n"
                "Launch the game once to download/extract its data and create settings."
            )

        if not arguments.assignments:
            filenames = [arguments.file] if arguments.file else list(game.files)
            return show_files(game, directory, filenames)

        filename = arguments.file or game.display_file
        path = directory / filename
        if not path.is_file():
            raise SettingsError(
                f"{path} does not exist; launch {game.title} once to create its settings."
            )

        assignments = [parse_assignment(argument) for argument in arguments.assignments]
        return apply_assignments(path, assignments)
    except (OSError, UnicodeError, SettingsError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
