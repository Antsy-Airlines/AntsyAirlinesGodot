# Antsy Airlines — cutscene and game-loop completion bundle

**Repository:** Antsy-Airlines/AntsyAirlinesGodot

**Existing PR:** #23 is a regular, open cutscene PR (`feature/pranav-cutscene-manager` to `main`).

**This worktree:** `%USERPROFILE%\Downloads\AntsyAirlinesGameLoop` (`feature/pranav-game-loop`).

## What this bundle changes

- Connects the *local-only* landing cinematic to the existing server-owned `LANDING` phase. The airplane, runway and camera seen in that transition are presentation-only. The room server still handles gameplay state and round restart.
- Adds a *local-only* crash/Game Over cinematic invoked by the loop's `GAME_OVER` phase. The host can test it with F9 once the game is flying. There is no automatic damage/crash gameplay yet.
- Hides cargo HUD, interaction prompts, seat hints and lobby code during all cutscenes; restores original visibility and input handling afterwards.
- Makes takeoff framing closer; adds a third establishing shot to the cargo intro and moves cinematic captions lower.
- Builds a visual-only airport-style lobby with a gate sign, benches, floor accents and lighting. No new collision or networked game objects are added.
- Adds cargo/ramp objective signs, floor outlines and warm lighting to the live loading scene, hidden after takeoff.
- Keeps existing team cargo and takeoff mechanics unchanged. The room server still chooses phase transitions.

## What is NOT done by this bundle

- Automatic passenger boarding, passenger NPC AI and flight emergencies/turbulence/electrical-repair systems.
- The Integrity/Passenger Rating win/loss rules or a server-side crash trigger from health. `GameLoopManager.finish_flight(false)` is the future integration point.
- A physical playable landing, taxiing and unloading sequence: the cinematic conveys landing before a clean airport reset.
- Visual/performance QA or multiplayer testing: installed code is not proof that it runs correctly with clients. Run tests and inspect the visuals before opening the game-loop PR.
- The team's overall release, CI and merges.

## Safety

The installer refuses the wrong branch. It backs up current scripts before replacing them, does not stage or commit or push, and does not touch the existing `feature/pranav-cutscene-manager` branch or `main`. It refuses an unknown version of a file rather than silently overwriting it. Existing generated `.gd.uid` files and `assets/characters/animations/walk.res` are left untouched.

## Windows commands — code installation

Save both `AntsyAirlines_AllMyWork_Patch.zip` and `install_antsy_all_my_work.cmd` to Downloads. Close Godot and the room server before installation.

```bat
call "%USERPROFILE%\Downloads\install_antsy_all_my_work.cmd"

git -C "%USERPROFILE%\Downloads\AntsyAirlinesGameLoop" status --short
```

If installation succeeds, the working tree includes updated cutscene and game-loop scripts, two new polish scenes and scripts, a lobby script edit, and this guide. Do not stage every file blindly.

## Windows commands — automated validation (can run later)

```bat
call "%USERPROFILE%\Downloads\check_antsy_all_my_work.cmd"
```

The validation script imports resources, runs the game-loop unit tests, the cargo scene tests and the takeoff tests, and saves outputs in a separate Downloads log folder. It stops and reports a failure if a command returns a nonzero status.

## Windows commands — interactive multiplayer QA (can run later)

**CMD window 1 — room/front desk server:**

```bat
"%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --headless --path "%USERPROFILE%\Downloads\AntsyAirlinesGameLoop" -- --server
```

**CMD window 2 — first client:**

```bat
start "" "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --path "%USERPROFILE%\Downloads\AntsyAirlinesGameLoop"
```

Wait for the first to connect; run the same one-line command a second time. Create a lobby once, join the same code in the second client, then have the host start.

- Lobby: decorative lounge visible, and host can start normally.
- Cargo intro: **three** shots; gameplay HUD hidden; controls return at the end.
- Cargo: crates can be moved, carried and loaded, heavy crates still need two players.
- Takeoff: pull shift handle; cinematic shows no gameplay HUD; reaches normal flight.
- **F8** on the host during FLYING: both see the landing cinematic; the same lobby survives and round 2 begins at 0/8 crates. Test a second takeoff.
- On a separate flight, **F9** on the host: both see the crash/Game Over sequence; the same lobby survives into a new round.
- Ensure both clients keep working first-person cameras, can pick up crates, and do not display errors or orphan-node warnings. Check late joiners and re-joining after a reset.

## Stage/commit only after test results are acceptable

The game-loop branch is stacked on top of the cutscene PR branch. Do not push a new game-loop PR until team or user checks the walkthrough.

The installer updates these existing scripts (the game-loop script is still untracked until your first game-loop commit):

- `scripts/gameplay/game_loop_manager.gd`
- `scripts/cutscenes/cutscene_runtime.gd`
- `scripts/levels/lobby.gd`

It adds:

- `scripts/polish/lobby_environment.gd`
- `scripts/polish/airport_loading_decor.gd`
- `scenes/polish/lobby_environment.tscn`
- `scenes/polish/airport_loading_decor.tscn`
- `docs/game_loop/COMPLETION_GUIDE.md`
- `docs/game_loop/PR_DESCRIPTION.md` (PR text to use after actual testing)

The prior local game-loop setup also introduced `scenes/gameplay/game_loop_manager.tscn`, `scenes/levels/lobby.tscn` edits, `docs/game_loop/README.md`, `docs/game_loop/QA_CHECKLIST.md`, and `test/unit/test_game_loop_manager.gd`. All belong in the eventual game-loop commit, if verified.

Avoid `git add -A` because Godot has already modified unrelated `walk.res` and generated UIDs. Stage only reviewed paths. Do **not** force push, merge or rebase an untested branch.

When PR #23 is merged, rebase `feature/pranav-game-loop` onto the new `main` and open a separate PR for issue #17. If #23 is not yet merged, open the game-loop PR with base `feature/pranav-cutscene-manager` and retarget it after the merge.
