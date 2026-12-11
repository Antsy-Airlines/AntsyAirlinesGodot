# Kushagra Sehgal — Contributions

GitHub: [@ks18062006](https://github.com/ks18062006)

[← Back to README](../../README.md)

## Main Role

**User Interface & Input.** 

## Sub-Role

**Player Onboarding & Tutorial Design.** 

## Claims

Competency: Versioning and Team Development  
Level: Developed  
Evidence:
* Results screen PR: #43
* Conflict resolution on my branch (merge main into feature/results-screen): commit 834b6fe (github.com/Antsy-Airlines/AntsyAirlinesGodot/commit)
* Conflict resolution merge of PR 45 into main: commit 8cdf598 (github.com/Antsy-Airlines/AntsyAirlinesGodot/commit)
* Conflict resolution merge of PR 30 into main: commit e777b9d (github.com/Antsy-Airlines/AntsyAirlinesGodot/commit)
* CI on PR 43, 311 tests passed: github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs
* CI on main after the #30 merge, 364 tests with 1 failure in a teammate's passenger test: github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs
* Later CI on main, 376 tests passed: github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs
Explanation: I used my own feature branches and pull requests for the results screen, and I also merged two teammates' blocked PRs into main when they conflicted with that work. PR 43 is my results and payout branch. When I merged main into it, both sides had edited the same airport scene and the same door and electrical box scripts, because I had added crew stat signals on top of later challenge code. I kept the new signals and the new challenge code together (commit 834b6fe). For Aseel's passenger escort PR 45, main already had my results scripts in airport.tscn and her branch added passenger_escort.gd in the same resource list, so I kept all three entries and checked that the resource ids did not collide (commit 8cdf598). For Pranav's game loop PR 30, his restart_airport_round and my _unload_airport were added in the same spot in lobby.gd. They are separate functions so I kept both (commit e777b9d). I thought about pushing the conflict fixes to each PR branch and using the GitHub merge button, but I chose to land both PRs on main directly. The first merge attempt went stale because a README commit landed on main in the middle of it, so I redid the merges on top of that commit and ran the tests again. Those two merges skipped PR review, so I am using them as evidence of conflict resolution and testing, not as evidence of a review process. PR 43 is the better example of the normal branch, PR, CI, and merge flow. I verified it by running the full test suite before each push. CI on PR 43 passed (311 tests). CI on main at the #30 merge failed one test in a teammate's passenger file. That test failed the same way without my merge, and main was green later.

Competency: Code Standards and Review  
Level: Developed  
Evidence:
* Named payout constants instead of magic numbers: flight_results.gd L8-12 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* payout_for with a crash guard and the same named constants: flight_results.gd L52-56 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* should_go_home as a small single-purpose function: flight_results.gd L59-60 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* Guard clauses for clients, a crew already sent home, and a player already ready: flight_results.gd L45-46 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd), flight_results.gd L107-109 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd), and flight_results.gd L170-173 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* Typed UI constants and the Ready X/N label: results_screen.gd L3-11 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/results_screen.gd) and results_screen.gd L124-125 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/results_screen.gd)
* Tests whose names state the rule: test_payout.gd L11-46 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/test/unit/test_payout.gd)
* CI on main after the comment cleanup, 383 of 383 tests passed: github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs
Explanation: My results and payout code is written so a reviewer can follow the rule without guessing at magic numbers or hidden control flow. payout_for uses FAST_FIX_BONUS and DAMAGE_COST instead of raw numbers, so a change to the bonus stays in one place and the tests read the same constants. A crash returns 0 at the top of the function. should_go_home, _send_home, _show_ready, and _set_value each do one job. Early returns keep client computers from ending the flight, stop the crew from being sent home twice, and ignore a second ready-up from the same player. Names such as ready_ids, time_left, and FAST_FIX_TIME state what the values are. The scripts use typed constants, exports, and function signatures in the same GDScript style as the rest of the project. The test names state the rule, like a crash pays nothing and the payout never goes below zero. The formula could have used raw numbers in the function and in the tests. I kept named constants instead so a later balance change would not have to be edited in two places. I later had my own comments removed from the results, payout, lobby return, and crew stat files so the code would stand on the names, the guards, and the tests. I verified the style against the files on main at 205ad86. The full test suite passed 383 of 383 tests locally and again in CI on main.

