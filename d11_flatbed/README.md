# d11_flatbed: a flatbed with a bed that moves

*Em português: [README.pt-BR.md](README.pt-BR.md).*

Vehicle add-on for **FiveM Enhanced (gen9)**. It is GTA V's `flatbed` with the bed split off the truck: the bed
became a separate object, which a small script slides back and tilts until its tip touches the ground. That is
what lets [d11_guincho](../d11_guincho) work on it without any paid vehicle.

**It is not a replace.** The model is called `d11_flatbed`; the game's `flatbed` (and any flatbed mod you already
have) is left alone.

Read `NOTICE.md`: the model is Rockstar's, only what we did to it is ours.

## Install

1. Copy the `d11_flatbed` folder into your server's resources.
2. `ensure d11_flatbed` in `server.cfg`, **before** `d11_guincho`.
3. Get in game and spawn the vehicle: `d11_flatbed`.

It only works on an **Enhanced** server with OneSync. The model files are gen9 and live in `stream_enhanced/`.
It depends on no framework.

## Using the bed

| Who | How |
|---|---|
| The driver, with the truck stopped | hold **left Ctrl** to lower, **left Shift** to raise |
| On foot, with `d11_guincho` | the panel on the side of the truck: **Lower the bed**, **Raise the bed**, **Stop the bed** |

The full travel takes 8 seconds: the bed slides about 1.6 m back and then tilts up to 13.7 degrees, resting on
the tip of the chassis. On the way down it **stops by itself when the tip touches the ground**, so on uneven
ground it stops short of the end of the travel.

## How it works

- `d11_flatbed.yft` is the truck without the bed. `d11_flatbed_prancha.ydr` is the bed, with its own collision.
- Each game creates its own copy of the bed and attaches it to the truck nearby. It is not a networked object.
- The position is a single number, 0 (stowed) to 1 (open), kept by the server on the truck (state bag `d11bed`).
  Every game reads the same number and walks the same path (`client/caminho.lua`), so everyone sees the bed in
  the same place, whoever owns the truck on the network.
- The server only accepts the command from the driver, or from someone on foot beside the stopped truck.

## For other scripts

Client exports (`exports.d11_flatbed`), all taking the vehicle:

| Export | Returns |
|---|---|
| `bed(veh)` | the bed object, or `false` |
| `fraction(veh)` | position from 0 to 1 |
| `lowered(veh)` | `true` when the tip is on the ground (or at the end of the travel) |
| `pose(veh)` | the bed's offset (y), height (z) and tilt in degrees relative to the truck |
| `clearance(veh)` | distance from the tip to the ground, in metres |
| `moving(veh)` | 1 lowering, -1 raising, 0 stopped |
| `move(veh, dir)` | 1 lowers to the ground, -1 raises, 0 stops |

Server export: `set(veh, value)` puts the bed straight at a position from 0 to 1.

## Calibrating in d11_guincho

`d11_guincho` already ships this model's calibration in `shared/initial-profiles.lua`. If you change the model,
calibrate again in `/towcreator`, **Vehicles** tab (the platform shows up there as "loose bed").

## Not tested yet

- Two players near the truck at the same time (the bed was built for it, but the test has not happened).

## How the model was made

By our own build scripts (not in this package), starting from the game's `flatbed.yft`:

1. `separa.py` works out, by mesh island, which pieces are the bed (the deck, the sides, the headboard, the
   winch on top) and takes those pieces out of the truck;
2. `prancha_prop.py` and `prancha_ytyp.py` assemble the bed as an object, with collision;
3. `caminho.py` generates the movement path (`client/caminho.lua`) from the animation made by hand in Blender;
4. `monta.sh` runs it all and copies the result into `stream_enhanced/`.

No triangle is cut or rebuilt, which is why the bed is identical to the game's.
