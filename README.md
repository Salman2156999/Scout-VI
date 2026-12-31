# Scout

A location bookmarking app for GTA VI's in-game smartphone. It opens from its own icon and draws on the phone's real
screen, not in an overlay.

Created and maintained by **SallyDev**.

<img src="scripts/Scout/icon.png" width="96" alt="Scout's icon: a teal map pin with a camera lens">

> **Status: first public beta, 0.2.0-beta.1.** Played on one PC. Offline only, and only in a
> [Sandbox Mode](https://github.com/Mickstad/sandbox-mode) session. What has and hasn't been seen in the game is in [docs/TESTING.md](docs/TESTING.md).

## Features

- An icon on the phone's home screen
- Save where you are standing
- Locations and favourites kept between sessions, for both characters, with an automatic backup
- Names taken from the neighbourhood, and from the street when the game gives it (see the known limitations)
- Rename, delete, favourites, and eight categories with their own icons
- Lists sorted by newest, nearest or oldest, with distances
- The latest locations on the home page
- Set the map's waypoint to a saved location
- Button prompts that follow the device in use: PlayStation, Xbox or keyboard
- Stays off in normal Story Mode

The saved locations are Scout's own files, `scripts\.data\Scout.json` and `ScoutBackup.json`. The game's saves are never touched.

## Screenshots

These are **offline renders** made by the test tools from Scout's own drawing calls. They are not captures of the game: the
font, button icons, lighting and proportions may differ there.

![Scout's pages](docs/preview/pages.png)

## Controls

| Action | DualSense / DualShock | Other pads | Keyboard |
|---|---|---|---|
| Move | D-pad | D-pad | Arrows |
| Erase, when renaming | Square | X | Backspace |
| Select | Cross | A | Space or Enter |
| Back, close | Circle | B | Ctrl or Backspace (only Ctrl when renaming) |

There are no hotkeys. If a DualSense is reported as another kind of pad and A/B is shown, install with `-Prompts playstation`.

## Compatibility

Scout was written for these versions. Others are untested. More, with controllers and other mods, is in [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md).

| | Version |
|---|---|
| GTA VI | Xbox Series build 1.0.2.1, offline |
| VISE | 0.9.10. Scout has not been played on 1.x yet; its simulated tests pass with the files of VISE 1.2.5 |
| ViceHook | 0.38.0 (Sandbox Mode needs 0.32.0 or newer) |
| Sandbox Mode | One that sets `SANDBOXMODE_STATE` and loads `mods\SandboxMode\mods` |
| Runner | VODKA on Windows 11 |

## Dependencies

**To play:** VISE, with its `ui_kit_draw` library and phone app support, plus ViceHook and Sandbox Mode. None is included here.

**To build:** Windows, Python 3.8 or newer, a VISE 0.9.10 bundle folder (with `lib` and `tools\vise-manage.py`), and the Luau 0.751 command-line tools (`tools/get_luau.ps1` downloads
and checks them). Pillow is needed only to redraw the artwork or the previews. No C++ compiler is needed.

## Build

```powershell
powershell -ExecutionPolicy Bypass -File tools\get_luau.ps1
powershell -ExecutionPolicy Bypass -File build.ps1 -Vise <VISE folder>
```

This checks and tests Scout, then packs it in `dist\` with checksums. It never touches the game.

## Install

**From the ZIP** on the Releases page: close the game and copy the two folders inside `copy into the runner` into your runner's folder. [INSTALL.txt](docs/INSTALL.txt) has every step,
updating and removing.

**From the source**, after a build: close the game. `<runner>` is the folder that holds `scripts` and `mods`.

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Runner <runner>
powershell -ExecutionPolicy Bypass -File install.ps1 -Runner <runner> -Remove
```

It adds six files, and backs up any earlier copy of them. With `-Prompts` it also writes the setting
`scripts\.data\Scout.json`, which `-Remove` leaves in place:

- `scripts\Scout.luau`, `scripts\ScoutBackup.luau` and `scripts\lib\scout_areas.luau`
- `scripts\Scout\icon.png` and `scripts\Scout\glyphs.png`
- `mods\SandboxMode\mods\ScoutSandbox.asi`, a 1.5 KB marker that tells Scout this is a sandbox session.
  [`tools/make_marker.py`](tools/make_marker.py) builds it and explains every instruction.

Then start the game and pick **Sandbox** on the start screen. `vise.log` says what Scout is doing, on lines with `Scout:`.

## Testing

With 0.2.0, saving, renaming, a category, a favourite and deleting have worked in the game, locations were kept over a full restart, and Scout stayed off in Story Mode. The rest has only passed simulated tests. Full results, simulated tests and the checklist are in [docs/TESTING.md](docs/TESTING.md).

## Known limitations

- Street names may not appear: the locations saved in the first play sessions got only the neighbourhood's name. The cause isn't known yet.
- "Restored from backup" can appear when nothing had to be restored.
- At most 200 locations.
- The neighbourhood is the nearest one known, so it can be wrong near a border.
- Names are typed with the d-pad or the arrows on the phone's own keys, not by typing on the keyboard.
- If both files of saved locations are damaged, they are lost. If one is damaged, Scout uses the other but can't repair it: with the game closed,
  move the damaged one (`Scout.json` or `ScoutBackup.json` in `scripts\.data`) somewhere else, and Scout makes it again.
- After a session in which only one of the two files could be written, both are joined. A location deleted in that session can come back.
- No photos, sound or vibration.
- A call that arrives while Scout is open may not close it: the phone reports Scout's own page the same way as a call.
- Triangle may still make the character enter a nearby car while Scout is open.
- Handbrake, headlights and radio buttons don't work while Scout is open.
- Seven controls that a similar mod blocks have no known name, so Scout doesn't block them.
- Going back within half a second of Set Waypoint shows its message on the page before.
- If VISE's drawing library fails, Scout stays closed until the script is reloaded.
- In Story Mode VISE still loads the script, which then only checks once a second for a sandbox session.

## Roadmap

Ideas in order, not promises:

1. Street names, and the rest of the in-game checklist
2. Photos linked to locations, if the game allows it ([research so far](docs/PHOTOGRAPHY.md))

## Documentation

- [How it works, and why](docs/ENGINEERING.md)
- [Testing](docs/TESTING.md) and [compatibility](docs/COMPATIBILITY.md)
- [Third-party work and licensing](docs/LICENSING.md), and [Rockstar, Take-Two and this mod](docs/PUBLISHING.md)
- [Contributing](CONTRIBUTING.md) and [changelog](CHANGELOG.md)

## Credits

Creator and project maintainer: **SallyDev**. Third-party work is credited in [docs/LICENSING.md](docs/LICENSING.md).

## Licence

Copyright (C) 2026 SallyDev. **GPL-3.0-only**: see [LICENSE](LICENSE). `scripts/lib/scout_areas.luau` is adapted from ViceHook under the MIT licence:
see [docs/LICENSING.md](docs/LICENSING.md).

Unofficial and free. Not affiliated with or endorsed by Rockstar Games or Take-Two Interactive. No game files are included.
