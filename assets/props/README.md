# Prop models

Drop a `<name>.glb` in this folder and the prop shows it instead of its grey-box placeholder; no code or scene
changes. Without the file the placeholder stays. This is handled by `PropVisual` (`scripts/props/prop_visual.gd`).

The model is visual only: the prop's collider stays as it is, so match the placeholder's size or players will
bump into air. Godot is Y-up, 1 unit = 1 metre. Apply scale and rotation before exporting (Blender: Ctrl+A), and
leave the model's root unrotated.

| File | Prop | Placeholder size (W x H x D, metres) | Origin | Facing |
|---|---|---|---|---|
| `crate.glb` | Light cargo crate | 0.8 x 0.8 x 0.8 | Bottom centre | Any (+Z faces away from the carrier) |
| `heavy_crate.glb` | Heavy (two-player) crate | 1.2 x 1.2 x 1.2 | Bottom centre | Any (the "HEAVY" tag floats above it on its own) |
| `food.glb` | Meal box (galley counter, carried, served) | 0.3 x 0.1 x 0.22 | Bottom centre | +Z faces away from the holder |
| `water.glb` | Water bottle | 0.09 x 0.24 x 0.09 | Bottom centre | Upright along +Y |
| `toolkit.glb` | Toolkit case | 0.42 x 0.16 x 0.26 | Bottom centre | +Z faces away from the holder; handle on top |
| `altitude_switch.glb` | Altitude control on the cockpit console | Plate 0.24 x 0.05 x 0.18, lever 0.08 x 0.22 x 0.08 on top | Bottom centre of the plate | The pilot stands on the -Z side |

Notes:
- Bottom centre means the model's lowest point sits at Y = 0, centred on X and Z. The game puts that point on the
  floor, counter top or in front of a player's hands.
- Keep the polygon count low: food and water are shown three times on each counter and once per player holding them.
- Imported trimesh colliders are one-sided; don't rely on the .glb for collision (colliders stay separate anyway).
- Text over a prop (the HEAVY tag, the TOOLKIT and ALTITUDE signs) is drawn by the game; don't bake it in.
