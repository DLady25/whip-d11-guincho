# Changelog: d11_flatbed

*Em português: [CHANGELOG.pt-BR.md](CHANGELOG.pt-BR.md).*

## 1.1.0 (2026-12-27)

- **New design.** The bed stopped being a bone of the truck and became a separate object
  (`d11_flatbed_prancha`), which the resource's script slides and tilts. The 1.0.0 design (a `tow_arm` bone
  turned by the tow-arm native) did not move the bed on Enhanced and was dropped.
- Movement: slides about 1.6 m back and tilts up to 13.7 degrees resting on the tip of the chassis; stops by
  itself when the tip touches the ground. 8 seconds for the full travel.
- Controls: left Ctrl lowers and left Shift raises (the driver); from `d11_guincho`'s side panel for anyone on
  foot.
- The collision follows the bed (in 1.0.0 it stayed put in the stowed position).
- The position is kept on the server (state bag `d11bed`): every player sees the bed in the same place.
- Exports for other scripts: `bed`, `fraction`, `lowered`, `pose`, `clearance`, `moving`, `move` (client) and
  `set` (server).

- Fixed a game crash (`GTA5_Enhanced.exe+B79537`) when a window of the truck broke in a collision: the windows
  still pointed at the geometry number they had before the bed was removed from the model.

## 1.0.0 (2026-12-27)

- First version, with the bed attached to a `tow_arm` bone. It did not work in game; replaced by 1.1.0.
