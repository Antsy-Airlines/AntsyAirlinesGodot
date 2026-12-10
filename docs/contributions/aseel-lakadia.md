# Aseel Lakadia — Contributions

GitHub: [@aseel332](https://github.com/aseel332)

[← Back to README](../../README.md)

## Main Role

**Game Systems Designer.** My main role was designing and implementing the different challenges that passengers create during a flight. I also made sure these challenges were handled by the server and properly synced across all players.

- Food and water requests ([#28](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/28))
- Passenger Rating system ([#29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29), merged into `main` through [#31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31))
- Passenger escort system ([#45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45))
- Passengers getting knocked out of their seats during turbulence ([#46](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/46))

Before working on the passenger challenges, I implemented the cargo system which included carrying crates, having two players carry heavier crates together and loading them inside the plane ([#10](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/10), [#11](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/11), [#20](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/20)). I also worked on the plane takeoff and flight loop ([#21](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/21)).

## Sub-Role

**Network & Gameplay Programming.**

- **Front end and lobby:** I worked on the title screen, setting usernames, displaying names above players and creating a lobby system where players could create and join rooms using a code ([#1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/1)–[#4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4)).
- **Server:** I implemented a front desk server which generates lobby codes and starts a separate room server for each lobby.
- **Airport:** I worked on the airport map, allowing the host to start the game and also built the terminal door interactions which took a lot of time.([#5](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/5)–[#9](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/9)).
- **Server logs:** I added separate log files for each room server and more detailed logging to help us understand why rooms were closing ([#44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44)).

## Contributions outside of roles

- **Tests and CI:** I set up automated testing using gdUnit4 and GitHub Actions ([#14](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/14)). I also created a network testing setup which starts actual servers and connects bot players. Our main branch now has 383 tests across 41 files, out of which I wrote 18 files and my teammates added the rest using the same setup.
- **Integration:** I merged a lot of my teammates' PRs into `main` after checking that the tests passed. I also helped resolve the merge conflict on Hishaan's passenger NPC branch.

## Joint contributions

- **The challenge director:** Hishaan implemented the challenge director which decides when challenges start ([#42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42)). I integrated my challenges with it using `can_start()`, `start()` and `active_count()`.
- **The results screen and payout:** Kushagra implemented the results screen and payout system ([#43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43)), which uses my Passenger Rating system to calculate the final payout.
- **Merging my last PRs:** Kushagra merged #44, #45 and #46 and resolved the conflict in `airport.tscn` when merging #45 into `main`.
- **Passenger NPCs:** Hishaan implemented the passenger NPCs which I used for my food and water, escort and turbulence challenges.

---

## Competency Claim #1: Debugging and Testing — Mastered

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Automated test suite and CI, network test harness, front desk and room servers, cargo crates.

### Claim

I am claiming **Mastered in Debugging and Testing** because I built the automated testing setup for our project and used it throughout development to find and fix bugs. Since our game is multiplayer, just testing individual functions was not enough, so I implemented a way to test the game using actual server processes and bot players.

Using this setup I found bugs in the cargo system, figured out why a test was failing on Linux but not on Windows and improved our server logging to help debug players getting disconnected.

### Technical Approach

Initially we did not have automated tests, so we had to manually open multiple game windows and play through the interactions. This became more difficult as we added more multiplayer features.

I decided to split testing into three levels:

- **Unit tests:** Test individual parts of the game like username validation, lobby codes, server rules and passenger rating calculations.
- **Scene tests:** Load the actual game scenes and test how different nodes and gameplay systems interact with each other.
- **Network tests:** Start a real room server and multiple bot players as separate processes. The tests send commands to the bots and check whether the game state is consistent across players.

I wanted separate network tests because certain problems would not show up when testing a scene locally, like players joining late, the host leaving or a player not receiving an updated game state.

In [`net_suite.gd` `_launch`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/helpers/net_suite.gd#L63), each process starts with its own log file. I configured CI to upload these logs whenever a test fails so we could see what happened instead of just getting a failed assertion.

### Development and Iteration

- **Finding a bug with the cargo crates:** While testing crate interactions, I found that dropping a crate where another player was standing could push them away or get them stuck. I added a `settling` state where the crate's collision remains disabled after being dropped ([`cargo_crate.gd` L24](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/props/cargo_crate.gd#L24)). A shape query checks whether a player is still overlapping the crate before enabling its collision again ([fix](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a81779b5c2ce48e463f8c7d801a087fd53a87767)).

- **Debugging a test that only failed on Linux:** During one of our first CI runs ([run 45517958424](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/45517958424)), `test_check_rooms_forgets_closed_and_silent_rooms` was failing even though it worked on Windows.

  - The test used its own process ID to represent a running room server. From the logs I found that the front desk was removing this room even though it was supposed to be running.
  - The issue was with `OS.is_process_running()` on Linux, where it only recognizes child processes of the current program.
  - Rather than changing the server logic just to make the test pass, I changed the test to start a real headless child process representing the room server ([`_stand_in()`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/unit/test_lobby_codes.gd#L26), [commit a9728a1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a9728a1b9e831f23ede15a9e03b324a10f12882f)). This made the test work on both platforms without changing the server implementation.

- **Fixing a race condition in a network test:** One of the tests was pressing E before bot B received the updated state showing that bot A was inside the plane. I changed the test to wait for that state instead of assuming the update had already happened ([dc24dc6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dc24dc64d8ba25545e57cea13a8d6e38296e9a19)).

- **Improving the server logs:** Players were sometimes getting disconnected from rooms but the logs did not tell us why. In [#44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44), I added [`close_reason()`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/network/lobby_directory.gd#L232) to distinguish between three reasons a room can close:

  - The room process stopped running, along with its exit code.
  - The room never sent the READY message.
  - The room stopped responding.

  I also added logging for room freezes lasting 3 seconds or more and made each room write to its own `room_<code>.log` file.

### Testing and Evaluation

- **Automated test results:** Our main branch has 383 tests which run on every PR and push to `main`. The last full CI runs passed all 383 tests.

- **Use by other teammates:** My teammates were able to use the testing setup for their own features. There are now 8 network test files using `net_suite.gd` along with the bot and test-room helpers. For example, Hishaan added [`test_full_round_net.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/net/test_full_round_net.gd) in [#60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60), which tests two complete rounds using 3 bots.

- **Debugging actual gameplay issues:** The logs I added in #44 are being used to investigate players getting disconnected during actual playtests ([#49](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/issues/49)).

- **Limitation with network testing:** Some network tests still rely on fixed waiting times using `STEP_WAIT`. This makes them slower and there is a possibility that the state has not synced before the next action. Ideally more tests should wait for a specific game state rather than a fixed amount of time.

- **Limitation with the disconnect issue:** I have not completely solved the disconnect issue. The new logs give us more information to work with when it happens again and #49 is still open.

### Your Contribution

- **Mine:** I set up gdUnit4, created the GitHub Actions workflow, implemented the network testing helpers in `test/helpers` and `test/net` and wrote 18 of the 41 test files. I also fixed the crate collision bug, diagnosed the Linux CI failure and improved the server logs in #44.
- **Teammates':** My teammates added the remaining test files using the same setup. Hishaan added `test_full_round_net.gd` and changed the test timeouts in #60.
- **AI assistance:**&#x20; I used AI to get assistance on writng and figuring out edge cases. i asked thing like what could break and what htings I should be careful about. Secondly, I used AI and GDScript docs to get assistance on writing the tests. I copied the test library from one of the execise and understood and wrote tests based on that. Secodly I asked AI to summarise my work on writing test, so I have all the context in one place before I wirte my claims. 

### Supporting Evidence

- [PR #14](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/14): Initial automated testing setup and CI workflow.
- [`tests.yml`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/.github/workflows/tests.yml): Running tests on every PR and uploading logs on failure.
- [Failing CI run 45517958424](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/45517958424) and [fix a9728a1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a9728a1b9e831f23ede15a9e03b324a10f12882f): The Linux specific test failure and its fix.
- [Commit a81779b](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a81779b5c2ce48e463f8c7d801a087fd53a87767): Fixing the crate collision bug.
- [PR #44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44): Improving the room server logs.
- [Issue #49](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/issues/49): Using the logs to investigate disconnects.

---

## Competency Claim #2: Versioning and Team Development — Mastered

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Git branches and PRs, CI, merging and conflict resolution across the team.

### Claim

I am claiming **Mastered in Versioning and Team Development** because throughout the project I followed a structured development process using feature branches, detailed pull requests and automated testing before merging into `main`.

Since we had multiple developers working on the same game, I also spent a good amount of time integrating my teammates' work and resolving conflicts. I made a few mistakes during this process which helped me improve how I handled dependent branches and PRs later in the project.

### Technical Approach

- **Feature branches:** I worked on each major feature in its own `feature/*` branch instead of directly working on `main`. This allowed me to develop features without affecting what my teammates were working on.

- **PR descriptions:** I included a Summary, Context, Changes per commit and How to Test section in my PRs. The idea was that another developer should be able to understand and test my changes without having to ask me how everything works. [#45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45) is an example of this.

- **Stacked PRs:** Some of my features depended on other features that were not merged yet. Instead of making one large PR, I separated them into smaller stacked PRs with a table explaining their base branches and merge order. I used merge commits rather than squash merging to preserve the commit history and base of dependent branches.

  Some examples were:

  - Lobby system: #1 to #4.
  - Passenger challenges: #28 → #29 and later #45 → #46.

- **Deployment information:** I included information about changes required outside the game code in my PRs, such as the UDP port range for our EC2 deployment in [#4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4) and the asset licence in [#5](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/5).

- **CI before merging:** I implemented [`tests.yml`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/.github/workflows/tests.yml) to run tests on every PR and push to `main`. The workflow cancels older runs when new changes are pushed and caches Godot. This was especially useful since five developers were making changes to the same airport scene.

- **Keeping the repository organized:**

  - I used `.gitattributes` to mark the large glTF asset as binary to avoid unnecessary text diffs.
  - I added a `.gdignore` to the raw assets folder.
  - When moving scripts into feature folders ([931c5af](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/931c5af7b42c91153a8f6c85b2a36cfce0110a8a)), I moved their `.uid` files and updated the `ext_resource` references so the existing functionality would remain the same.

### Development and Iteration

- **Integrating work from other developers:** I merged several of my teammates' PRs into `main` after checking the CI results. These included #22, #23, #25, #26, #27, #31, #41 and #42.

- **Resolving a merge conflict on Hishaan's branch:** When integrating the passenger NPCs, Hishaan's branch had a conflict with `main` in `scenes/levels/airport.tscn`. Both branches had added an `ext_resource` with the same ID 43.

  Instead of accepting one version and removing the other person's changes, I merged `main` into his branch, assigned a new ID to the boarding script and updated the `Passengers` node to reference it. This allowed both the flight scene changes and passenger NPCs to work together.

  I also fixed a race condition in one of the network tests during this merge ([dc24dc6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dc24dc64d8ba25545e57cea13a8d6e38296e9a19)).

- **A mistake I made with stacked PRs:**

  - My Passenger Rating PR ([#29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29)) was based on `feature/food-water-requests`. I merged #29 into that branch after it had already been merged into `main` through #28. Because of this the Passenger Rating changes never reached `main`.
  - Hishaan later brought those changes into `main` through [#31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31).
  - I already had the merge order documented, so the mistake was in how I followed it. After this I started checking whether a base branch had already been merged before merging a dependent PR. If it has, the dependent PR needs to be retargeted to `main`.
  - I followed the correct order with #45 and #46. #46 was merged into its base before that branch went into `main`. Both commits, 50ad692 and 92c7f7f, are present on `main`.

### Testing and Evaluation

- **Working across the team:** Other teammates added tests to the same CI pipeline through PRs like #26, #27, #41, #42, #47 and #60. Kushagra also merged my last three PRs (#44–#46).

- **My overall contribution:** I authored 18 merged PRs and 49 out of the 115 non-merge commits on `main`, along with integrating changes from other developers.

- **Limitation:** We followed a PR-based workflow but did not have branch protection on `main` or require formal GitHub approvals. For example, #30 and #45 were merged by Kushagra without formal PR reviews.

  If I were to improve this workflow, I would require at least one approving review and a passing Tests check before allowing a PR to be merged.

### Your Contribution

- **Mine:** The branching and PR structure I followed, CI workflow, merges mentioned above, conflict resolution on Hishaan's branch and project folder reorganization.
- **Teammates':** Kushagra merged #44–#46 and Hishaan brought the missing changes from #29 into `main` through #31.
- **AI assistance:** Since there are all 6 people working on this repo, it was harder to follow through all the prs. Thus, I used AI to summarise all the PRS and tell me the work order and what each prs implemeted. I also sometimes used it before merging to test if it was going to break the future prs, so I can fix it later or before merging it. Secodly, I documented all my work by hand written and AI summaries, so that my teammates can understand what my pr does and how they can test them. 

### Supporting Evidence

- [PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45): Example of my PR structure, testing instructions and stack table.
- [Merge dc24dc6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dc24dc64d8ba25545e57cea13a8d6e38296e9a19): Resolving a teammate's merge conflict and fixing a network test.
- [Reorganization 931c5af](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/931c5af7b42c91153a8f6c85b2a36cfce0110a8a): Moving project files into feature folders while preserving references.
- [PR #29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29) and [PR #31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31): The stacked PR mistake and its fix.
- [`tests.yml`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/.github/workflows/tests.yml): Automated testing before integrating changes.

---

## Competency Claim #3: Interaction Loops — Mastered

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Food and water requests, Passenger Rating, passenger escort, turbulence knock-out.

### Claim

I am claiming **Mastered in Interaction Loops** because I designed and implemented several of the passenger challenges that make up the gameplay during a flight.

While designing these challenges I wanted each of them to have a clear problem, an action the player can perform and feedback based on whether they completed it successfully. I also wanted the challenges to affect each other indirectly so players would have to communicate and prioritize tasks rather than just completing independent actions.

During development I also revised the interactions and controls based on problems that came up while testing.

### Technical Approach

- **The food and water loop** ([#28](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/28)):

  1. A seated passenger generates a food or water request shown using a thought cloud. The player has 35 seconds to complete it ([`open_request`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/food_service.gd#L167)). The indicator turns orange halfway through and red near the end. It is also visible through seats so players can notice requests from further away.
  2. The player goes to the food area and picks up the requested item using Q.
  3. The player brings it back and serves it using E. Bringing the wrong item gives feedback such as "They want water, not food".
  4. Depending on whether the request was completed or expired, the passenger thanks the player or complains and the Passenger Rating is updated ([`_check_timeouts`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/food_service.gd#L197)).

- **Connecting the requests to the Passenger Rating:**

  I wanted players to have an actual reason to complete requests, which is why I connected them to the Passenger Rating using [`PassengerRating.change_for`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_rating.gd#L32-L41).

  - Missing a request reduces the rating by 0.5.
  - Completing a request normally increases it by 0.1.
  - Completing a request with at least half the time remaining increases it by 0.2.

  The penalty is intentionally larger than the reward. It takes 5 normal requests or 3 fast requests to fully recover from one missed request. This encourages players to complete requests early instead of trying to recover the rating later.

  I also limited active requests to 3 so there would not be too many indicators in the cabin at once.

  Kushagra's payout system uses cargo value × rating / 5 to calculate the final payout. This connects the players' actions throughout the flight to their final reward.

- **The passenger escort loop** ([#45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45)):

  - A passenger starts wandering around the aisle with a red "!" above them and continuously reduces the plane's Integrity.
  - A player approaches the passenger and holds the left mouse button to lead them back to their row.
  - Each player can only escort one passenger at a time. Escorting also occupies the player's hands so they cannot carry cargo, food or use the toolkit at the same time.

  This forces players to either stop their current task or ask someone else to handle the passenger.

- **The turbulence loop** ([#46](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/46)):

  - During turbulence passengers can get knocked out of their seats ([`knock_out`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_escort.gd#L213)).
  - Unlike regular wandering passengers, these passengers reduce the Passenger Rating instead of Integrity.
  - The crew first needs to get the plane out of turbulence using the cockpit and then escort passengers back to their seats.

I designed the challenges this way so players have multiple things to worry about during a flight. Since some challenges affect Integrity and others affect the Passenger Rating, players have to divide tasks between themselves and decide which problem is more important at that moment.

### Development and Iteration

- **Changing the pick up interaction to Q:** Initially the pick-up function used E to pick up food and water. However, the counters were near the front doors which also used E, so players could accidentally interact with the wrong thing.

  I changed the pick-up interaction to Q ([9b51f5f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9b51f5f6326172e6275c3c99eec3e2254766efa7)) and updated the interactor to display the nearest E and Q interactions on separate lines.

- **Using hold-left-click for escorting passengers:** I chose the left mouse button because E was already used for serving passengers. Holding down the mouse button also felt more natural since the player is supposed to be holding onto the passenger and guiding them.

  There were two edge cases I had to handle:

  - Clicking to capture the mouse again after closing the Esc menu should not accidentally start an escort ([`_mouse_was_in_game`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/interaction/interactor.gd#L25)).
  - If the player switches out of the game window while holding the mouse button, the passenger needs to be released instead of getting stuck following them.

- **Reusing the escort interaction for turbulence:** I built #46 on top of the passenger escort system from #45 instead of introducing a completely different interaction. Players already know how to guide passengers, so it made more sense to reuse the same action in another situation.

### Testing and Evaluation

- **Automated testing:** I added scene tests for the passenger challenges and network tests to check whether the gameplay state was properly synced between players.

  - [`test_food_service.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_food_service.gd) and [`test_food_net.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/net/test_food_net.gd)
  - [`test_passenger_rating.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_passenger_rating.gd)
  - [`test_passenger_escort.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_passenger_escort.gd) and [`test_escort_net.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/net/test_escort_net.gd)
  - [`test_turbulence.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_turbulence.gd)

  I also tested edge cases like players joining late and receiving active requests, players disconnecting during an escort and the server not receiving the release input.

- **Limitation with balancing the challenges:** The 35 second timer, rating changes of -0.5, +0.1 and +0.2 and different drain rates were based on our team's own play sessions. We still need feedback from outside playtesters to know whether these values are balanced for new players. The full-crew playtest is still open ([#50](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/issues/50)).

- **Limitation with the fast-fix bonus:** The escort system emits the same `fixed(ids, seconds)` signal as other challenges, but it is not included in the payout system's `fixables` list. So players do not receive a fast-fix bonus for quickly escorting passengers yet.

### Contribution

- **Mine:** I designed and implemented the food and water requests, galley interactions, Passenger Rating, passenger escort and knock-out behaviour during turbulence. I also wrote their tests and revised the interaction controls.
- **Teammates':** Hishaan implemented the passenger NPCs and challenge director which controls when my challenges start. Kushagra implemented the results screen and payout system which uses the Passenger Rating.
- **AI assistance:** I used AI to help me plan loops and sytems. I first described my idea of how I want the loop to look like and then I aksed AI to figure out things that can break and things that can ruin the game exoerience. It gave me useful insights on what further things I can add to my loops to make the player's experience better. For Coding, I wrote classes for for all the systems and used AI assistance to code the loop from it. I designed a proper layout with file structures, classes, functions headers and what I want them to and the logic. I then used ai assitacne to code it. Lastly, since it is a big repo it was hard to keep track of all the things I did, so I used AI to summarise my work before I wrote the claims. 

### Supporting Evidence

- [PR #28](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/28), [PR #29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29), [PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45), [PR #46](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/46): Passenger interaction systems and their testing instructions.
- [`passenger_rating.gd` L32–41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_rating.gd#L32-L41): Rewards and penalties affecting the Passenger Rating.
- [Commit 9b51f5f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9b51f5f6326172e6275c3c99eec3e2254766efa7): Revising the interaction controls after testing.

---

## Competency Claim #4: Code Standards and Review — Developed

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Gameplay and network scripts, project structure.

### Claim

I am claiming **Developed in Code Standards and Review** because I maintained a consistent coding style across the gameplay and networking systems I worked on, following the documentation and organization practices from our previous course exercises.

Since our game is multiplayer, I paid particular attention to documenting which functions should only be called by the server and which parts of the game state are server owned. I also reorganized the project files to make the codebase easier for our team to work with.

### Technical Approach

I followed a similar coding style to what we used in our previous assignments. One example is [`passenger_rating.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_rating.gd).

- I used `##` comments at the beginning of scripts to explain what they do and which part of the game uses or claims their script. 
- I separated constants and tracking variables into sections with labels using  comments explaining their purpose.
- I used `##` documentation comments for functions, their parameters and whether they are server only.
- For early returns I used comments like `# Guard case for ...` to explain why the function needs to return.
- I used named constants like `MISS_COST` and `RATING_STEP` instead of hardcoding values inside functions. This makes it easier to adjust balancing values later.

Documenting server-only functions was especially important because another teammate might otherwise call a function from the client which should only change state on the server.

### Development and Iteration

- **Reorganizing the project files:** As we added more features, I reorganized the project into the feature-folder structure we used in the course ([931c5af](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/931c5af7b42c91153a8f6c85b2a36cfce0110a8a)).

  Moving files around in Godot can break scene and script references, so I moved the `.uid` files along with their scripts. I also updated references in `project.godot`, the `ext_resource` references and constants containing scene paths.

- **Fixing an outdated file reference:** After reorganizing the project, I found an outdated reference to `JohnDavisRig` which produced errors whenever the game launched. I updated it in [cec11f3](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/cec11f3244b4e48288a25ec47986afb7bf833854).

- **Making my PRs easier to review:** I included a breakdown of changes made in each commit and instructions on how to test the feature. This allowed my teammates to understand my implementation without going through every line of the diff first.

### Testing and Evaluation

- **Checking the project reorganization:** After reorganising, I ran the systems again to test if it was working, this caused some hidden issues, which I had to later fix in tests pr. Thus, the reorganistaion was tested during the next phase of the development, but it helpe keep the repo organised and files structured. 
- **Consistency across different systems:** The Passenger Rating and passenger escort scripts follow a similar structure even though they have different responsibilities. Both document server-owned state along ewith using named constants and also separating responsibilities into functions. This makes them easier to understand and integrate with other systems.


### Your Contribution

- **Mine:** I implemented the code in the cited files and commits. I also followed the documentation structure and reorganized the project folders and fixed outdated references. I also wrote detailed PR descriptions to make my changes easier to review.
- **AI assistance:** I used AI to understand the code Standards and help me implement it. I also used it to ask summaries for my teammates prs to better understand it before reviewing. 
- **other assistance:** I used the assignment structures in this repo too to make it more consistent with the class. 

### Supporting Evidence

- [`passenger_rating.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_rating.gd): An example of my coding and documentation style.
- [`passenger_escort.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_escort.gd): Following the same standards in a larger multiplayer script.
- [Reorganization 931c5af](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/931c5af7b42c91153a8f6c85b2a36cfce0110a8a): Reorganizing project folders while preserving references.
- [Commit cec11f3](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/cec11f3244b4e48288a25ec47986afb7bf833854): Fixing the outdated asset reference.
- [PR #44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44): An example of how I documented changes for other developers to review.
