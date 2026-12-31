# How Scout works, and why it was built this way

## The one-paragraph version

The phone in the character's hand is a 3D model. Its display is not a flat image: it is a surface that shows a
**render target**, a picture held in graphics memory that the game redraws every frame. Scout makes a second picture,
draws its own pages in it, and tells the phone model to show that one. The game then bends, lights, moves and scales
it with the phone, because to the game it *is* the phone's display. When Scout closes, the model gets its first picture back.

## The four ideas

**Render targets.** Normally everything drawn goes to the monitor's picture. `SET_TEXT_RENDER_ID(n)` says "from now on,
draw into picture n". Scout switches to its picture, draws, and switches back in the same frame. Forgetting to switch back
would put the game's HUD on the phone, so that line runs even when drawing fails.
The order matters: draw three frames first (or the player sees garbage), then swap; on closing, swap back, wait a few frames
(the graphics card works a little behind the game), and only then free the memory. The game can't be asked whether the swap worked: in the first game sessions it went on reporting the old number every time.
So Scout doesn't rely on that answer, and puts the first picture back in any case. If the phone refuses to let go, or the
script is reloaded with Scout open, Scout leaves about 3 MB allocated on purpose. Leaking is harmless; freeing a picture in use can crash the game.

**Native interfaces.** The game's scripts call about 6,800 built-in functions ("natives"). In this build they have no
names, only 64-bit numbers, and nothing checks the arguments: a wrong type corrupts memory instead of giving an error.
VISE keeps a table of names, and its validator catches a wrong *name* but not wrong *arguments*. So the build also compares
every signature Scout uses with how other authors' code calls the same native (`tests\signatures.json`). That is evidence, not proof.

**Input.** The stock phone is still there underneath, still listening. Two things keep them apart:
1. Scout reads the pad *itself* (`vise.input`), below the game's control system.
2. Each frame it tells the game to ignore 62 named controls (`DISABLE_CONTROL_ACTION`): the phone's, the menus', and what
   shares those buttons (jump, sprint, melee). Walking, steering, throttle, brake and the camera stay free;
   handbrake, headlights and radio buttons don't work while Scout is open.
The two dangerous moments are the edges. The press that *opens* Scout must not also press "Save Location", so Accept counts
only after it has been let go. The press that *closes* Scout must not also put the phone away, so the block stays until
Back has been let go, plus three frames however slow they are.

**Plugin architecture.** VISE is loaded into the game and hosts two kinds of mod: native `.asi` plugins (compiled C++) and
Luau scripts, which all live inside one plugin, `vise-luau.asi`.

## Why Luau and not C++

C++ was considered first. For this app it isn't the more reliable choice:

| | Luau on VISE (chosen) | C++ `.asi` with ViceHook's `phoneScreenShow` |
|---|---|---|
| Draws on the real phone display | Yes, through the same natives | Yes |
| Tile with a name, and an event when it is chosen | Yes, one VISE call | Possible, but the plugin has to draw the name itself and watch the phone's events (as ViceHook's `phone-app` example does) |
| Needs a compiler | No | Yes |
| Uses a plugin place | No | Yes, and VISE can refuse plugins when many are installed |
| Fault | The script stops, the game goes on | Can close the game |
| Reload | By saving the file | Rebuild, then reload |

The render target swap has since been seen working in the game, so ViceHook's route stays a reserve.

## A trap in VISE's drawing library

`ui_kit_draw` falls back to a floating overlay when game sprites fail. That is exactly what Scout must never show, so it
checks which way the library is drawing before and after each frame, and closes with an empty overlay if it changes.

## Saved locations

VISE gives each script one JSON file, replaces it in one step, and stops writing to it for the session when it is damaged. So a backup can't
be made by Scout alone: `ScoutBackup.luau` is a second script whose only work is to keep a second copy in its own file. Scout
hands it over with `vise.exports`, 40 places at a time because a call carries at most 1,024 values, and it is written only when all have come.

Both copies have a number that goes up with each change. On the first opening Scout reads both and checks every place. The later one is used if it
is complete. If it has bad entries, what the older one still has is added. Data in a newer format is left alone.

Three rules keep a fault from wiping the list:
- Nothing is written until the files have been read to the end: a file that can't be read is not an empty one.
- The backup refuses a copy that isn't later than the one it has, and gets nothing in a session where it didn't answer at the start.
- When only one of the two could be written, that one says so (`partial`). The next time both can be read they are joined, whichever is later.
  A place deleted meanwhile can come back that way, which is better than losing one.

It writes when the player changes something, and on the first opening if a copy is missing, behind or damaged.

## Names

The street comes from `PATH::GET_STREET_NAME_AT_COORD` and VISE's text labels, as another mod calls them; this has not been seen working in the game
yet. If it gives nothing usable, the neighbourhood is the name. No known function says the neighbourhood, so Scout takes the nearest of about 1,000 known
points of the map. Asked for 400 other places of the same source, the list gave
the right area about 95 times in 100. Asked for its own points, each left out in turn, 86 times: they are spread thinner. Real play is likely in between. Both are asked for only when a place is saved.

## A limit to design for

The drawing library puts at most 360 pieces on the screen in a frame, and every letter is one. The tests keep every page under 330 with the longest names.
That is why the keyboard has one plate a row and lists show five places.

## Whose work this builds on

The technique (which natives, in which order, the 690 x 1206 size) was learned by reading
`discord_rpc.luau` by michaelpopi1, which is GPL-3.0. Scout's code was written separately. The control list
started from that mod's list of 69 numbers: the 62 whose names could be worked out are used, by name. Seven remain unnamed and are not blocked. See [LICENSING.md](LICENSING.md).

## Sandbox Mode only

Sandbox Mode isolates `.asi` plugins: those in `mods\SandboxMode\mods` are loaded only when the sandbox is opened. It has no
say over VISE's `scripts` folder, which VISE runs in the story too. It does record the choice, in the Windows environment
variable `SANDBOXMODE_STATE`, but a VISE script can't read those. ViceHook's own Luau host could be isolated, but it lacks
the picture and phone calls Scout needs.

So a second file, `ScoutSandbox.asi`, goes in Sandbox Mode's folder. When loaded it checks that
variable and, only if it says "sandbox", writes a short text at one fixed memory address. Scout asks VISE for a checked read of that address: in the story nothing is there, the read
answers nil, and Scout stays off. Every failure ends the same way, with Scout off.
That is the design, and the simulated tests cover it; 0.1.3 stayed off in a real Story Mode session. The mark lives in the game's memory,
so it can't be left behind for the next session, and going from sandbox to story needs a restart of the game anyway.
