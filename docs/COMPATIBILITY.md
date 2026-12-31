# Compatibility

What Scout 0.2.0 has really run with, what it needs, and what is unknown. "Seen" means one PC, on 30 December 2026.

## What it needs

| | Seen working | Other versions |
|---|---|---|
| GTA VI | Xbox Series build **1.0.2.1**, offline | Will probably not work: the game functions Scout uses are numbered per build |
| VISE | **0.9.10** | Not played on any other. With the files of **1.2.5** (31 December 2026) the simulated tests and VISE's own check pass; its phone code has changed a lot since 0.9.10, so faults in the game are possible. It must have `vise.gameui.phone`, `vise.storage`, `vise.exports` and the `ui_kit_draw` library |
| ViceHook, with Sandbox Mode | 0.38.0 | 0.38.1 is out and hasn't been tried. Sandbox Mode itself needs 0.32.0 or newer |
| [Sandbox Mode](https://github.com/Mickstad/sandbox-mode) | The version current on that date | It must set `SANDBOXMODE_STATE` and load `mods\SandboxMode\mods` |
| Runner | VODKA, Windows 11 | Unknown |

Without Sandbox Mode, Scout never starts. **Not for online play:** Scout is for offline story copies in a sandbox session only.

## Controllers and keyboard

| Device | State |
|---|---|
| DualSense | Seen. VISE called this one `generic`, so Cross and Circle needed the setting in `INSTALL.txt` |
| Keyboard | Simulated |
| Xbox pads, DualShock, Steam Input, DS4Windows | Simulated only |

## Other mods

These were installed and loaded in the same sessions, and no trouble with Scout was noticed. That is not a test of each one:
Discord RPC, ExtendedShops, NativeFirstPerson, NativeQuit, NativeTransmission, ProneRestored, vi_radio, and VISE's own menu and console.

| Kind of mod | What to expect |
|---|---|
| Other apps on the phone | Fine beside each other. Two mods can't draw on the phone's screen at the same moment |
| Mods that read the pad or keyboard themselves | They may react to the same buttons while Scout is open: Scout keeps buttons from the game, not from other mods |
| Mods that change the phone's model or replace its interface | Unknown |
| Story mods | Not affected: Scout does nothing in Story Mode. VISE does load its two scripts there |
| Another script named `Scout.luau`, `ScoutBackup.luau` or `lib\scout_areas.luau` | Would be overwritten. None is known |

Scout is made of VISE scripts, so it doesn't use one of VISE's plug-in places.

## Files and saves

- Scout never opens or changes the game's saves.
- Locations from 0.1.x were never stored, so there is nothing to carry over. The button setting is kept.
- An older Scout ignores 0.2.0's locations. A newer format is left alone by 0.2.0.
- With VISE's default limit of 64 KB for a script's file, 200 locations fit. In rare cases after a file fault two lists are joined; above about 300 places
  they may not fit, and Scout then says "Not saved to disk". Raising VISE's limit solves it.