Competency: Interaction Loops 
Level: Developed 
Evidence:
* Results and payout PR: #43 (#43)
* Payout formula and the 15 second ready-up rule: flight_results.gd L8-11 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* payout_for: flight_results.gd L52-56 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* should_go_home: flight_results.gd L59-60 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* Showing results and counting ready players: flight_results.gd L161-182 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/gameplay/flight_results.gd)
* Ready X/N and Back to Lobby: results_screen.gd L124-130 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/results_screen.gd)
* Return to the waiting room: lobby.gd L60-83 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/levels/lobby.gd) and high_level_network_handler.gd L351-363 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/scripts/network/high_level_network_handler.gd)
* Ready-up and payout tests: test_payout.gd L11-46 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/test/unit/test_payout.gd) and test_flight_results.gd L167-209 (github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/test/scene/test_flight_results.gd)
* Payout formula in the plan doc: docs.google.com/document/edit
Explanation: The end of a flight is a loop of player action and system response. The server ends the flight, every client shows the same crew report, each player presses Back to Lobby, the server counts who is ready, and the crew goes back to the waiting room together so the host can start again. The payout is cargo value times rating over 5, plus fast fix bonuses, minus damage, and a crash pays nothing. That formula comes from our plan. should_go_home sends the crew back when everyone is ready or when the 15 second countdown runs out, so one player who does not press the button cannot hold the whole crew on the results screen. The screen shows Ready X/N and the seconds left so that rule is visible. The lobby had no way back after a flight, so I added game_ended and end_game, and the lobby clears seats and held items when the airport is removed. When I merged PR 30, its own round restart and my return to lobby both tried to control the end of the flight. Hishaan later joined those into one ending in PR 48, which is his work, not mine. I verified it with unit and scene tests for waiting while someone is not ready, going home when everyone is ready, going home when the countdown runs out, a crash paying nothing, the flight ending only once, and a late joiner getting the results.

Competency: Evaluation and Iteration  
Level: Developed  
Evidence:
* Flight polish PR (merged Dec 6): [#61](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/61)
* Hide the interact hint: [commit 6971dfd](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/6971dfd3c53816535de3b2b9089c90acc300d14e)
* Loading timer waits for the intro: [commit 788edad](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/788edadc451f2e30b73272c06ee2feef8f9b39ce)
* Ocean below the plane in flight: [commit 9ebe1a6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30)
* clear_prompt: [interactor.gd L59-65](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scripts/interaction/interactor.gd#L59-L65)
* Clearing the hint when a cutscene locks the player: [cutscene_runtime.gd L141-162](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scripts/cutscenes/cutscene_runtime.gd#L141-L162)
* Intro tells the timer to wait: [cutscene_runtime.gd L37-43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scripts/cutscenes/cutscene_runtime.gd#L37-L43)
* Timer holds while any player is in a cutscene, and continues if someone leaves: [loading_timer.gd L59-65](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scripts/gameplay/loading_timer.gd#L59-L65) and [loading_timer.gd L115-130](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scripts/gameplay/loading_timer.gd#L115-L130)
* Ocean drop of 80 m: [flight_loop.gd L18](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scripts/levels/flight_loop.gd#L18) and [flight_loop.gd L41-50](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scripts/levels/flight_loop.gd#L41-L50)
* Water node at -80: [flight_loop.tscn L12-13](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/scenes/levels/flight_loop.tscn#L12-L13)
* Hint tests: [test_cutscene_runtime.gd L29-58](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/test/scene/test_cutscene_runtime.gd#L29-L58)
* Timer wait tests: [test_loading_timer.gd L96-123](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/test/scene/test_loading_timer.gd#L96-L123)
* Ocean height test: [test_takeoff.gd L240-248](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/9ebe1a6b8882bbe0ec25c0a736e8f028bfda8f30/test/scene/test_takeoff.gd#L240-L248)
* CI on PR 61, 389 of 389 tests passed: [run 47718422745](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47718422745)
Explanation: I found three bugs by playtesting on Dec 6 and then had them fixed. The loading countdown started as soon as the airport loaded, so it ran under the intro cutscene and the crew lost time they could not use. The timer now waits while any player is in the intro and starts when everyone is out, and it carries on if a player leaves mid-cutscene. The Press E to start the engines hint stayed on screen during takeoff because the cutscene turns off the interactor, so the last hint was never cleared. clear_prompt now runs when the player is locked, and the hint comes back after. When I first asked for the water to be visible, the first fix was aimed at the ocean around the airport, which was the wrong place. I corrected that. I meant the view out of the emergency door in flight. The flight ocean sat 400 m below the plane, and haze starts at 700 m and is solid by 1600 m, so at a normal glance the water faded into the same blue as the sky. I had it moved to 80 m below, and the islands moved with it so they stay at the same height as the water. 
Assistance: I used an AI assistant for organizing and writing the competency claims.
