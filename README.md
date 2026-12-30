# Scout

A location bookmarking app for GTA VI's in-game smartphone. It opens from its own icon and draws on the phone's real
screen, not in an overlay.

Created and maintained by **SallyDev**.

<img src="scripts/Scout/icon.png" width="96" alt="Scout's icon: a teal map pin with a camera lens">

> **Status: early prototype (0.1.3), the first playable build.** Its main path works in the game on one PC. Much of the
> checklist is still to do, and **staying off in Story Mode has not been verified**. There is no release. Offline story mode only, and only in a [Sandbox Mode](https://github.com/Mickstad/sandbox-mode) session.

## Features

- An icon on the phone's home screen
- Save where you are standing
- A list of saved locations with distances, newest first
- Favourites
- Set the map's waypoint to a saved location
- Button prompts that follow the device in use: PlayStation, Xbox or keyboard
- Made to stay off in normal Story Mode (not verified in the game yet)

Locations last for the session only. Saving them is on the roadmap.

## Screenshots

These are **offline renders** made by the test tools from Scout's own drawing calls. They are not captures of the game: the
font, button icons, lighting and proportions may differ there.

![Six of Scout's pages](docs/preview/pages.png)

## Controls

| Action | DualSense / DualShock | Other pads | Keyboard |
|---|---|---|---|
| Move | D-pad | D-pad | Arrows |
| Select | Cross | A | Space or Enter |
| Back, close | Circle | B | Ctrl or Backspace |

There are no hotkeys. If a DualSense is reported as another kind of pad and A/B is shown, install with `-Prompts playstation`.

## Compatibility

Scout was written for these versions. Others are untested.

| | Version |
|---|---|
| GTA VI | Xbox Series build 1.0.2.1, offline |
| VISE | 0.9.10 |
| ViceHook | 0.38.0 (Sandbox Mode needs 0.32.0 or newer) |
| Sandbox Mode | One that sets `SANDBOXMODE_STATE` and loads `mods\SandboxMode\mods` |
| Runner | VODKA on Windows 11 |

## Dependencies

**To play:** VISE, with its `ui_kit_draw` library and phone app support, plus ViceHook and Sandbox Mode. None is included here.

**To build:** Windows, Python 3.8 or newer, a VISE 0.9.10 folder, and the Luau 0.751 command-line tools (`tools/get_luau.ps1` downloads
and checks them). Pillow is needed only to redraw the artwork or the previews. No C++ compiler is needed.

## Build

```powershell
powershell -ExecutionPolicy Bypass -File tools\get_luau.ps1
powershell -ExecutionPolicy Bypass -File build.ps1 -Vise <VISE folder>
```

This checks and tests Scout, then packs it in `dist\` with checksums. It never touches the game.

## Install

Close the game. `<runner>` is the folder that holds `scripts` and `mods`.

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Runner <runner>
powershell -ExecutionPolicy Bypass -File install.ps1 -Runner <runner> -Remove
```

It adds four files, and backs up any earlier copy of them. With `-Prompts` it also writes the setting
`scripts\.data\Scout.json`, which `-Remove` leaves in place:

- `scripts\Scout.luau`, `scripts\Scout\icon.png` and `scripts\Scout\glyphs.png`
- `mods\SandboxMode\mods\ScoutSandbox.asi`, a 1.5 KB marker that tells Scout this is a sandbox session.
  [`tools/make_marker.py`](tools/make_marker.py) builds it and explains every instruction.

Then start the game and pick **Sandbox** on the start screen. `vise.log` says what Scout is doing, on lines with `Scout:`.

## Testing

| Check | Result for 0.1.3 |
|---|---|
| Simulated tests, against a stand-in for the game | 68 of 68 pass |
| Marker loaded by Windows, outside the game | Passes |
| In the game, from the log of one Sandbox Mode session | Opened 22 times and closed 22 times with Back; saved a location; set a waypoint twice |
| In the game, from the player's screenshots of 0.1.2 | The icon, and Scout drawn on the phone's own screen |
| In the game, from the player's report on 0.1.3 | No passcode picture; Cross and Circle shown with `-Prompts playstation` |
| **Story Mode isolation** | **Not verified in the game** |

A simulated pass says Scout's logic is right. It can't show how the real game behaves. What each result does and doesn't
show, and the checklist, are in [docs/TESTING.md](docs/TESTING.md).

## Known limitations

- Locations are lost when the game or the script restarts. They can't be renamed or deleted, and there are at most 50.
- No photos, sound or vibration.
- Story Mode isolation is not verified in the game.
- A call that arrives while Scout is open may not close it: the phone reports Scout's own page the same way as a call.
- Triangle may still make the character enter a nearby car while Scout is open.
- Handbrake, headlights and radio buttons don't work while Scout is open.
- Seven controls that a similar mod blocks have no known name, so Scout doesn't block them.
- Going back within half a second of Set Waypoint shows its message on the page before.
- If VISE's drawing library fails, Scout stays closed until the script is reloaded.
- In Story Mode VISE still loads the script, which then only checks once a second for a sandbox session.

## Roadmap

Ideas in order, not promises:

1. Finish the in-game checklist for 0.1, Story Mode first
2. Keep locations between sessions; rename and delete them
3. A recent-location card on the home page
4. Photos linked to locations, if the game allows it ([research so far](docs/PHOTOGRAPHY.md))

## Documentation

- [How it works, and why](docs/ENGINEERING.md)
- [Testing](docs/TESTING.md)
- [Third-party work and licensing](docs/LICENSING.md)
- [Contributing](CONTRIBUTING.md) and [changelog](CHANGELOG.md)

## Credits

Creator and project maintainer: **SallyDev**. Third-party work is credited in [docs/LICENSING.md](docs/LICENSING.md).

## Licence

**Not chosen yet.** Until a `LICENSE` file is added, all rights are reserved. See [docs/LICENSING.md](docs/LICENSING.md).

Unofficial and free. Not affiliated with or endorsed by Rockstar Games or Take-Two Interactive. No game files are included.
