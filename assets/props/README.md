# Prop models

Drop a `<name>.glb` in this folder and the prop shows it instead of its grey-box placeholder; no code or scene
changes. Without the file the placeholder stays. This is handled by `PropVisual` (`scripts/props/prop_visual.gd`).

The model is visual only: the prop's collider stays as it is. `PropVisual` scales each model evenly to fit inside its
placeholder's box (sizes below) and stands its bottom centre on the placeholder's, so a model exported at the wrong
size still lines up. Its proportions are kept, so a model shaped unlike the placeholder leaves gaps. Godot is Y-up,
1 unit = 1 metre, and the model's front should face +Z.

| File | Prop | Placeholder size (W x H x D, metres) | Facing |
|---|---|---|---|
| `crate.glb` | Light cargo crate | 0.8 x 0.8 x 0.8 | Any (+Z faces away from the carrier) |
| `heavy_crate.glb` | Heavy (two-player) crate | 1.2 x 1.2 x 1.2 | Any (the "HEAVY" tag floats above it on its own) |
| `<snack id>.glb` | A snack (`red_chips`, `blue_chips`, ...) | 0.26 x 0.44 x 0.18 | +Z faces the player at the counter |
| `<drink id>.glb` | A drink (`water`, `milk`, `orange_juice`, `apple_juice`) | 0.18 x 0.48 x 0.18 | +Z faces the player at the counter |
| `toolkit.glb` | Toolkit case | 1.26 x 0.48 x 0.78 | +Z faces away from the holder; handle on top |
| `altitude_switch.glb` | Altitude control on the cockpit console | Plate 0.24 x 0.05 x 0.18, lever 0.08 x 0.22 x 0.08 on top | The pilot stands on the -Z side |

## Snacks and drinks

The varieties are listed in the menu, `assets/service/service_menu.tres` (`ServiceMenu`, one `ServiceItem` each: id,
kind, name, placeholder colour). To add one, add an item there and drop `<id>.glb` here. The galley counter shows
every variety of its kind, and the item picker shows them in a grid.

## Baking downloaded models

Downloads (e.g. from Sketchfab) usually come huge, rotated, off-centre, or as a pack of several objects. The original
files live in `source/` (ignored by Godot, `.gdignore`), and `tools/bake_prop.py` turns them into the files here. It
needs Python 3 with numpy and Pillow. It keeps one object, applies all the transforms, puts the origin at the bottom
centre, scales it to fit, and crops and shrinks the textures:

```
python tools/bake_prop.py assets/props/source/low_poly_fluffy_chips_pack.glb assets/props/red_chips.glb --node Plane.001 --fit 0.26 0.44 0.18
```

How the current files were made:

| File | Source | `--node` | Other options |
|---|---|---|---|
| `crate.glb` | `psx_style_low_poly_crate_1.glb` | (whole file) | `--fit 0.8 0.8 0.8` |
| `heavy_crate.glb` | `low_poly_metal_crate.glb` | (whole file) | `--fit 1.2 1.2 1.2 --max-texture 1024` |
| `red/blue/green/orange/purple_chips.glb` | `low_poly_fluffy_chips_pack.glb` | `Plane.001` to `Plane.005` (in that colour order) | `--fit 0.26 0.44 0.18` |
| `milk.glb`, `orange_juice.glb`, `apple_juice.glb` | `free_package_drinks.glb` | `Milk_blue straw`, `orange juice_white straw`, `apple juice_yellow straw` | `--turn 90 --fit 0.18 0.48 0.18` (art faces -X) |
| `water.glb` | `low_poly_water_bottle.glb` | (whole file) | `--fit 0.18 0.48 0.18` |
| `toolkit.glb` | `low_poly_toolbox.glb` | (whole file) | `--fit 1.26 0.48 0.78` |

`crate.glb` uses `crate_material.tres` instead of its embedded material (set in its import settings, Materials >
Material > Use External), for nearest filtering: its 64 px PSX-style texture stays crisp instead of blurring.

Notes:
- Bottom centre means the model's lowest point sits at Y = 0, centred on X and Z. The game puts that point on the
  floor, counter top or in front of a player's hands.
- Keep the polygon count low: every variety stands on its counter, shows in the picker, and shows once per player
  holding one.
- Imported trimesh colliders are one-sided; don't rely on the .glb for collision (colliders stay separate anyway).
- Text over a prop (the HEAVY tag, the TOOLKIT and ALTITUDE signs) is drawn by the game; don't bake it in.
- Check the licence of downloaded models (Sketchfab's are often CC BY, which needs a credit in the game).
