# Antsy Airlines flight polish

Branch: `feature/flight-polish`, stacked on `feature/pranav-cutscene-manager`.

## Flight sky

`scenes/flight/flight_sky.tscn` is a child of the airport root in `scenes/levels/airport.tscn`, so it also works when the airport scene is run on its own (F6). It is harmless on a headless server, where nothing renders.

- Listens to the existing `Takeoff.phase_changed` signal. When the plane starts flying, it puts the `flight.tscn` sky (ground color 0.66, 0.7, 0.76) into the flight loop's environment, keeps the cloud fog off the sky, and gives the fog the same color as the sky's ground.
- Does not change the takeoff or flight loop scripts. It only edits the environment copy the flight loop already made, so the airport's own sky is untouched for the next game.

## Flight cabin

`scenes/flight/flight_cabin.tscn` is also a child of the airport root (harmless on a headless server, where the engine sounds never play). When the plane starts flying it pauses the engine sound (`Plane.propellers.audio_players`) so the pressurized cabin is quiet, and unpauses it if the plane ever leaves the flying phase. It pauses rather than changing volume because the flight loop sets the engine volume every frame.

## Sprint

Hold Shift (`sprint` input action) to run at `sprint_multiplier` times walking speed (`scripts/player/player.gd`). The cargo manager sets the player's `hands_free` each frame next to `speed_mul`, so sprinting is blocked while carrying or holding a crate.

## Scene transition

`scenes/transitions/scene_transition.tscn` is autoloaded as `SceneTransition`. `SceneTransition.change_scene(path)` fades to black with clouds drifting from top to bottom (`transition_clouds.gdshader`, same noise settings as the flight clouds), switches the scene, holds briefly, then fades back in. It is laid out like `CutsceneDirector` (`FadeLayer/Blackout`, `fade_seconds`, `_fade_to`) and sits above its layers.

- Routed through it: title screen to lobby (`title_screen.gd`) and back to the title on a disconnect (`high_level_network_handler.gd`).
- Not routed: the `--server` / `--room` switches in `title_screen.gd`, since servers have no screen. Headless runs always switch straight away.

## Test

Run `test/scene/test_flight_sky.gd`, `test/scene/test_flight_cabin.gd` and `test_shift_runs_only_with_free_hands` in `test/scene/test_cargo.gd`, then fly a real game: after the climb the cabin should go quiet, and the sky outside the windows should stay blue when the clouds close in.
