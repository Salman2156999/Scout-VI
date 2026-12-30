# Testing

## What "tested" means here

| Kind | What it shows | State of 0.1.3 |
|---|---|---|
| **Simulated** (`build.ps1`) | Scout's logic against a stand-in for the game (`tests/mock.luau`), with VISE's real drawing library | 68 of 68 pass |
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

**Not verified in the game:** Story Mode isolation (step 18), a call, pausing, arrest or death with Scout open, buttons
reaching the game, vehicles, other phone apps, and removal. Before Sandbox was picked, the log did say that Scout was off, but
that is the start screen, not a Story Mode session.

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
