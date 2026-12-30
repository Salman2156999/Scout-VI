# Contributing

The project has no licence yet, so outside contributions can't be accepted until one is chosen. After that:

## Before a change

- Read [docs/ENGINEERING.md](docs/ENGINEERING.md). Most of the odd-looking code guards against a crash or a stuck phone.
- Offline story mode only. Nothing for online play, and no getting around protections.
- Don't copy code from other mods. Say where an idea or a fact came from, and update [docs/LICENSING.md](docs/LICENSING.md).

## Rules for the code

- Draw only on the phone's screen. If anything fails, give the phone its own screen back and let go of the buttons.
- Never free a render target that may still be in use.
- Call natives through `native()`, so a failure can't stop the script. For a native that is new here, find its argument types in
  other authors' code with `tests/find_signatures.py`.
- Keep the cost near zero while Scout is closed.

## Checks

Run `build.ps1` and add a case to `tests/cases.luau` for every fault fixed. Then say what you tested, and how:

- **Simulated:** `build.ps1` passed.
- **In the game:** which steps of [docs/TESTING.md](docs/TESTING.md), with the game, VISE and ViceHook versions.

Never describe a simulated pass as an in-game result.

## Never commit

Game files, saves, logs, other people's mods or programs, compiled files, personal paths, or credentials.
