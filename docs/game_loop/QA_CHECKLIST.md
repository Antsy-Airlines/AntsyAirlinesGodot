# Game loop QA - issue #17

Use the separate `AntsyAirlinesGameLoop` worktree, not the already reviewed cutscene branch.

- [ ] Run the new unit test with Godot 4.7.2: `res://test/unit/test_game_loop_manager.gd`.
- [ ] Lobby / host start still works with two players.
- [ ] Both see the cargo introduction and can move and load crates afterward.
- [ ] Cargo reaches 8/8 and departure remains controlled by the cockpit lever.
- [ ] Both clients see the live takeoff cinematic; no duplicate airplane motion.
- [ ] `GameLoop` prints phases `LOADING`, `TAKEOFF`, and `FLYING` in order.
- [ ] Host presses F8 after takeoff in a debug build; both clients see `LANDING` overlay.
- [ ] After the arrival transition, players stay connected with the same lobby code.
- [ ] Both players respawn at the terminal and cargo resets to 0/8.
- [ ] The intro replays for the next round, without broken cameras or controls.
- [ ] Second round can take off again.
- [ ] Late joiners during flight and a second round see the correct scene/state.
- [ ] Optional host F9 check for GAME OVER transition.
- [ ] Nothing on `main` or `feature/pranav-cutscene-manager` was changed.

**Important:** landing and crash use placeholder overlays until matching gameplay/cutscene transitions are integrated. Runtime has not yet been verified in Godot in the code-generation environment.
