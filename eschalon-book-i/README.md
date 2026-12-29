# Eschalon: Book I (GOG) on NixOS

Runs GOG's native Linux build of Eschalon: Book I (Basilisk Games, 2007).
The game is a 32-bit x86 executable run inside a multi-architecture FHS
environment. No Wine is involved.
**Status: launch smoke-tested (2026-12-24); windowed keyboard workaround
confirmed (2026-12-26).** The native Linux build ignores all keyboard input
in fullscreen in the tested COSMIC/XWayland session, even on a US/QWERTY
layout; the user confirmed keyboard input works in windowed mode. The launcher
now seeds a windowed config for fresh profiles. This package-level default
has not yet been retested. Graphics, audio, gameplay, and save persistence
have not been verified.
`lgogdownloader --list=details` confirms the English Linux installer
`gog_eschalon_book_i_2.0.0.5.sh` (about 105 MiB; game version 1.06).

## Usage

From the repository root:

```sh
nix run .#eschalon-book-i
# or: just eschalon-book-i
```

The first run checks for a GOG session, downloads the Linux installer,
extracts `data/noarch` into `~/.cache/eschalon-book-i-data`, and launches
GOG's `start.sh` inside the FHS environment. Subsequent runs reuse the
extracted copy.

## GOG login and local installers

Login defaults to lgogdownloader's CLI prompt, which can hit a CAPTCHA.
Use your system browser instead:

```sh
GOG_LOGIN_METHOD=browser nix run .#eschalon-book-i
```

To use the Linux installer you already downloaded, point
`ESCHALON_BOOK_I_INSTALLER_DIR` at the directory containing
`gog_eschalon_book_i_2.0.0.5.sh`:

```sh
ESCHALON_BOOK_I_INSTALLER_DIR=/path/to/eschalon-installer nix run .#eschalon-book-i
```

Copy the repo root's `.env.example` to `.env` if you want to use these
variables with `just`; `just` requires a `.env` file. See the root README
for details.

## Notes

- Requires owning Eschalon: Book I on GOG (product ID `1207659221`).
- Uses GOG's Linux installer only (`--platform linux`); it excludes bonus
  content.
- The FHS environment provides 32-bit OpenGL, X11, FreeType, OpenAL, and
  ALSA runtime libraries used by the native binary and bundled `aoss`
  wrapper. Its OpenAL Soft 1.24.3 library is rebuilt with stack realignment
  and exposes the legacy soname aliases this game probes; the unmodified
  library segfaulted during game startup on this system.
- The old x86 build has separate
  [upstream reports of graphics-related crashes](https://www.gog.com/forum/eschalon_series/linux_crash_on_startup).
  The community [`stack-shim`](https://github.com/darktjm/stack-shim)
  workaround is not included because its license is unclear; full gameplay
  is still unverified.
- The game is an X11 client running through XWayland in the COSMIC/Wayland
  session used for testing. An `xev` test in the same session receives
  keyboard events, so a general XWayland input failure is unlikely. The
  binary imports `XGrabKeyboard`; fullscreen appears to trigger a
  game-specific keyboard-grab issue. The launcher creates
  `~/Eschalon Book 1 Saved Games/eschalon.cfg` with screen mode `2` (windowed)
  only if no config exists. Existing settings are preserved; to switch back
  to fullscreen, change the Screen Mode value to `1`. Save persistence has
  not been confirmed, and the launcher leaves native save behavior unchanged.
