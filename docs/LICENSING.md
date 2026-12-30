# Third-party work and licensing

An audit made on 30 December 2026, repeated for 0.1.3 on the same day. It is a technical review, not legal advice.

## What Scout uses

| Work | Licence | How Scout uses it | In this repository? |
|---|---|---|---|
| VISE (`ui_kit_draw`, `ui_kit_font`, validator), copyright letilav0 | MIT | Loaded when Scout runs; used by the tests | No |
| Roboto, in VISE's atlas | Apache-2.0 | Text in the preview images | Only as text in those images |
| Luau, copyright Roblox Corporation and Lua.org, PUC-Rio | MIT | Tools for the build | No, downloaded by `tools/get_luau.ps1` |
| Sandbox Mode, copyright Mickstad | MIT | Its folder and its `SANDBOXMODE_STATE` variable are relied on | No |
| ViceHook, copyright Ethan Aldrich | MIT | Read as a reference | No |
| `discord_rpc.luau`, copyright michaelpopi1 | **GPL-3.0-only** | Studied, see below | No code. One list derived from it |
| Pillow | MIT-CMU | Draws the artwork and previews | No |

GTA VI and its names belong to their owners. No game file, picture or code is included.

## The GPL-3.0 question

`discord_rpc.luau` showed how a script can draw on the phone: which natives, in which order, and the 690 x 1206 size. Those are
facts about the game. Scout's code was written separately, and a line-by-line comparison found only two native names and one trivial `if` in common.
Compared with the other VISE scripts at hand, the only shared lines are short, standard ways of calling VISE.

One part is closer. The `BLOCKED` list in `scripts/Scout.luau` started from that mod's list of 69 control numbers: Scout uses, by
name, the 62 that could be identified. Someone could argue that choosing those controls is that author's work.

## Recommendation

**GPL-3.0-only.** It fits whether or not that list counts as derived, it can be used with the MIT and Apache-2.0 works above, and
it asks anyone who shares a changed Scout to share its source too.

**MIT** is possible, but only after either of these:

- michaelpopi1 agrees in writing to the list being used under MIT, or
- the list is made again from scratch, by testing in the game which controls need blocking.

Until the owner decides and adds a `LICENSE` file, all rights are reserved.
