# Suggested PR for issue #17 (only after the multiplayer walkthrough passes)

**Title:** `feat(game-loop): complete round transitions and integrate landing/game-over cinematics`

**Base:** `feature/pranav-cutscene-manager` until cutscene PR #23 is merged, then `main`.
**Compare:** `feature/pranav-game-loop`

## Summary

Implements a room-server-controlled multiplayer game loop:

`LOBBY -> LOADING -> TAKEOFF -> FLYING -> LANDING / GAME_OVER -> LOADING (next round)`

## Changes

- `GameLoopManager` tracks loading, takeoff and flying using existing game events, then controls end-of-flight outcomes and resets a fresh airport while keeping the lobby / network players.
- Hooks cinematic landing and crash presentations into the final phases; cinematic aircraft and runway effects are visual-only and do not change networked physics.
- Hides gameplay UI during cinematics and restores it afterward.
- Improves introductory camera framing, adds another airport shot, and tightens takeoff framing.
- Adds purely cosmetic waiting-lounge environment and visual cargo/ramp signage to make the objective easier to understand.
- Retains existing cargo/takeoff code, network lobby system and multiplayer authority rules.

## Testing (replace this section with actual results before submitting)

- [ ] Game-loop unit tests: ___ passed, ___ failed, ___ orphans.
- [ ] Cargo tests: ___ passed, ___ failed.
- [ ] Takeoff tests: ___ passed, ___ failed.
- [ ] Two clients join the same lobby and receive the intro, then regain control.
- [ ] Loading, takeoff, flight, landing and round 2 work on both clients (host F8).
- [ ] Game Over / crash works on both clients (host F9).
- [ ] No persistent gameplay HUD during cutscenes; UI and camera restored.
- [ ] Cargo resets to 0/8, second round can take off, no stale RPCs or errors.
- [ ] Late joining and returning after a reset verified.

## Known boundaries

Passenger boarding and in-flight challenges have not been implemented as part of this PR. Landing is a local display sequence followed by a server-controlled airport reset, not interactive taxi/landing physics. The game-over sequence is connected to an API / host debug trigger; team gameplay still needs to call `finish_flight(false)` from a real damage/failure condition. The airplane GLB asset currently produces some `Resource file not found: res://` import warnings on a fresh import; confirm whether these cause visual issues during QA.

Closes #17 only when the team agrees the issue's scope has been met.
