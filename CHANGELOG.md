# Changelog

*Em português: [CHANGELOG.pt-BR.md](CHANGELOG.pt-BR.md).*

## 1.1.0 — 2026-12-28

First public release. Tested in game on `whip_core` 1.6.4.

**Truck and cable**
- A `whip_rope` steel cable with a hook: carry it by hand, hitch it to the front or the back of the car, and it reels
  in. The winch only pulls; the car climbs the bed with the game's own physics, on slopes too.
- One command brings the car in, steering it to the centre. If there is no room to straighten, the truck says so
  before touching the car.
- The car stays attached to the truck while locked, and comes down on the cable at the drop-off.
- `d11_flatbed`, GTA V's flatbed with a bed that slides and tilts, ships calibrated. Calibrations for the ONX flatbeds
  `onx_tftowson` and `onx_tftowson2` are included too (the vehicles are not).
- Without the `whip_rope` patch, the cable is rebuilt step by step instead of reeling smoothly.

**Job**
- Duty, truck rental with a deposit, NPC calls, roadside repair, delivery, pay and an information desk.
- Private tows, violation removals and police removals, with an impound lot as a WHIP garage.
- After a crash or a server restart the player has `recoveryMinutes` (default 15) to come back to the shift, the
  rented truck and the call. After that the rental ends and the deposit is returned. A street car nobody owns does not
  come back after a restart, and its call is closed with a notice.
- If the preferred spot is taken, the truck comes out at the nearest free spot of the same yard.

**Setup**
- `/towcreator`: points with a gizmo and calibration of each truck model, in game.
- English and Brazilian Portuguese (`d11_guincho_locale`), one file per language.
- Two presets (`d11_guincho_preset`): the public default and a real server's example, each with its own points.
- "Tow" phone app for `whip_phone` and `qs-smartphone`; no phone is required.
