# d11_guincho

[![Watch the trailer](trailer.jpg)](https://github.com/DLady25/whip-d11-guincho/releases/download/v1.1.0/d11-guincho-trailer.mp4)

**[▶ Watch the trailer](https://github.com/DLady25/whip-d11-guincho/releases/download/v1.1.0/d11-guincho-trailer.mp4)** (56 s)

Flatbed tow truck for FiveM roleplay servers on the **WHIP** framework (GTA V Enhanced only), with:

*Em português: [README.pt-BR.md](README.pt-BR.md).*

- **A real cable:** a steel cable (a `whip_rope` rope with our own models) runs out of the winch, you carry the
  hook end by hand, hitch it to the car, and the cable **reels in**, dragging the car up the ramp. No "car snaps
  onto the truck".
- **In-game creator (`/towcreator`):** a panel with two tabs. **Job** places and moves the points (spots, rental
  desk, return bay, drop-offs, information desk) with a gizmo, no file editing. **Vehicles** calibrates each tow
  truck model (platform, cable outlet, lock, entry and controls) right there in the truck.
- **Tow driver job:** going on duty, renting a truck against a deposit, NPC calls at the roadside, roadside
  repair, delivery, a flat fee plus distance, and an information desk with the history.
- **Impounding:** private tows, removal for a violation (with a photo, on phones that have a gallery) and removal
  requested by the police; the car goes to a WHIP garage created at the drop-off point, where the owner picks it up.

## What the package needs

| Item | Note |
|---|---|
| Server and clients on **GTA V Enhanced**, with OneSync | Legacy is not supported |
| `whip_core` | tested on 1.6.4 |
| `whip_rope` 1.1.0 | required: it is the cable. **The patch that ships with this** is optional and only makes the cable reel smoothly (see "The whip_rope patch") |
| `d11_lib` | ships with this; small shared helpers |
| `d11_cable_props` | ships with this: just the steel cable and hook models, no code. **If you already have our `d11_atm_cable`, do not start this one**: they are the same three models, and two resources sharing a model name fight |
| `d11_flatbed` | ships with this: the flatbed of the public default. It is GTA V's `flatbed` with the bed split off from the truck and moved by a small script inside the resource. **Optional**: if you already own a flatbed tow truck, put its name in `models` and leave this one off |

No database, no SQL, no item list to paste: the points and the history live in the resource's KVP.

## Install

1. Back up your server.
2. Copy `d11_lib`, `d11_cable_props`, `d11_flatbed` and `d11_guincho` into `resources`.
3. In `server.cfg`, **after** `whip_core` and `whip_rope`:

```cfg
ensure d11_lib
ensure d11_cable_props   # drop this line if you already have d11_atm_cable
ensure d11_flatbed       # drop this line if you are using another flatbed
ensure d11_guincho
```

4. Give your group the creator's admin ace (without it, only players with `command` get in):

```cfg
add_ace group.admin d11.guincho allow
```

5. Restart the server.
6. **Before renting the first truck, calibrate the model** (once per model): `/towcreator` → **Vehicles** tab →
   get into a tow truck → mark the platform, cable outlet, lock, entry and controls → save. Without calibration
   the cable cannot find the platform and the car will not go up.

   The `d11_flatbed` in the package **ships calibrated**: skip this step if you use it.

   It also **ships calibrated** for the two ONX flatbeds `onx_tftowson` and `onx_tftowson2` (Bison 45XD and
   Bison 45XD Crew): if you own those vehicles, just put their names in `models` and skip this step. The vehicles
   are not in the package — what is in it are the calibrations we measured.

## Language

Every text the player sees — prompts, screens, the phone app, error messages — comes from one file per language
in `locales/`. Pick it in `server.cfg`:

```cfg
setr d11_guincho_locale en   # English (default)
setr d11_guincho_locale pt   # Brazilian Portuguese
```

To add a language: copy `locales/en.lua` to `locales/<code>.lua`, change `TowLocales.en` at the top to
`TowLocales.<code>`, translate the values only (keep the keys and the order of the `%s` / `%d` placeholders),
add the file to `shared_scripts` in `fxmanifest.lua`, and set the convar. Any key you leave out falls back to
English, so a partial translation still runs.

The point labels are data, not text: they come from `data/points-*.json` and from whatever you type in
`/towcreator`, so they stay in whatever language you wrote them in.

## How it starts out (public default)

With nothing configured, the job starts in places every server has, with a **stock GTA vehicle**:

- **Vehicle:** `d11_flatbed`, in the package (resource `d11_flatbed`): GTA V's `flatbed` with the bed split off
  from the truck, sliding back and tilting until its tip touches the ground. Ships calibrated. If you would
  rather not start that resource, set `models` to `{'flatbed'}` and calibrate it once in `/towcreator`: the job
  works the same, the bed just stays put (the game's `flatbed` has no moving bed).
- **Base:** the fenced impound lot behind the **Davis** police station (x 400 to 418, y −1623 to −1650; information desk at 374, −1606): three
  tow spots, a rental desk, an information desk, a return bay and the impound drop-off point.
- **Second drop-off:** the **Sandy Shores** scrapyard.
- **Cable:** a 22 mm steel cable with a J hook on the end, from `d11_cable_props`.

All of that is a **test value**: change it in game through `/towcreator` (points) or in `shared/job_config.lua`
(everything else).

## The truck panel

The panel sits on the side of the truck. With the cable hitched to a car:

- **Pull onto the bed:** the car comes onto the platform in a single command. It always moves forward and steers toward
  the centre as it is pulled, like a real towed car; on the platform it finishes straightening and sits square in
  the lock. It does not have to be lined up first.
- If the car is **far to the side and very close** to the ramp, there is no room for it to straighten while
  moving forward. The truck says so up front, before touching the car: park straighter or further away. For
  reference, with a 2 m wide car: 0.5 m to the side wants about 0.6 m to the foot of the ramp; 1 m to the side,
  1.5 m; 2 m to the side, 3 m.
- **Stop and hold**, **Lock on the bed**, **Unlock, keep the cable** and **Lower on the cable** do what they say.
- On `d11_flatbed`, the same panel also has **Lower the bed**, **Raise the bed** and **Stop the bed** (the driver
  can also move the bed with left Ctrl and left Shift).

## Configuration

Everything is in `shared/job_config.lua`, commented line by line. The usual knobs:

| Key | What it is |
|---|---|
| `models`, `modelLabels` | the trucks the desk rents, in screen order (calibration included: `onx_tftowson`, `onx_tftowson2`) |
| `rental`, `deposit`, `reward`, `perKm`, `repairReward`, `policeReward`, `privateReward` | money (test values) |
| `recoveryMinutes` | minutes the shift, the rented tow truck and the call wait for a player who crashed or was caught by a restart (0 turns it off) |
| `npcIntervalMin/Max`, `npcModels` | pace and cars of the NPC calls |
| `repairItem` | repair-kit item; `nil` repairs without an item |
| `returnBay` | size and tolerance of the return bay |
| `yardLabel`, `yardGarage`, `yardName` | the drop-off that becomes the impound lot, and the name of the WHIP garage on it |
| `cableLook`, `cableHook` | steel cable and hook models; both `nil` = plain `whip_rope` rope, no hook |
| `reelCable`, `reelSpeed` | reeling cable (needs the `whip_rope` patch) |
| `scenarios` | the five call types: text, damage, whether it can be repaired, and the loot |
| `laundering` | converting the payout at the end of a call; off by default |

### Swapping the whole set at once

The resource ships two presets. The default is the public one; the other is the one from the server that wrote
it, shipped as an example of a real configuration (escrowed vehicles, custom items, an MLO impound lot):

```cfg
setr d11_guincho_preset vanilla   # default: stock GTA + official WHIP
setr d11_guincho_preset d11       # shared/job_config_d11.lua + data/points-d11.json
```

Each preset has its own point seed: when you switch, that preset's point file is seeded once and whatever was
there is kept in `points:previous`. After that, `/towcreator` is in charge.

For your own set, copy `shared/job_config_d11.lua` and change the convar comparison and the values.

## The whip_rope patch

- It is **only for the reeling cable** (`reelCable = true`), which uses `SetRopeLength`, an export official
  `whip_rope` 1.1.0 does not have yet.
- Without the patch the job still works: it notices the export is missing and falls back to rebuilding the rope
  piece by piece, so the cable moves in small steps. If you prefer, set `reelCable = false`.
- It is written for **1.1.0 exactly**; on another version it may not apply. **Updating `whip_rope` removes the
  patch.**
- To apply it, copy `whip_rope-patch` into your `resources` folder and, from inside `resources`, run (on Windows, in
  Git Bash):

```sh
patch -p1 < whip_rope-patch/whip_rope-d11.patch
```

  then copy the contents of `whip_rope-patch/whip_rope-arquivos-novos/` over `whip_rope/` and delete
  `whip_rope-patch` from `resources`.
- The patch is LGPL-3.0, like `whip_rope`. The rest of the package is MIT.
- `whip_core` needs no patch at all.

## Commands and keys

| Command | Who uses it |
|---|---|
| `/towcreator` | admin (`d11.guincho` or `command`): points and calibration |
| `/townpc` | admin: calls an NPC job right away, for testing (be on duty) |
| `/rampdiag` | anyone: prints the state of the nearest truck's bed to F8 |

| Key | What it does (each player can rebind it in the FiveM key settings) |
|---|---|
| **Y** / **N** | accept / decline the call |
| **G** | GPS to the call |
| **H** | expand the call panel |
| **F6** | open the call in the phone app |

## Optional integrations

If the resource is running, the job uses it; if not, it is ignored without an error:

- `whip_phone` or `qs-smartphone`: the "Tow" app on the phone (see "The phone app", below).
- an MDT and a garage system belonging to the server that wrote this (`d11_police`, `d11_garages`): impounds
  logged and a police lot. Neither ships here and neither is missed.

## The phone app

The "Tow" app is optional: duty, calls with GPS, the rental point, requesting a private tow, impounding and "my
vehicles". No phone is a dependency — without one the job runs off the call panel and the desks.

It is a single app running on two phones:

| Phone | How it shows up | Difference |
|---|---|---|
| `whip_phone` (WHIP's own) | on its own, the "Tow" icon lands on the home screen | `whip_phone` has no camera or gallery, so **a violation removal is logged without a photo**; the rest works the same |
| `qs-smartphone` | in the phone's app store | complete, with the photo from the gallery |

- **F6** on the call panel opens the app straight on that call. With both phones running it opens
  `qs-smartphone`; to choose: `setr d11_guincho_phone whip` (or `qs`; the default is `auto`).
- **Photo for a violation removal:** only required when the server runs `qs-smartphone` (the phone with a
  gallery). With only `whip_phone`, or with `setr d11_guincho_phone whip`, the removal stands without a photo.
  With both running and no choice made, the app on `whip_phone` says the removal should be logged from the phone
  that has a gallery.
- The "your vehicle was removed" notice reaches the owner's phone if they carry one; players without a phone get
  WHIP's ordinary notification.
- `whip_phone` only opens with a voice system running (`whip_voice`): that is its rule, not this resource's.
- To put the app on another phone: `ui/app/app.js` is the app itself (`TowApp.mount(element, { request, lang })`)
  and `ui/app/iframe.js` and `ui/app/whip.js` are the two examples of how to host it.

## Not tested yet

- Two or more players around the same truck.

If something goes wrong, open an issue with the F8 log.

## License

MIT (`LICENSE`). Third-party material is listed in `NOTICE.md`.
