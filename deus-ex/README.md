# Deus Ex (GOG) on NixOS

Shared parent folder for the Deus Ex packages in this repo - both are
Windows games run through Wine (`erosanixLib.mkWindowsAppNoCC`), built
from the same GOG base product (`1207658995`, `Deus Ex GOTY Edition`):

| Game | Package | Run |
| --- | --- | --- |
| [Deus Ex: Game of the Year Edition](goty/README.md) | `deus-ex` | `nix run .#deus-ex` / `just deus-ex` |
| [Deus Ex: Revision](revision/README.md) | `deus-ex-revision` | `nix run .#deus-ex-revision` / `just deus-ex-revision` |

See each package's own README for usage, renderer notes, save/config
persistence, and env vars; see the repo root README for the shared
`.env.example`/`justfile` conventions.

## Why two separate packages

- **`deus-ex`** installs only the base GOG GOTY installer
  (`setup_deus_ex_goty*.exe`, ~525 MiB) and launches the original
  `System/DeusEx.exe` with its own saves and config under
  `~/.local/share/deus-ex/`.
- **`deus-ex-revision`** installs the base GOTY installer plus GOG's
  official free `Deus Ex Revision Mod` DLC (`1525634891`, ~3.29 GiB) on
  top of it, and launches `Revision/System/Revision.exe` with its own
  separate saves and config under `~/.local/share/deus-ex-revision/`.

Keeping them as separate packages avoids downloading the 3.3 GiB
Revision DLC if you only want vanilla GOTY, and keeps their Wine layers,
saves, and `.ini` settings completely isolated.
