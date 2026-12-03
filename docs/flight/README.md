# Antsy Airlines flight polish

Branch: `feature/flight-polish`, stacked on `feature/pranav-cutscene-manager`.

## Flight sky

`scenes/flight/flight_sky.tscn` is a child of the airport root in `scenes/levels/airport.tscn`, so it also works when the airport scene is run on its own (F6). It is harmless on a headless server, where nothing renders.

- Listens to the existing `Takeoff.phase_changed` signal. When the plane starts flying, it puts a clear blue sky (top 0.2, 0.42, 0.8; horizon 0.6, 0.75, 0.92; ground the ocean's deep blue) into the flight loop's environment, keeps the cloud fog off the sky, and gives the fog the horizon color.
- Does not change the takeoff or flight loop scripts. It only edits the environment copy the flight loop already made, so the airport's own sky is untouched for the next game.

The cockpit and cabin windows (`assets/plane/glass.tres`) are a light 12% tint now; at 47% opacity in a lit light blue on double-sided panes they washed the whole view outside into pale lavender.

## Flight cabin

`scenes/flight/flight_cabin.tscn` is also a child of the airport root (harmless on a headless server, where the engine sounds never play). When the plane starts flying it pauses the engine sound (`Plane.propellers.audio_players`) so the pressurized cabin is quiet, and unpauses it if the plane ever leaves the flying phase. It pauses rather than changing volume because the flight loop sets the engine volume every frame.

## Flight transition

`scenes/flight/flight_transition.tscn` is a child of the airport root. The takeoff swaps the runway for the flight scenery at `roll_time + climb_time` (28 s). The clouds start sweeping in 4.5 s before that (`cover_seconds + black_seconds - after_swap_seconds`), cover the screen after 2 s, stay fully covered for 3 s (the swap falls 2.5 s into that), then part over 2 s once `Takeoff.phase_changed` reports FLYING. It uses `SceneTransition.cover()` / `reveal()`. Its layer (110) is above the cutscene director's fade and captions, so the cutscene runtime's own camera handoff at the end of the takeoff happens behind it. It never moves cameras or players, and it frees itself on headless servers.

The clouds (`SceneTransition`, eased in and out): they roll in from the screen's edges toward the middle with a ragged, brighter front, the view darkens to black behind them, they drift slowly down the black screen in three parallax layers while covered, and they part from the middle outward to reveal.
Real cloud pictures: drop PNGs with transparent edges into `assets/transitions/clouds/`. Every picture there is used (12 at once, sized and faded by depth, sweeping in from the edges and parting outward); the shader's own clouds turn off. With no pictures, the shader draws the clouds.

## Ocean, islands and haze

- `assets/terrain/ocean_water.tres` is our water shader with the flight.tscn settings. The airport's `Ground/Ocean` (16 km, 1 m under the grass) uses it, so the airport is an island in the ocean during the takeoff.
- The flight loop's water uses the same material, scrolling back with the islands. There are 4 islands, 2200 m apart along the flight, alternating 700 m left and right, the first 900 m ahead.
- Haze is depth fog, thickest at the horizon so the ocean's edge never shows: the airport from 1500 m (clear) to 4500 m (only haze), in flight from 700 m to 1600 m. The flight haze is what keeps the next island hidden until the one before has gone by. Once the clouds close in (after 120 s) the flight haze pulls in to 0-300 m. The haze color matches each sky's horizon.

## Sprint

Hold Shift (`sprint` input action) to run at `sprint_multiplier` times walking speed (`scripts/player/player.gd`). The cargo manager sets the player's `hands_free` each frame next to `speed_mul`, so sprinting is blocked while carrying or holding a crate.

## Scene transition

`scenes/transitions/scene_transition.tscn` is autoloaded as `SceneTransition`. `SceneTransition.change_scene(path)` fades to black with clouds drifting from top to bottom (`transition_clouds.gdshader`, same noise settings as the flight clouds), switches the scene, holds briefly, then fades back in. It is laid out like `CutsceneDirector` (`FadeLayer/Blackout`, `fade_seconds`, `_fade_to`) and sits above its layers.

- Routed through it: title screen to lobby (`title_screen.gd`) and back to the title on a disconnect (`high_level_network_handler.gd`).
- Not routed: the `--server` / `--room` switches in `title_screen.gd`, since servers have no screen. Headless runs always switch straight away.

## Test

Run `test/scene/test_flight_sky.gd`, `test/scene/test_flight_cabin.gd` and `test_shift_runs_only_with_free_hands` in `test/scene/test_cargo.gd`, then fly a real game: after the climb the cabin should go quiet, and the sky outside the windows should stay blue when the clouds close in.
