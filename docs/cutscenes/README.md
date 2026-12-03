# Antsy Airlines cutscenes

Branch: `feature/pranav-cutscene-manager`. Work for issue #18.

## What plays in the offline preview

- **1 Cargo introduction**: The existing two shots over the cargo crates and airplane's open rear loading door. The intro is unchanged.
- **2 Takeoff**: The real `Takeoff.path_at()` runway roll, liftoff and climb trajectory is sampled at accelerated cinematic time. The plane model actually moves and pitches up, with a chase camera following it.
- **3 Landing**: The plane approaches above the actual airport runway, descends, touches down and rolls along the runway. This is a **visual demonstration** of a landing sequence, not a networked landing implementation.
- **4 Crash**: The plane loses control, rolls and dives with a lightweight smoke trail, impacts the runway with a flash/fireball, then displays a **GAME OVER / AIRCRAFT LOST** screen. This is a **visual demonstration**, not server-side damage or game-over logic.

## Why this is isolated

The current gameplay's takeoff script already controls the actual multiplayer transition by moving the airport relative to the stationary plane. The offline preview must not modify multiplayer physics, player movement, or network authority. Therefore the cutscene **preview only** temporarily animates the airplane model directly. During real multiplayer integration, the director will follow the actual scene's `Takeoff.phase_changed` state and move only the local cinematic camera; the server remains responsible for the airplane, passengers and cargo.

The preview instantiates `res://scenes/levels/airport.tscn` and uses the live nodes `Plane`, `RunwayStart`, `Takeoff`, and `Cargo/Crates`. It does not change the airport, airplane, game loop, or takeoff scripts. The work is deliberately confined to `scenes/cutscenes/`, `scripts/cutscenes/`, and `docs/cutscenes/`.

## Run locally

Open `res://scenes/cutscenes/cutscene_preview.tscn` (F6), or from CMD:

`"C:\Users\rajat\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --path "%USERPROFILE%\Downloads\AntsyAirlinesCutscenes" "res://scenes/cutscenes/cutscene_preview.tscn"`

Press `1`–`4` when a sequence has finished. The crash ends on a Game Over screen; press another number to replay. The airport intro launches automatically.

## Reuse

`CutsceneDirector.play_shots()` is for static subjects with moving cameras, as used by the cargo introduction.

`CutsceneDirector.play_motion(seconds, frame_update, leave_black)` calls `frame_update(progress)` every frame with `progress` between 0 and 1. This can animate cameras, captions and *preview-only* props. It performs the fades, captures and restores the previous camera and mouse mode, and fires `cutscene_started` and `cutscene_finished` signals. When `leave_black` is true, it leaves the screen black for an ending/scene transition.

## Remaining integration work

- Coordinate with the game loop owner (#17) to wire the cargo introduction to the loading phase and playback to the team-wide start signal.
- For multiplayer takeoff, subscribe to existing `Takeoff.phase_changed`. Show locally synchronized camera shots, but **do not** move the aircraft in the cinematic controller.
- Implement server-authoritative landing and crash/game-over phase results separately, then use the same camera and fade director to visualize those events.
- Decide whether to lock movement, skip a cinematic, and handle late joiners while a cinematic is in progress.

Only commit/push after testing. Do not overwrite or merge teammates' files into `main` directly.
