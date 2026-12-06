# Antsy Airlines - game loop controller

Issue #17. Developed separately from the draft cutscene manager PR #23.

## What this version does

The `GameLoopManager` lives under the persistent multiplayer lobby. It does not replace the team's cargo manager, takeoff system or flight environment. The room server owns the later phase changes, with reliable RPCs used for landing / next round.

The flow is:

`LOBBY -> LOADING -> TAKEOFF -> FLYING -> LANDING -> LOADING (round 2, 3, ...)`

A future server-side damage/crash system can also call `game_loop.finish_flight(false)`, which produces `GAME_OVER -> LOADING`.

- **LOBBY:** The team's host-start flow remains unchanged.
- **LOADING:** Watches `Cargo.cargo_changed` and exposes `all_cargo_loaded` / `loading_complete`. The cockpit shift lever still controls departure, even if crates remain. There is no passenger-loading mechanic to gate yet.
- **TAKEOFF:** Watches the existing `Takeoff.phase_changed`; it never changes the server's airplane trajectory or physics.
- **FLYING:** Watches `FlightLoop.time_flying` on the server. After 150 seconds it requests landing. FlightLoop's existing cloud settings are left alone.
- **LANDING:** This first version displays a full-screen arrival transition for 11 seconds, not physical landing gameplay. It provides a phase event for the real landing cutscene / physics to hook into later.
- **REPEAT:** All peers keep the same room and network players. They replace the airport with a fresh scene and reset players to its spawn points, restoring the cargo crates, doors and takeoff state. The existing cargo intro runs again.

The black transition is a temporary visual. The separate preview's landing animation is **not** attached to the playable game yet. Do not advertise physical landing or automatic passenger boarding as finished.

## Integration points

- `GameLoopManager.phase_changed(phase: int, round_number: int)` - emitted on each peer.
- `GameLoopManager.loading_complete(loaded: int, total: int)` - emitted when all eight crates are loaded.
- `GameLoopManager.finish_flight(success: bool)` - server-only entry point for landing (`true`) or crash/game over (`false`).
- `LOADING` and `TAKEOFF` are driven by existing game events; the manager does **not** move the plane.

The manager is instanced as `GameLoop` in `scenes/levels/lobby.tscn` and calls `restart_airport_round()` added to `scripts/levels/lobby.gd`.

## Debug walkthrough

Start the room server + clients using the GameLoop worktree. The default flight interval is 150 seconds **after** the 28-second takeoff, so the clouds have time to close in.

While flying in a Godot debug client, the **host** can press:

- **F8**: request landing now (server checks that the sender is the host)
- **F9**: request the placeholder Game Over transition now

Both shortcuts require the flight to have reached `FLYING` and work only in debug builds. They don't bypass the server.

A round reset does not disconnect players or change lobby codes.

## Known gaps, for teammates

- Landing currently shows a transition overlay, not the full visual landing cutscene or physical landing logic. Hook the cutscene director to the `LANDING` event when ready.
- Crash / Game Over is an API + UI transition; no damage or failure rules exist yet.
- Boarding passengers isn't implemented. The game can depart before all cargo is loaded, as the original game allows.
- Flight duration (150 seconds) and landing duration (11 seconds) are provisional gameplay values to be agreed with the team.
- Two-client, late-join, rejoining-after-round-reset, and camera / HUD tests must pass before this branch is proposed for merge.
- A cutscene HUD overlap and smoke-effect error from PR #23 remain separate polish work.

## Branch / PR strategy

This starter is based on `origin/feature/pranav-cutscene-manager` and belongs in a **new worktree/branch** `feature/pranav-game-loop`. Until PR #23 is merged, compare the game-loop work against the cutscene branch to avoid including all cutscene commits in a second PR. After PR #23 is merged, rebase the game-loop branch onto updated `main` and retarget its PR to `main`.
