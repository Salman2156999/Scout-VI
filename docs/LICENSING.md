# Third-party work and licensing

An audit made on 30 December 2026 for each version, and repeated on 31 December for the first public release. It is a technical review, not legal advice.

## What Scout uses

| Work | Licence | How Scout uses it | In this repository? |
|---|---|---|---|
| VISE (`ui_kit_draw`, `ui_kit_font`, validator), copyright letilav0 | MIT | Loaded when Scout runs; used by the tests | No |
| Roboto, in VISE's atlas | Apache-2.0 | Text in the preview images | Only as text in those images |
| Luau, copyright Roblox Corporation and Lua.org, PUC-Rio | MIT | Tools for the build | No, downloaded by `tools/get_luau.ps1` |
| Sandbox Mode, copyright Mickstad | MIT | Its folder and its `SANDBOXMODE_STATE` variable are relied on | No |
| ViceHook, copyright Ethan Aldrich | MIT | Read as a reference. Its list of map places, adapted | Yes, and in the ZIP: `scripts/lib/scout_areas.luau`, made by `tools/make_areas.py` |
| `discord_rpc.luau`, from [GTA-VI-Rich-Presence](https://github.com/michaelpopi1/GTA-VI-Rich-Presence), copyright michaelpopi1 | **GPL-3.0-only** | Studied, see below | No code. One list derived from it |
| Pillow | MIT-CMU | Draws the artwork and previews | No |

GTA VI and its names belong to their owners. No game file, picture or code is included. The place names in `scout_areas.luau` (86 of them) are the game's own.

## What is in the players' ZIP

| File | Whose work | Terms |
|---|---|---|
| `Scout.luau`, `ScoutBackup.luau`, `ScoutSandbox.asi`, the icon and the button pictures | Scout | GPL-3.0-only. `Scout.luau` holds the list discussed below |
| `lib\scout_areas.luau` | Adapted from ViceHook | MIT; the notice is in `THIRD-PARTY-NOTICES.txt` |
| The texts | Scout | GPL-3.0-only |

VISE, ViceHook, Sandbox Mode, Luau and Roboto are not in it.

## Scout's licence

**GPL-3.0-only**, copyright (C) 2026 SallyDev. The ZIP's source is this repository at the release's tag; `ScoutSandbox.asi` is built by `tools/make_marker.py`.
`tools/make_release.py` refuses to make a final ZIP without the `LICENSE` file.

This licence covers Scout's own work. It can't give permission from Rockstar Games or Take-Two: see [PUBLISHING.md](PUBLISHING.md).

The licences were looked up again on GitHub on 31 December 2026: VISE, ViceHook and Sandbox Mode are MIT, GTA-VI-Rich-Presence is GPL-3.0.

## ViceHook's notice

`scripts/lib/scout_areas.luau` holds positions and place names adapted from ViceHook's `menu/placelist.h`, under this licence. The place
names themselves are the game's.

```text
MIT License

Copyright (c) 2026 Ethan Aldrich

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## The GPL-3.0 question

`discord_rpc.luau` showed how a script can draw on the phone: which natives, in which order, and the 690 x 1206 size. Those are
facts about the game. Scout's code was written separately, and a line-by-line comparison found only two native names and one trivial `if` in common.
Compared with the other VISE scripts at hand, the only shared lines are short, standard ways of calling VISE.

One part is closer. The `BLOCKED` list in `scripts/Scout.luau` started from that mod's list of 69 control numbers: Scout uses, by
name, the 62 that could be identified. Someone could argue that choosing those controls is that author's work.

## Why GPL-3.0-only

It fits whether or not that list counts as derived, it can be used with the MIT and Apache-2.0 works above, and it asks anyone who shares a changed Scout
to share its source too. MIT would first need michaelpopi1's written agreement, or the list made again from scratch by testing in the game.
