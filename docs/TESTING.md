# Testing

## What "tested" means here

| Kind | What it shows | State of 0.2.0 |
|---|---|---|
| **Simulated** (`build.ps1`) | Scout's logic against a stand-in for the game (`tests/mock.luau`), with VISE's real drawing library | 129 of 129 pass |
| **Marker load test** (`build.ps1`) | Windows loads `ScoutSandbox.asi` in an ordinary Python process and it acts only for the sandbox | Passes |
| **In the game** | What a player sees | Main path seen. The checklist below is not complete |

A simulated pass is never reported as an in-game result. When a step below is done, record the date, the versions and the outcome.

## In-game results so far

30 December 2026, one PC: GTA VI build 1.0.2.1 offline, VISE 0.9.10, ViceHook 0.38.0, VODKA, Sandbox Mode, a DualSense and a keyboard.

| What | 0.1.2 | 0.1.3 | How it is known |
|---|---|---|---|
| Scout starts after Sandbox is picked | Yes | Yes | Log |
| Icon on the phone's home screen | Yes | Added | Player's screenshot (0.1.2); log (0.1.3) |
| Scout drawn on the phone's own screen, following its tilt | Yes | Not recorded separately | Player's screenshot |
| Stays open until the player closes it | **No**, it closed by itself | Yes, 22 of 22 times | Log |
| Save Location | Yes | Yes, once | Log |
| Set Waypoint | Not tried | Accepted, twice | Log. Whether the map's route was right is not recorded |
| Passcode picture appears while using Scout | **Yes, a fault** | No, it stayed away | Player's report (both), screenshot (0.1.2) |
| Cross and Circle on the DualSense | **No**, A and B | Yes, with `-Prompts playstation` | Player's report. VISE calls the pad `generic`, so the setting is needed |

The project's owner describes 0.1.3 as working. "Not recorded" means that nobody has written down that exact point yet.

**Story Mode (step 18), 0.1.3:** passed on 30 December 2026. The player saw no Scout on the phone. `ViceHook.log` says the story was picked, the marker was not loaded, and
`vise.log` has only Scout's `loaded` and `off` lines, although the phone was opened.

## 0.2.0 in the game

30 December 2026, the same PC and versions. Three game sessions, whose times come from the log of another mod (ExtendedShops), because `vise.log`
and `ViceHook.log` are replaced at every start:

| Session | Mode | What is known |
|---|---|---|
| 23:27 to 23:38 | Sandbox | Three locations were made and one deleted; the two that remain were saved at 23:29. The last change was written at 23:37:31 |
| 23:38 to 23:40 | Sandbox, after a full restart | The player found the locations still there |
| 23:40 to 23:42 | Story | The player saw no Scout |

| Step | Result | How it is known |
|---|---|---|
| F, kept over a full restart | **Passed** | Player's report. Both files date from the first session and were not rewritten in the later ones; each holds the same two places. Scout's own log line for this was overwritten by the third session |
| I, Story Mode | **Passed** | Player's report. `ViceHook.log`: the story started without any mod. `vise.log`: only Scout's `loaded` and `off`. Its files were not changed |
| A, the backup's own file | **Passed** | `ScoutBackup.json` exists, with the same places and the same count of changes |
| A, neighbourhood | Given | "Rockridge", in the saved file. Whether it was the right one is not recorded |
| A, street's name | **Not seen** | Neither saved place has a street. Whether one was near, and what the game answered, is not known: that log was overwritten |
| C and D, rename, category, favourite, delete | Worked | In the saved file: one place with a name of the player's own, a category and a favourite; one of three deleted |
| B, E, G, H, and that only the phone reacts in C | Not recorded | |

**Not verified in the game:** a call, pausing, arrest or death with Scout open, buttons
reaching the game, vehicles, other phone apps, and removal.

## 0.2.0, simulated tests and checklist

129 of 129 simulated tests pass, the earlier ones included (two of those were changed for the new list and the new limit).

**Rule: every fault found gets a test that fails on the version that had it and passes on the corrected one.** `tests/test_regressions.py`
proves it on each build:
- 29 faults are looked for in the real earlier versions, kept byte for byte in `tests/originals`, and the test must fail with the words the fault gives;
- 58 faults in the script, one in the sandbox marker and one in the installer are put back in a copy of today's code, one at a time.

The same fault can be in both lists. A fault that only the game can show has no such test; it goes in the lists below.

To check in the game, in Sandbox Mode:

| # | Do | Should happen |
|---|---|---|
| A | Save a location on a named street | The street's name and the right neighbourhood. `vise.log` says `saved ... (street ..., area ...)`, and not `there is no second copy`. `scripts\.data\ScoutBackup.json` exists and has the place |
| B | Save three more, two of them on one street | The second gets a number. The home page shows the last three |
| C | Rename one, with the pad and then with the arrow keys | Only the phone reacts to the d-pad, Cross, Circle and Square |
| D | Give each a category, make one a favourite, delete one | Delete asks first, with "Keep it" chosen |
| E | Sort by nearest, newest, oldest | The order changes, and stays when Scout is opened again |
| F | Quit the game, start it again, Sandbox, open Scout | Everything is there. `vise.log` says `saved locations read (main file)` |
| G | Switch to the other character | The same locations |
| H | With the game closed, move `scripts\.data\Scout.json` away, start again | "Restored from backup" |
| I | A session in **Story Mode** | No Scout tile, and the files in `.data` don't change |

