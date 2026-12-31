# Photography: what is possible (nothing here is in Scout 0.1)

| Question | What is known | Level |
|---|---|---|
| Notice that a photo was taken | A native named `_GET_CURRENT_NUMBER_OF_LOCAL_PHOTOS` takes no arguments. If it means what it says, a rise is a photo. `experiments\ScoutPhotoProbe.luau` tests this | Unverified name |
| Where it was taken | Player position at that moment | Same call as Save Location |
| What was photographed | A ray from the camera to the first solid point. Other published mods use this ray test with the same arguments | Test known; camera at that moment unverified |
| Get the picture itself | The game has natives to ask for a gallery photo as a texture, and to give its name. Their arguments are not documented anywhere found | Unknown |
| Draw it in Scout | If a photo's texture can be named, Scout's drawing call can show it as it shows its icons | Follows from the above |
| Photo Mode pictures | VODKA writes each Photo Mode capture as a 1920x1080 PNG in its `screenshots` folder, with the time in the name | Seen on disk. **Photo Mode, not the phone's camera** |

**A wall:** a script may only load pictures from inside `scripts`, so Scout can't read VODKA's folder. A small program outside the game
could copy them in, but that is not a native feature. The game's own gallery is the route to try first.

**Next step:** copy the probe into `scripts`, take two photos with the phone, then read the `ScoutPhoto:` lines in `vise.log`.
