# Antsy Airlines flight polish

Branch: `feature/flight-polish`, stacked on `feature/pranav-cutscene-manager`.

## Flight sky

`scenes/flight/flight_sky.tscn` is added under the airport by `scripts/levels/lobby.gd`, next to the cutscene runtime, on visual clients only.

- Listens to the existing `Takeoff.phase_changed` signal. When the plane starts flying, it puts the `flight.tscn` sky (ground color 0.66, 0.7, 0.76) into the flight loop's environment, keeps the cloud fog off the sky, and gives the fog the same color as the sky's ground.
- Does not change the takeoff or flight loop scripts. It only edits the environment copy the flight loop already made, so the airport's own sky is untouched for the next game.

## Flight cabin

`scenes/flight/flight_cabin.tscn` is added the same way. When the plane starts flying it pauses the engine sound (`Plane.propellers.audio_players`) so the pressurized cabin is quiet, and unpauses it if the plane ever leaves the flying phase. It pauses rather than changing volume because the flight loop sets the engine volume every frame.

## Sprint

Hold Shift (`sprint` input action) to run at `sprint_multiplier` times walking speed (`scripts/player/player.gd`). The cargo manager sets the player's `hands_free` each frame next to `speed_mul`, so sprinting is blocked while carrying or holding a crate.

## Test

Run `test/scene/test_flight_sky.gd`, `test/scene/test_flight_cabin.gd` and `test_shift_runs_only_with_free_hands` in `test/scene/test_cargo.gd`, then fly a real game: after the climb the cabin should go quiet, and the sky outside the windows should stay blue when the clouds close in.