## Checked for the first public release, 31 December 2026 (not in the game)

| What | Result |
|---|---|
| A fresh clone, built with `build.ps1` and VISE 0.9.10 | 129 of 129 tests, 89 fault checks, installer and marker pass. All six files are the same, byte for byte, as those played on 30 December |
| The same tests, with the library, natives table and checker of VISE 1.2.5 | 129 of 129 tests and 89 fault checks pass; 0 errors. Two warnings, that `_UPDATE_RENDER_TARGET_ON_ENTITY` and `GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID` always answer the same |
| The ZIP's own steps for installing and removing, on a made-up runner | The six files arrive in their places. Removing them leaves every other file as it was |

# In-game checklist, about 15 minutes
 Use a save you can afford to lose, in free roam, on foot.
Write down the time when something is wrong: `vise.log` can be matched to it.

## 0. Before installing Scout (2 minutes, tells the most)

If you have the **Discord RPC** mod, open it on the phone. It uses the same way of drawing on the phone.

- It shows on the phone's own screen and moves with it: Scout's approach works on your setup. Go on.
- It doesn't: stop. Scout would fail the same way, and the fault isn't Scout's.

## 1. Install

`powershell -ExecutionPolicy Bypass -File install.ps1 -Runner <folder>`, then start the game and pick **Sandbox** on the start screen (Square).
`vise.log` should have `Scout: Sandbox Mode is open: starting`, then `Scout: on the phone's home screen`. Also check that the same plugins load as before.

## 2. The list

| # | Do | Should happen |
|---|---|---|
| 1 | Open the phone | A Scout tile with the pin icon and the name "Scout". It may be on a second page: press Down on the bottom row |
| 2 | Choose it | Scout fills the phone's screen. Nothing is saved by that press |
| 3 | Walk and turn the camera | The picture stays on the phone: same tilt, movement and size. Nothing floats on the monitor. Text isn't stretched |
| 3b | Look at the bottom of Scout, then press an arrow key on the keyboard, then the pad again | Cross and Circle; then Space and Ctrl; then Cross and Circle. With A and B, install with `-Prompts playstation` |
| 3c | Move up and down | The selected button is bright teal with a white outline, and only that one |
| 4 | Save Location | "Location 1 saved" |
| 5 | Walk 100 m or more, save again | Saved Locations shows 2, with believable distances |
| 6 | Open Location 1, Set Waypoint | "Waypoint set", and the route on the map goes to the right place |
| 7 | Add to Favourites, go back | It is under Favourites |
| 8 | On Scout's home page press Circle, once | The phone's home screen, **phone still in hand**, and no passcode picture |
| 9 | The same, holding Circle for 2 seconds | The same |
| 10 | Press Circle again | The phone is put away as usual |
| 11 | Open and close Scout 10 times | Always the same. No flicker, no slowdown |
| 12 | Away from vehicles, in Scout, press every d-pad direction, Cross, Circle, Square, Triangle | Only Scout reacts: no jump, punch, radio or weapon change. Then try Triangle beside a car and note whether the character gets in |
| 13 | In a car, open Scout | You can steer, accelerate and brake. Handbrake, headlights and radio buttons do nothing |
| 14 | After closing, try jump, sprint, radio, phone | Everything works again |
| 15 | With Scout open: pause; switch character; get wanted and be arrested; die | Scout closes and the phone is normal afterwards |
| 16 | With Scout open, receive a call (when one comes) | The call shows. Scout gets out of the way |
| 17 | Open the built-in Camera and Messages, then Discord RPC, then Scout | None disturbs the others |
| 18 | Quit, start the game again, pick **Story** and open the phone | No Scout tile. `vise.log` says `Scout: off: this is not a Sandbox Mode session (yet)` and nothing more from Scout |

## 3. If something goes wrong

- **Scout won't go away:** Circle until home. Otherwise, restart the game.
- **Take it out:** `install.ps1 -Remove`.
- **Report:** the step number, the time, and the output of this, run in the runner's folder:
  `Select-String -Path vise.log -Pattern 'Scout:','ui_kit: sprite'`

| Line in the log | Meaning |
|---|---|
| `the game says paused with the phone in use` | Harmless: Scout stops watching for the pause menu. Report it |
| `the phone refused the app` | VISE couldn't add the tile |
| `opened`, then `closed: no phone in hand` | The phone model wasn't recognised |
| `closed: the phone has no display` | The model's display couldn't be read |
| `closed: game sprites ...` | VISE's drawing library failed. Scout refused to use the overlay |
| `closed: the game took its display back` | A call or the phone itself replaced it. Normal for calls |
| `left a 3 MB picture allocated` | Normal once when the script is reloaded while open. Otherwise, report it |
| `read back at once: N`, `the phone now reports display N` | The number the game gives for the phone's display. It has always been the old one so far, which is harmless |
| `phone at opening`, `at closing`, `changed under Scout` | What VISE says the phone is doing. `call or alert true, focus native_overlay` a moment after opening was seen every time with no fault: most likely Scout's own page |
| `closed: a call or an alert` | Something came over the phone after Scout had been open for a second |
| `native failed` | A function of the game refused its arguments. Report it |
