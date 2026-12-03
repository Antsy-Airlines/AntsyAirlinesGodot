# In-game cutscene integration

## What this adds

`CutsceneRuntime` is instantiated once per airport load from `scripts/levels/lobby.gd`. It runs locally on visual clients, not on headless servers.

- **Loading intro:** waits until a local player camera exists, disables that player's movement/interactions, pans over the actual cargo pile and cargo door, then restores the player camera and inputs.
- **Takeoff:** listens to the existing `Takeoff.phase_changed` signal. When the plane starts moving, it shows a local exterior camera for the real runway-roll/liftoff/climb duration. It reads the existing `Takeoff.time_in` clock and NEVER moves the networked aircraft, cargo, runway, or scenery. It restores the player's original camera and controls at the end.
- **Landing and crash:** remain in `scenes/cutscenes/cutscene_preview.tscn` for demonstration. Live gameplay currently has no landing/crash phase events to connect them to. The team must add those server-authoritative transitions first.

## Test

1. Open the full game, not the cutscene preview. Start a lobby, join with two player clients, and start the game.
2. Each player should see the two-part cargo introduction followed by normal camera/movement controls.
3. Pick up and deliver cargo; confirm E interaction and HUD still work afterward.
4. Activate the cockpit shift handle. Both clients should see cinematic exterior shots while the existing takeoff makes the runway/airport recede and transitions to the flight loop.
5. After the cinematic, confirm both players have working movement, camera cycling with V, and interacting again.
6. Check the editor Output/Debugger for new errors. Run the existing takeoff tests.
7. Start a new game and repeat to ensure the intro does not play twice or lock controls.

## Notes

- The script waits for the local player to spawn and skips the intro if the actual takeoff has already started.
- Cinematic cameras are local-only. Scene state and the multiplayer server remain authoritative in existing scripts.
- This is **not** a complete game-loop/landing/crash implementation. It is intended to be reviewed in PR as a partial implementation of issue #18.
- If a headless server is running, the runtime node frees itself without launching cinematics.
- No changes are made to the existing takeoff script or the airplane scene.
