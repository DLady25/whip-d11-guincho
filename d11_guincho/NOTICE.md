# Third-party material in d11_guincho

The MIT license in `LICENSE` covers our code. It does **not** cover what is listed here.

*Em português: [NOTICE.pt-BR.md](NOTICE.pt-BR.md).*

## What is ours

**This package is a tow-truck script.** What we made is the whole service: the cable that runs out of the winch,
pulls the car and locks it to the platform; the tow driver job with calls, rentals, deposits, delivery and pay;
the in-game creator; and the screens. **We built no vehicle from scratch** and no third-party vehicle ships here.

**One** vehicle does ship: the resource `d11_flatbed`. It is not a new truck — it is GTA V's `flatbed` with the
bed split off the chassis and one bone added by us, so the game can move that bed. The model is still
Rockstar's; what is ours there is the split, the bone and the geometry of the movement. Read `d11_flatbed`'s own
`NOTICE.md`.

Also ours is everything we measured: the platform calibrations of the tow trucks
(`shared/initial-profiles.lua`), the coordinates of the public default (`data/points-vanilla.json`, measured on
the game map: the Davis impound lot and the Sandy Shores scrapyard) and the steel cable and hook models
(`d11_cable_props`).

### Calibrations that ship with this

Each tow truck model's platform has to be calibrated once (`/towcreator`, Vehicles tab). To save you that work,
the package ships our measured calibration for two flatbeds from the **ONX** pack (`onx_tftowson` and
`onx_tftowson2`, Bison 45XD and Bison 45XD Crew): if you own those vehicles, the job works on them with no
calibration. **The ONX vehicles are not in the package** — they are paid and escrow-protected; what is here are
numbers we measured.

## From Grand Theft Auto V (Rockstar Games / Take-Two Interactive)

For use with GTA V on FiveM only, with a legitimate copy of the game. Not affiliated with or endorsed by
Rockstar Games.

- The game models the script uses (the cars in the calls, the props in the prompts) are called by name and are
  **not in the package**.

## Our models

The steel cable (`d11_cable_seg`, `d11_cable_seg_ns`) and the hook (`d11_cable_hook`), in `d11_cable_props`, are
ours, made for GTA V Enhanced, and fall under the same MIT license as the rest.

## From WHIP (whipfx.net)

- The patch in `whip_rope-patch/` is a modification of `whip_rope` and follows its license, **LGPL-3.0**, not MIT.
- The control icons and the prompts are loaded from `whip_core` at runtime; they are not in the package.

## Fonts

The screens use **Barlow** (Copyright 2017 The Barlow Project Authors) and **DM Sans** (Copyright 2014 The DM Sans
Project Authors), both under the SIL Open Font License 1.1. The license texts are in `ui/OFL-Barlow.txt` and
`ui/OFL-DMSans.txt`.

## Tow truck photos

The rental screen shows one photo per model when `ui/vehicles/<model>.webp` exists. Photos of third-party trucks
are **not in the package**: without the file the screen falls back to a drawn truck and works the same. To add
your own, drop the `.webp` files into that folder and add the name to the `photos` map in `ui/rental.js`.
