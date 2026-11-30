# Antsy Airlines flight polish

Branch: `feature/flight-polish`, stacked on `feature/pranav-cutscene-manager`.

## Flight sky

`scenes/flight/flight_sky.tscn` is added under the airport by `scripts/levels/lobby.gd`, next to the cutscene runtime, on visual clients only.

- Listens to the existing `Takeoff.phase_changed` signal. When the plane starts flying, it puts the `flight.tscn` sky (ground color 0.66, 0.7, 0.76) into the flight loop's environment, keeps the cloud fog off the sky, and gives the fog the same color as the sky's ground.
- Does not change the takeoff or flight loop scripts. It only edits the environment copy the flight loop already made, so the airport's own sky is untouched for the next game.

## Test

Run `test/scene/test_flight_sky.gd`, then fly a real game: after the climb the sky outside the windows should stay blue when the clouds close in.
