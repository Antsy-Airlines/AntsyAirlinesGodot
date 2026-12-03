# Cutscene QA checklist — issue #18

Test each selection in the **offline preview** after the opening intro finishes.

- [ ] 1: Cargo intro still has two clean pans over crates and the rear cargo door.
- [ ] 2: Plane starts on runway, moves forward, visibly leaves the ground and climbs. Camera follows; captions change through runway roll, liftoff, climb.
- [ ] 3: Plane starts airborne, visibly descends to the runway, touches down, then rolls forward with a landing-complete caption.
- [ ] 4: Plane visibly loses control, banks/nose-dives with smoke, hits the ground with an impact flash, and the screen shows GAME OVER / AIRCRAFT LOST.
- [ ] After the Game Over screen, pressing 1–4 resets the airplane and correctly replays a new cutscene.
- [ ] No missing resource errors or red GDScript parse errors in Godot's Output/Debugger.
- [ ] No multiplayer server is required for the preview; the original project's main scene is unchanged.
- [ ] The current branch is `feature/pranav-cutscene-manager` and only `scenes/cutscenes`, `scripts/cutscenes`, `docs/cutscenes` are staged.

**Not yet tested/implemented:** Multiplayer synchronization; landing gameplay physics; game-loop phase transitions; networked crash results.
