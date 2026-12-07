{
  lib,
  erosanixLib,
  wineWow64Packages,
  lgogdownloader,
  xdg-utils,
  gamemode,
  gamescope,
  wayland-utils,
  xrandr,
  python3,
  useGamescope ? true,
  gamescopeArgs ? [
    "-f"
    "-S"
    "fit"
  ],
  graphicsDriver ? (if useGamescope then "auto" else "prefer-wayland"),
  cliInstall ? true,
}:
let
  # GOG's product slug for "Anachronox" (product id 1207659012),
  # confirmed via `lgogdownloader --list=details`. Single installer
  # file, no DLC/expansions.
  gogGame = "anachronox";
  installDir = "GOG Games/Anachronox";
in
erosanixLib.mkWindowsAppNoCC rec {
  pname = "anachronox";
  version = "1.02";

  wine = wineWow64Packages.stable;
  wineArch = "win64";

  dontUnpack = true;
  buildInputs = [
    lgogdownloader
    xdg-utils
    gamemode
    python3
  ] ++ lib.optionals useGamescope [
    gamescope
    wayland-utils
    xrandr
  ];

  # Runs the first time the launcher is executed (not during `nix build`),
  # so it has network access and isn't constrained by the build sandbox.
  #
  # Login method is chosen with GOG_LOGIN_METHOD=cli|browser (default: cli):
  #   cli     - lgogdownloader's interactive terminal login (may hit a CAPTCHA)
  #   browser - opens your system browser via xdg-open; dodges CAPTCHAs
  #
  # To use an installer file you already have (e.g. a prior manual GOG
  # download) instead of fetching it again, set ANACHRONOX_INSTALLER_DIR
  # to the directory containing setup_anachronox*.exe; lgogdownloader is
  # skipped entirely in that case.
  #
  # cliInstall (default true) runs the installer with /SUPPRESSMSGBOXES
  # /VERYSILENT, so the whole install is unattended with no installer
  # GUI. Set to false to watch/click through the installer's own wizard
  # instead - useful for debugging an install gone wrong.
  winAppInstall = ''
    GAME_DIR="$WINEPREFIX/drive_c/${installDir}"

    # mkWindowsApp always commits (caches) this app layer once this
    # script returns, even if it failed - it doesn't check the exit
    # status. So on failure, blow away our own in-progress layer dir
    # first, which makes that commit a no-op and forces a clean retry
    # next run instead of getting stuck on a permanently broken cache.
    fail () {
      echo "$1" >&2
      rm -rf "$_wa_cache_dir/$APP_LAYER_HASH.incomplete" 2>/dev/null || true
      exit 1
    }

    if [ ! -f "$GAME_DIR/anox.exe" ]; then
      if [ -n "''${ANACHRONOX_INSTALLER_DIR:-}" ]; then
        echo "Using local installer files from $ANACHRONOX_INSTALLER_DIR"
        installer=$(find "$ANACHRONOX_INSTALLER_DIR" -iname 'setup_anachronox*.exe' | head -n1)
        if [ -z "$installer" ]; then
          fail "ANACHRONOX_INSTALLER_DIR=$ANACHRONOX_INSTALLER_DIR has no setup_anachronox*.exe in it."
        fi
      else
        if ! lgogdownloader --check-login-status >/dev/null 2>&1; then
          case "''${GOG_LOGIN_METHOD:-cli}" in
            browser|gui)
              echo "Not logged in to GOG - opening browser login"
              lgogdownloader --browser-login
              ;;
            *)
              echo "Not logged in to GOG - running CLI login"
              lgogdownloader --login
              ;;
          esac
        fi

        DL_DIR=$(mktemp -d)
        trap 'rm -rf "$DL_DIR"' EXIT

        # basegame_installers excludes the manual/avatars/concept-art
        # extras - the installer here is a single file, no DLC parts.
        ok=0
        for attempt in 1 2 3; do
          if lgogdownloader --download --game "^${gogGame}$" --include basegame_installers --directory "$DL_DIR"; then
            ok=1
            break
          fi
          echo "lgogdownloader --download failed (attempt $attempt/3), retrying in 5s..." >&2
          sleep 5
        done

        if [ "$ok" -ne 1 ]; then
          fail "Failed to download the GOG installer after 3 attempts."
        fi

        # No -maxdepth: lgogdownloader nests files under a
        # $DL_DIR/<gamename>/ subdirectory.
        installer=$(find "$DL_DIR" -iname 'setup_anachronox*.exe')
        if [ -z "$installer" ]; then
          fail "Could not find the downloaded GOG installer in $DL_DIR"
        fi
      fi

      # Lutris's community install script uses "/silent /nogui" here,
      # on the assumption this GOG release predates Inno Setup - but a
      # real run shows otherwise: the install dir has unins000.ini (an
      # Inno Setup uninstaller artifact) alongside GOG's newer Galaxy
      # Client Technology helper (GCT Setup.exe), so it uses the same
      # Inno Setup switches as DAO/RCT3 after all.
      ${
        if cliInstall then
          ''$WINE "$installer" /SP- /SUPPRESSMSGBOXES /VERYSILENT''
        else
          ''$WINE "$installer" /SP-''
      }
      wineserver -w

      if [ ! -f "$GAME_DIR/anox.exe" ]; then
        fail "Install ran but $GAME_DIR/anox.exe is missing."
      fi
    fi
  '';

  # Run inside gamescope by default so the game's 4:3 fullscreen modes
  # (u_gl_mode 0..9, from 320x240 up to 1600x1200) actually work on a
  # modern widescreen Wayland display: direct waylanddrv rejects
  # ChangeDisplaySettings for non-native modes with DISP_CHANGE_BADMODE
  # (-2) and drops back to windowed 640x480, while direct XWayland lets
  # Wine fake a mode switch without the host compositor scaling it up.
  #
  # Unless explicitly passed in `gamescopeArgs`, both resolutions are
  # autodetected at launch:
  # - Output (-W/-H): active display's current mode via `wayland-info`
  #   (`wl_output`, accounting for 90/270° rotation), falling back to
  #   `xrandr --current` on X11.
  # - Game (-w/-h): read from `anoxdata/SAVE/GLOBAL/settings.cfg`'s
  #   `u_gl_mode`, defaulting to 640x480 (mode 3, the engine's factory
  #   default) before the first run.
  # - Gamma (--reshade-effect): `ref_gl.dll` implements `u_gl_gamma` via
  #   Win32 `SetDeviceGammaRamp`, which is a no-op under XWayland /
  #   gamescope. Whenever `u_gl_gamma` in `GLOBAL/settings.cfg` differs
  #   from 1.0 (and no `--reshade-effect` is already set), we generate a
  #   tiny ReShade shader in `~/.local/share/gamescope/reshade/Shaders/`
  #   applying `pow(color, 1.0 / u_gl_gamma)` in gamescope's compositor.
  #
  # Override `gamescopeArgs` (e.g. to pass explicit -W/-H, -w/-h, or
  # -S stretch) or set `useGamescope = false` via flake.nix's
  # callPackage call for `anachronox`.
  winAppRun = ''
    cd "$WINEPREFIX/drive_c/${installDir}"
    ${
      if useGamescope then
        ''
          _gs_auto_args=()
          while IFS= read -r _gs_arg; do
            [ -n "$_gs_arg" ] && _gs_auto_args+=("$_gs_arg")
          done < <(python3 - ${lib.escapeShellArgs gamescopeArgs} <<'PYEOF'
          import math, os, re, subprocess, sys
          from pathlib import Path

          user_args = sys.argv[1:]

          def has_flag(short, long_name):
              for a in user_args:
                  if (
                      (short and (a == short or (a.startswith(short) and len(a) > len(short) and a[len(short):].isdigit())))
                      or a == long_name
                      or a.startswith(long_name + "=")
                  ):
                      return True
              return False

          def detect_output_res():
              if os.environ.get("WAYLAND_DISPLAY"):
                  try:
                      out = subprocess.check_output(
                          ["wayland-info", "-i", "wl_output"],
                          text=True,
                          stderr=subprocess.DEVNULL,
                      )
                      transform = "normal"
                      mode_res = None
                      for line in out.splitlines():
                          if line.startswith("interface:"):
                              transform = "normal"
                              mode_res = None
                          elif m := re.search(r"output_transform:\s*([^,\s]+)", line):
                              transform = m.group(1)
                          elif m := re.search(r"width:\s*(\d+)\s*px,\s*height:\s*(\d+)\s*px", line):
                              mode_res = (int(m.group(1)), int(m.group(2)))
                          elif mode_res and (m := re.search(r"flags:\s*(.*)", line)):
                              if "current" in m.group(1).split():
                                  w, h = mode_res
                                  if transform in ("90", "270", "flipped-90", "flipped-270"):
                                      w, h = h, w
                                  return (w, h)
                              mode_res = None
                  except Exception:
                      pass

              if os.environ.get("DISPLAY"):
                  try:
                      out = subprocess.check_output(
                          ["xrandr", "--current"],
                          text=True,
                          stderr=subprocess.DEVNULL,
                      )
                      fallback = None
                      for line in out.splitlines():
                          m = re.match(r"^\S+\s+connected\s+(primary\s+)?(\d+)x(\d+)\+\d+\+\d+", line)
                          if m:
                              res = (int(m.group(2)), int(m.group(3)))
                              if m.group(1):
                                  return res
                              if fallback is None:
                                  fallback = res
                      if fallback:
                          return fallback
                  except Exception:
                      pass

              return None

          # Anachronox / id Tech 2 fixed u_gl_mode table; mode 3 (640x480)
          # is the engine's factory default before GLOBAL/settings.cfg exists.
          GL_MODES = {
              "0": (320, 240),
              "1": (400, 300),
              "2": (512, 384),
              "3": (640, 480),
              "4": (800, 600),
              "5": (960, 720),
              "6": (1024, 768),
              "7": (1152, 864),
              "8": (1280, 960),
              "9": (1600, 1200),
          }

          def read_global_cvar(name):
              cfg = Path("anoxdata/SAVE/GLOBAL/settings.cfg")
              val = None
              if cfg.is_file():
                  text = cfg.read_text(errors="replace")
                  for m in re.finditer(rf'(?m)^\s*set\s+{re.escape(name)}\s+"([^"]*)"', text):
                      val = m.group(1).strip()
              return val

          def detect_game_res():
              mode = read_global_cvar("u_gl_mode")
              if mode in GL_MODES:
                  return GL_MODES[mode], f"u_gl_mode={mode}"
              return GL_MODES["3"], "default u_gl_mode=3"

          def detect_gamma():
              raw = read_global_cvar("u_gl_gamma")
              if raw is None:
                  return None
              try:
                  val = float(raw)
              except ValueError:
                  return None
              if not math.isfinite(val) or val <= 0.0 or abs(val - 1.0) < 1e-3:
                  return None
              return val

          extra = []
          summary = []

          if not (has_flag("-W", "--output-width") or has_flag("-H", "--output-height")):
              res = detect_output_res()
              if res:
                  extra += ["-W", str(res[0]), "-H", str(res[1])]
                  summary.append(f"output {res[0]}x{res[1]}")
              else:
                  summary.append("output autodetect failed (using gamescope default)")

          if not (has_flag("-w", "--nested-width") or has_flag("-h", "--nested-height")):
              res, src = detect_game_res()
              extra += ["-w", str(res[0]), "-h", str(res[1])]
              summary.append(f"game {res[0]}x{res[1]} ({src})")

          if not has_flag(None, "--reshade-effect"):
              gamma = detect_gamma()
              if gamma is not None:
                  data_home = Path(os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local/share"))
                  shader_dir = data_home / "gamescope/reshade/Shaders"
                  shader_dir.mkdir(parents=True, exist_ok=True)
                  shader_name = "anachronox-gamma.fx"
                  (shader_dir / shader_name).write_text(
                      '#include "ReShade.fxh"\n'
                      "\n"
                      "float4 PS_Gamma(float4 pos : SV_Position, float2 uv : TEXCOORD) : SV_Target\n"
                      "{\n"
                      "    float4 c = tex2D(ReShade::BackBuffer, uv);\n"
                      f"    c.rgb = pow(max(c.rgb, 0.0), 1.0 / {gamma:.6g});\n"
                      "    return c;\n"
                      "}\n"
                      "\n"
                      "technique AnachronoxGamma\n"
                      "{\n"
                      "    pass PS_Gamma\n"
                      "    {\n"
                      "        VertexShader = PostProcessVS;\n"
                      "        PixelShader = PS_Gamma;\n"
                      "    }\n"
                      "}\n"
                  )
                  extra += ["--reshade-effect", shader_name, "--reshade-technique-idx", "0"]
                  summary.append(f"gamma {gamma:g} (u_gl_gamma)")

          if summary:
              print("anachronox gamescope autodetect: " + ", ".join(summary), file=sys.stderr)

          for arg in extra:
              print(arg)
          PYEOF
          )
          # Wrap `$WINE anox.exe` in a subshell that waits for `wineserver`
          # to tear down background Wine daemons (winedevice.exe, etc.)
          # before exiting. Otherwise, when `anox.exe` exits, gamescope's
          # subreaper (`gamescopereaper`) immediately signals its process
          # group - killing `wineserver` while missing `winedevice.exe`
          # (which runs in its own PGID, upstream gamescope #1482) - and
          # then blocks forever in waitpid() on the orphaned winedevice.exe.
          gamemoderun gamescope ''${_gs_auto_args[@]+"''${_gs_auto_args[@]}"} ${lib.escapeShellArgs gamescopeArgs} -- "$BASH" -c '
            cleanup() {
              wineserver -k9 >/dev/null 2>&1 || true
              wineserver -w >/dev/null 2>&1 || true
            }
            trap cleanup TERM INT
            "$1" anox.exe "$2" &
            pid=$!
            wait "$pid"
            rc=$?
            timeout 5 wineserver -w || cleanup
            exit "$rc"
          ' _ "$WINE" "$ARGS"
        ''
      else
        ''gamemoderun $WINE anox.exe "$ARGS"''
    }
  '';

  # Under gamescope, Wine must talk to gamescope's internal XWayland
  # server via x11drv ("auto") - gamescope itself is the native Wayland
  # client, and Wine's waylanddrv cannot bind to gamescope. When
  # useGamescope is disabled, fall back to preferring Wine's native
  # Wayland driver ("prefer-wayland") so the game stays honestly windowed
  # instead of hitting XWayland's broken fake-XRandR fullscreen. Override
  # via flake.nix's callPackage call for `anachronox` (valid values:
  # "auto", "wayland", "prefer-wayland" - see erosanix's mkWindowsAppNoCC).
  inherit graphicsDriver;

  # Saves and settings are both written at runtime under anoxdata/SAVE -
  # confirmed via a real run: GLOBAL/settings.cfg (video/audio cvars,
  # e.g. u_vid_fullscreen) and GLOBAL/anoxsave999.sav live next to a
  # per-username subdir (<linux $USER>/settings.cfg, input/camera cvars).
  # Mapping the whole SAVE dir, not just one file, persists both past
  # the ephemeral Wine bottle being torn down.
  fileMap = {
    "$HOME/.local/share/anachronox/save" = "drive_c/${installDir}/anoxdata/SAVE";
  };

  inhibitIdle = true;

  installPhase = ''
    runHook preInstall
    ln -s $out/bin/.launcher $out/bin/${pname}
    install -Dm755 ${./set-anachronox-settings.py} $out/bin/set-anachronox-settings
    runHook postInstall
  '';

  meta = with lib; {
    description = "Anachronox (GOG), run through Wine";
    homepage = "https://www.gog.com/game/anachronox";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
