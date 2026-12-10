# Ralph Doria — Contributions

GitHub: [@ralphDoria](https://github.com/ralphDoria)

[← Back to README](../../README.md)

I made the design and architecture calls, reviewed and playtested the work, and ran the tests. Claude Code, an AI assistant, wrote most of the low-level GDScript and tests from those decisions. I'm not claiming I hand-wrote all code.

## Main Role

Network Programmer. Our first ENet client/server and the headless `--server` launch are my commits ([dd8c4e0](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dd8c4e0), [b644222](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/b644222)). They started from the [Godot high-level multiplayer tutorial](https://www.youtube.com/watch?v=YnfsyZJRsL8&t=2s), and dd8c4e0 first added `high_level_network_handler.gd`. I deployed the server to AWS EC2. I chose the server-authoritative request, set and apply pattern ([PR #16](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/16)). [PR #73](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/73) fixed the front desk's held-port bug, and [PR #101](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/101) added offline singleplayer.

## Sub-Role

UX Programmer. I designed how players use things and read the screen. That covers one E key with aim-based targeting and a floating `WorldMarker` ([PR #72](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/72)), the swappable pixel UI ([PR #70](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/70)), and the pixelated 3D view, Hide UI and controls list ([PR #106](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/106)). I also chose the game's sound effects and downloaded them from online ([PR #100](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/100)). We first put a placeholder lever sound in every slot to hear when each one plays ([3d047f3](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/3d047f3)), then swapped in real sounds ([51434ca](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/51434ca)) and fixed the landing, crash and takeoff sounds so they fade out when the crew skips a cutscene ([1ced7fc](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/1ced7fc), [d150487](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/d150487)). **[RALPH TO FILL: where each sound came from and its license, for the README's external assets table]**

## Contributions outside of roles

- The plane model was imported with working doors, ramp, gear, propellers and seats ([PR #13](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/13), [PR #16](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/16)).
- I modeled and textured the low-poly player character, learning from [Character modeling for beginners - Blender](https://www.youtube.com/watch?v=O6HQhs-gk50&t=543s). The mesh and animations went in with [f8f8d1c](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/f8f8d1c) (`JohnDavisRig.glb`).
- Server deployment covers the Linux server export preset ([c81c9e9](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/c81c9e9)), the EC2 instance, and the [production notes](../../docs/production-notes/server_export.md) ([0fd5526](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/0fd5526)).
- I made the call to give passengers specific food and drink requests instead of one generic snack. The galley got snack and drink varieties with a picker ([dcc0d4a](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dcc0d4a)), and each passenger now asks for one exact item, so the wrong one costs rating ([db3f251](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/db3f251), [PR #105](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/105)).
- I added the lobby upgrade shop to give the crew a reason to play another round. Each player has a wallet, and a crew that keeps crashing still gets some pity money so it can catch up ([b52f309](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/b52f309), [PR #107](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/107)).
- The systems-audit refactor ([PR #64](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/64)) added the `Challenge` base class, typed exports, `Carry` and `PlayerLock`.
- The F9 debug panel uses buttons instead of keybinds ([2f3d8c9](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/2f3d8c9)). Later it got per-challenge start buttons ([PR #102](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/102)) and a singleplayer admin mode ([PR #108](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/108)).

## Joint contributions

- The front desk and rooms are Aseel's ([#3](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/3), [#4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4), [#6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/6)). The held-port fix came from my commits ([7acf1c1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/7acf1c1), [a694d66](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a694d66)).
- The network test harness is Aseel's. My commits added the skip-vote and death suites and fixed the bot ([b12f9b6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/b12f9b6)).
- The drop timeout and late-join clock are Hishaan's. I only merged [PR #63](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/63).
- Cutscenes and the game loop are Pranav's ([#23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23), [#30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30)). [PR #99](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/99), from my branch, added the single `play()` entry, skip modes and the crew skip vote.
- The results screen is Kushagra's ([#43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43)). My commits only restyled it and kept it visible on Hide UI.
- The galley controls are part of Aseel's food service. [PR #72](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/72) replaced its Q key with E.

## Competency Claim #1: Debugging and Testing — Mastered

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** Front desk and room servers, network test bot, passenger gaze, gdUnit4 suites and CI.

### Claim

I chose to fix failures that cross processes, startup order or test order at their root cause instead of patching the symptom, and to pin each cause with a test.

### Technical Approach

These bugs rarely lived in one script. A leftover process, a bot started before autoloads, or a seed one suite left behind could each cause them. The approach was to make a silent failure report itself, find the one fact that explains it, and write a test that recreates that fact. Take a lobby that failed to re-host. A longer timeout would hide the failure and still fail. So a room that can't bind now sends `FAIL <code> <port> <error_string>` before quitting ([`high_level_network_handler.gd#L107`](../../scripts/network/high_level_network_handler.gd#L107)), and the desk probe-binds a port before using it ([`lobby_directory.gd#L310-L333`](../../scripts/network/lobby_directory.gd#L310-L333)).

### Development and Iteration

- The held port was fixed in [7acf1c1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/7acf1c1). Re-hosting failed with no message. A room left over from a crashed front desk still held the UDP port, so the new room quit silently. The commit first makes the failure visible with the FAIL report. Then it fixes it by skipping held or recently failed ports and retrying elsewhere.
- After the plane was added, 8 tests failed ([9a0152f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9a0152f)). The commit sorts them into three causes. One was missing inside window collision, a real bug the test caught. Another was a pad position hard-coded in the tests, and the last was net timing. The commit says the timing cause isn't confirmed, and the net test now retries up to 6 times.
- Every net bot failed to start before [b12f9b6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/b12f9b6). Naming `Passenger` compiled `passenger.gd` before the autoloads existed in the bot's `--script` SceneTree. The bot now reads the enum through the instance.
- Test order caused the bug in [ac790c2](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/ac790c2). `seed(1234)` in `test_lobby_codes` made every later suite draw the same numbers, so the challenge director always picked turbulence. The suite now reseeds.
- CI failed on main with a gaze test from PR #103 ([PR #104](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/104)). A window-seat passenger is about 2.53 m from the aisle spot, just outside `LOOK_RANGE` (2.5 m). The fix widened the range, since the test was right about what players should see.

### Testing and Evaluation

[`test_lobby_codes.gd#L89-L124`](../../test/unit/test_lobby_codes.gd#L89-L124) binds a real port with a second socket and checks that the desk skips it. It also checks that a failed port is skipped until it expires, and that the FAIL report reaches the player's message. PR #104 records `test_passengers_net` 5/5 and `test_passenger_gaze` 14/14 after the fix. Branches were compared with main before blaming a change. [PR #101](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/101) records `test_rooms` 3/3 on both main and the branch, and [PR #99](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/99) records a late-joiner flake passing 7/7 on rerun. There are limits. The free-port tests assume nothing else holds port 42070, and some late-joiner net tests are still flaky. **[RALPH TO FILL: CI run URLs for PR #104 or the held-port fix, if you want them linked]**

### Your Contribution

I made the high-level calls on these fixes, and Claude Code did most of the low-level implementation. The front desk and rooms are Aseel's ([#3](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/3), [#4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4), [#6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/6)). The held-port fix came from my commits. I claim Mastered because each case shows a decision about the cause, the approach taken or rejected, and a test that keeps the fix in place.

### Supporting Evidence

- [7acf1c1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/7acf1c1) and [`test_lobby_codes.gd`](../../test/unit/test_lobby_codes.gd) - a silent failure made to report itself, then fixed, with real-port tests.
- [9a0152f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9a0152f) - 8 failures sorted into three causes, with the unconfirmed one called out.
- [b12f9b6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/b12f9b6) - bot startup failure traced to compile order.
- [ac790c2](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/ac790c2) - a seed leaking between suites.
- [PR #104](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/104) - CI failure on main traced to a 3 cm range miss.

## Competency Claim #2: System Interrelations — Mastered

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** `Carry` (cargo, food service, toolkit, escort, death), front desk, rooms and client timeouts, singleplayer, game loop with integrity and the alert list, plane doors, seats, skip vote.

### Claim

I made the architecture calls that changed how our systems depend on each other. The goal was that a change in one system can't silently break another.

### Technical Approach

Our systems share three things. These are what a player holds, which computer decides, and how long one process waits for another. I gave each one owner or one written rule. Held items go through one server-owned [`Carry`](../../scripts/player/carry.gd#L1-L25) per player. Cargo, food, toolkit and escort call `can_pick_up()`, `pick_up()` and `release()`, and `drop()` hands the item back through the source's `drop_held(id)`. Its authority is the server even though the player is client-owned. Movement can be trusted to the client, but possession can't. Every shared action uses one flow. The client sends `_request_*`, the server validates it and broadcasts `_set_*`, and late joiners get `_apply_state`. Doors, seats, the skip vote and death all plug into that same contract. The alternative was what we had before, with each system checking the others. That grows with every new item.

### Development and Iteration

- Before [3a12864](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/3a12864) added `Carry`, food service exported a `CargoManager` only to ask `holds_crate(id)`. Every new held item meant more cross-checks. The systems audit flagged it and `Carry` replaced them. It paid off later. Drop with G ([36e406c](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/36e406c)) and death dropping held items ([63b1948](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/63b1948)) only talk to `Carry`.
- The timeouts changed across [7acf1c1...a694d66](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/compare/7acf1c1...a694d66). The first held-port fix made the player's `ASK_TIMEOUT` outlast one room start. But three tries plus the cleanup tick can take 32 s, longer than the player waited. [a694d66](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a694d66) derives `ASK_TIMEOUT` from `ROOM_TRIES * START_TIMEOUT + CHECK_TIME` ([`lobby_directory.gd#L17-L22`](../../scripts/network/lobby_directory.gd#L17-L22)) and starts it only once connected. Until then the short `CONNECT_TIMEOUT` applies, so a missing server still fails fast instead of after about 37 s.
- Singleplayer ([PR #101](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/101)) runs all the multiplayer code through an `OfflineMultiplayerPeer`. That exposed two hidden assumptions. RPCs the server sends itself were `call_remote`, which Godot refuses. Also, `multiplayer.is_server()` was used to mean "no screen", which muted a singleplayer host's footsteps. [ca48030](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/ca48030) made those RPCs `call_local` and uses `is_server_launch()` instead.
- Hidden game-loop links were removed in [7945267](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/7945267). Integrity used to scan the scene for anything with `finish_flight()`. The alert list hard-coded `FLYING := 3` and found the loop by node path. Now integrity emits `crashed` and the game loop connects to it. The alert list finds the loop by group and reads `GameLoopManager.Phase.FLYING`.

### Testing and Evaluation

[`test_carry.gd`](../../test/scene/test_carry.gd) (12 tests) checks the links between systems. The server refuses food while a crate is held and the toolkit while food is held. `drop()` sends food back to the galley and the toolkit back to its spot. [`test_lobby_codes.gd#L108-L111`](../../test/unit/test_lobby_codes.gd#L108-L111) asserts the timeout formula, so changing `ROOM_TRIES` or `START_TIMEOUT` alone fails a test. [`test_singleplayer.gd`](../../test/scene/test_singleplayer.gd) checks that we join ourselves with no socket and spawn as player "1". 7945267 added group-lookup and crash-outside-flight tests. [PR #72](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/72) records unit and scene 462/462 and net 46/46, and PR #101 records 493/493. Some limits remain. A few late-joiner net tests are flaky (PR #99), and the death net test wasn't run when it was added, as its commit says. **[RALPH TO FILL: any playtest observation that doors, seats or held items stayed in sync for every player]**

### Your Contribution

I chose the fixes. These were one owner for held items, a derived timeout and one code path for singleplayer. Claude Code did most of the low-level implementation. Aseel wrote the front desk, rooms and `CONNECT_TIMEOUT`, and Hishaan wrote integrity and the alert list. I claim Mastered because each change shows the design decision, the earlier approach it replaced, and tests that fail if the link breaks again.

### Supporting Evidence

- [3a12864](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/3a12864) - `Carry` replaces cross-system checks.
- [7acf1c1...a694d66](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/compare/7acf1c1...a694d66) - the desk's retry budget and the client's timeouts made consistent.
- [PR #101](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/101) and [`singleplayer.md`](../../docs/network/singleplayer.md) - one code path, and the `call_local` and `is_server_launch()` rules it forced.
- [7945267](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/7945267) - hidden game-loop dependencies removed.
- [fe490c1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/fe490c1), [4f5a9f7](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/4f5a9f7), [63b1948](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/63b1948) - the same request, set and apply flow in doors, the skip vote and death.

## Competency Claim #3: Interaction Design — Mastered

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** Interaction (`Interactable`, `Interactor`, E key, `WorldMarker`), pixelated 3D view with sharp world text.

### Claim

I redesigned how players use things around one rule. Press E on what you look at, and see a marker on exactly what E will use. When we pixelated the view, I chose to keep the text players must read sharp.

### Technical Approach

The interactor used to pick the nearest thing. The galley counter stands next to the front door, so one key couldn't tell them apart. Teammates worked around it with more keys, Q for the galley and left-click drag for passengers. I put everything on E instead. Targets are scored by distance plus `AIM_WEIGHT`, which is 1.5 m per radian off-aim ([`interactor.gd#L19`](../../scripts/interaction/interactor.gd#L19), [`#L143`](../../scripts/interaction/interactor.gd#L143)). A held item reports 0 m, so it always wins, and "Hold E" replaced the drag. A yellow `WorldMarker` sits over the current target, so players see what E will do before pressing it. The same class draws the amber loading-task marker.

### Development and Iteration

- The first version came in [fe490c1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/fe490c1). The crate's one-off prompt became a shared `Interactable` and `Interactor` that picked the nearest thing. That worked for doors and crates.
- Then it went wrong. With the galley beside the door, nearest-first failed. It was patched with Q ([9b51f5f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9b51f5f)) and left-click drag ([9250005](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9250005)), so players now had keys to learn per object.
- The redesign ([9cb0095](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9cb0095), [PR #72](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/72)) put everything on E, ranked aim before distance and added the marker. Later the marker got a bob ([de0add6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/de0add6)). Its colour had drifted, and [3aa004e](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/3aa004e) set it back to yellow.
- The pixel view came next ([fabcc8c...7bb386a](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/compare/fabcc8c...7bb386a)). Pixelating breaks world text into big pixels. So markers, name tags and speech go on a sharp layer drawn by a second camera. Floating signs and passenger labels joined later, while fixed signs stay pixelated. The trade-off is that walls don't hide sharp text.

### Testing and Evaluation

[`test_food_service.gd#L166`](../../test/scene/test_food_service.gd#L166) turns the player from the counter to the door and checks that E's target follows. [`test_interact_marker.gd`](../../test/scene/test_interact_marker.gd) (8 tests) checks that the marker floats over E's target, hides for a crate in our hands and steps aside for another marker. [`test_pixel_view.gd`](../../test/unit/test_pixel_view.gd) (8 tests) and [`test_sharp_text.gd`](../../test/scene/test_sharp_text.gd) (2 tests) check that readable text goes on the sharp layer and the overlay camera draws it. PR #72 records 462/462 plus net 46/46 and a playtest of every E prompt. [PR #106](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/106) records 567 cases and 0 failures. The design still has limits. Within one system, such as crates or passengers, the nearest still wins. The galley item picker is also mouse-only ([f304b24](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/f304b24)), an exception to E-only. **[RALPH TO FILL: who playtested the E-only controls and the pixel view, and what they said]**

### Your Contribution

The design calls were mine. These were everything on E, aim before distance, a marker on the target, and sharp text for what players must read. Claude Code did most of the low-level implementation. The galley and its Q key were Aseel's. I claim Mastered because the history shows the first design, why it failed, the redesign, and tests that check the new rule.

### Supporting Evidence

- [PR #72](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/72) - E-only, aim scoring and `WorldMarker`, with test counts and a playtest note.
- [9b51f5f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9b51f5f) - the extra-key workaround the redesign replaced.
- [`test_food_service.gd#L166`](../../test/scene/test_food_service.gd#L166) and [`test_interact_marker.gd`](../../test/scene/test_interact_marker.gd) - aim targeting and marker placement tested.
- [fabcc8c...7bb386a](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/compare/fabcc8c...7bb386a) - the pixel view and the sharp-text layer as it grew.

## Competency Claim #4: Engine Usage — Developed

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** Network bootstrap, dedicated server export (EC2), singleplayer, pixelated 3D view.

### Claim

I chose Godot's multiplayer, export and rendering features to go beyond the tutorial's example. That meant a headless server on EC2, an offline peer for singleplayer, and render layers with a second camera.

### Technical Approach

The [multiplayer tutorial](https://www.youtube.com/watch?v=YnfsyZJRsL8&t=2s) starts a server or client from buttons on localhost. We needed a server with no screen on a cloud machine. So it starts from a `--server` flag and runs headless. It takes its host from `--host=`, `ANTSY_HOST` or `DEFAULT_HOST`, because the EC2 IP changes on restart ([`high_level_network_handler.gd#L160-L174`](../../scripts/network/high_level_network_handler.gd#L160-L174)). Singleplayer uses `OfflineMultiplayerPeer`. This computer is peer 1 and joins itself like a client, so there's no second code path ([`singleplayer.md`](../../docs/network/singleplayer.md)). For the pixel view I chose a render layer and cull masks with a second camera, rather than drawing text into the low-res picture ([`pixel_view.gd`](../../scripts/ui/pixel_view.gd)).

### Development and Iteration

- It started with [dd8c4e0](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dd8c4e0), the tutorial's ENet setup with Make Server and Make Client buttons and `localhost`.
- [0d2de7b](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/0d2de7b) and [b644222](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/b644222) made it headless. They replaced the buttons with `--server`, added error checks on `create_server` and `create_client`, and made the host overridable.
- The export came with [c81c9e9](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/c81c9e9). "Export as dedicated server" segfaulted on the Linux instance, so I switched to "Export all resources". ENet also needed a UDP security rule. Setup took 2 hours and none of it was documented, so I wrote it down ([9261048](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9261048), [0fd5526](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/0fd5526)).
- The offline peer came with [ca48030](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/ca48030). Godot refuses a `call_remote` RPC to yourself, so self-called RPCs became `call_local`.

### Testing and Evaluation

[`test_singleplayer.gd`](../../test/scene/test_singleplayer.gd) checks that there's no socket and the peer is an `OfflineMultiplayerPeer`. It also checks that we are the server and host, and that player "1" spawns. [`test_pixel_view.gd`](../../test/unit/test_pixel_view.gd) checks that the block size follows the window, the layer sits under every HUD, and the overlay camera draws the sharp layer. The EC2 server has no automated test. **[RALPH TO FILL: how many players joined a real multiplayer session on the EC2 server, and when]**

### Your Contribution

The early server commits (dd8c4e0 to c81c9e9) and the production notes are mine. Claude Code did most of the low-level singleplayer and pixel view implementation from my decisions. **[RALPH TO FILL: confirm which early commits were hand-written]** I claim Developed because each feature solves a problem the tutorial's example doesn't cover. I don't claim Mastered. The segfault was worked around without finding its cause, and the effect on players hasn't been measured.

### Supporting Evidence

- [Godot Multiplayer Tutorial](https://www.youtube.com/watch?v=YnfsyZJRsL8&t=2s) and [dd8c4e0](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dd8c4e0) - the starting point.
- [0d2de7b](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/0d2de7b), [b644222](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/b644222) - headless launch and host override, beyond the tutorial.
- [`server_export.md`](../../docs/production-notes/server_export.md) - the segfault and UDP findings.
- [PR #101](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/101) - `OfflineMultiplayerPeer` singleplayer.
- [fabcc8c](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/fabcc8c) - render layer and overlay camera.
