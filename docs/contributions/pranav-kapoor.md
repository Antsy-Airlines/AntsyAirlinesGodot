# Pranav Kapoor — Contributions

GitHub: [@PranavKapoor123](https://github.com/PranavKapoor123)

[← Back to README](../../README.md)

## Main Role

**Level & World Designer.** My primary responsibility was preparing and evaluating the airport-to-airplane space from the player's perspective. I worked on an early walkable graybox of the airport and cabin, including the cargo staging area, rear airplane entry, passenger aisle, cockpit, galley and provisional spawn/interaction markers. The graybox was an isolated design prototype, not the production airport map. I also directed additional visual orientation work in the lobby and cargo area through a separate polish branch.

**Evidence:** [Graybox branch](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox), [level-design notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/README.md), [visual staging cues in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30).

## Sub-Role

**Gameplay Testing.** I evaluated traversal and the player-facing loading/takeoff presentation, observed gameplay prompts that remained visible over cinematics, and ran targeted game-loop and regression tests on a dedicated working branch. I treated passing automated checks as evidence for specific behavior, not as proof of untested network transitions or frame-rate stability.

**Evidence:** [Archived level QA checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/TEST_CHECKLIST.md), [game-loop test](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd), [PR #30 CI](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990).

## Contributions outside of roles

I contributed to the reusable cinematic system in [merged PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) and the server-phase game-loop and landing/crash cinematic work in [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30). These features extended beyond the originally assigned level-design role. I also reviewed how cutscene camera ownership, HUD visibility, and end-of-flight transitions interact with the rest of the game.

## Joint contributions

The flight and cargo systems, airplane model, networked rooms, passenger tasks and payout logic were developed by other members of the team. My cinematic and game-loop work depended on those interfaces. In particular, the live cutscene camera follows the existing takeoff state rather than moving the network-owned airplane, and the eventual ending flow must coordinate my separate game-loop branch with the results system implemented in [PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43). My role was to specify, inspect and test my changes against those shared systems, not to claim their original implementation as mine.

## Competency Claim #1: Versioning and Team Development — Mastered

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Cutscene Director, gameplay phase management, lobby integration, Git branches/worktree and PR review.

### Claim

I am claiming **Mastered in Versioning and Team Development** for coordinating my cutscene and game-loop contributions around existing multiplayer systems, using isolated reviewable changes, and identifying a significant cross-branch integration risk before presenting the work as complete. The project involved several teammates modifying the same airport, lobby and gameplay states; keeping my changes separate from unrelated work was necessary to avoid destabilizing `main`.

### Technical Approach

I split the work into two independent units. [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) contains the reusable cutscene components and live loading/takeoff presentation. The follow-on [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) contains the game-loop manager, lobby integration, landing/crash presentation, HUD changes and environmental guidance. I used a dedicated Git worktree for game-loop changes and checked the file scope before staging so that unrelated Godot-generated files were not committed by accident.

The alternative would have been to change the shared lobby and airplane scenes together with the cinematics in one large patch. I kept the camera work separate because a cinematic should take control of a player's **local view**, not overwrite the state of the networked airplane or break other players' controls. Distinct PRs gave the team smaller changes to review and allowed the completed cutscene work to be merged without requiring an immediate acceptance of the more invasive round-reset code.

### Development and Iteration

The first cutscene work was developed and merged independently as [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23). I then worked in [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) to tie landing and Game Over camera presentations to explicit round phases and keep a room alive for a subsequent airport round.

The team subsequently merged the separate payout and results design in [PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43). Comparing the behaviors exposed a real dependency: my branch automatically resets the airport after an ending, while the team's `FlightResults` displays a payout and sends players back to the lobby after ready-up. Both cannot independently control the same flight ending. I kept this dependency visible as a coordination issue rather than assuming that two green PRs would automatically work together. PR #30 has not been described as merged or fully integrated.

### Testing and Evaluation

The dedicated local validation run reported **3/3 game-loop tests, 19/19 cargo tests and 14/14 takeoff tests passing**, with no failures or orphan nodes and an overall exit code of zero. The [PR #30 GitHub Actions run](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) also passed. This confirms that the tested branch retained the selected behavior under automated tests. It does not establish that the latest merged payout code and my game-loop branch complete a synchronized two-client success/crash/replay session. The latter was still unverified in the recorded evidence.

### Your Contribution

I defined the feature boundaries, requested and reviewed scoped changes, installed the patches, ran the tests in Windows, checked the changed-file scope and assessed the integration dependency with the team's code. I used an AI assistant to produce substantial cutscene/game-loop scripts, installation helpers, tests and documentation drafts. My independent contribution was the scope definition, integration decisions, execution and interpretation of tests, and follow-up review; I am not claiming to have handwritten all of the generated GDScript. The underlying networking, cargo, takeoff and results systems were created by teammates.

### Supporting Evidence

- [Merged PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) — separate cinematic deliverable accepted into `main`.
- [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) — scoped game-loop, presentation and polish implementation, with test summary and open integration status.
- [`game_loop_manager.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/gameplay/game_loop_manager.gd) — phase and round-state management.
- [Game-loop design and QA notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/docs/game_loop) — branch scope, intended behavior and testing boundaries.
- [Merged payout/results PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43) — the competing end-of-flight implementation that requires coordination.
- [Passing GitHub Actions checks](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) — automated verification of the PR #30 branch.

## Competency Claim #2: Design Context — Developed

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Airport and airplane graybox, cargo staging, walkable cabin, player movement/collision, visual orientation.

### Claim

I am claiming **Developed in Design Context** for applying the needs of a cooperative, time-pressured game to the spatial design of the airport and aircraft. Antsy Airlines is not a detailed flight simulator: the play space must tell several players where work is located and allow them to move between cargo, passenger and cockpit tasks. I treated walkability, field of view and readable routes as gameplay constraints rather than purely visual layout questions.

### Technical Approach

I prepared a separate [airport and airplane graybox](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox) containing a cargo staging area, rear plane entrance, passenger seats, aisle, galley, cockpit and placeholder spawn/interaction markers. The [scene notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/README.md) document provisional dimensions, including a roughly **1.8-meter aisle**, and identify the difference between a visible marker and a fully implemented cargo interaction.

I chose an isolated walk-through scene over immediately replacing the team's production lobby or airplane. The prototype let me examine movement and collision with the existing player scene before networked cargo and the final aircraft model had been integrated. Later, in [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30), I directed additional **local-only** lobby and cargo-area visual cues. These were designed not to introduce networked collision or change the rules for carrying cargo.

### Development and Iteration

The graybox began as a self-contained airport-to-cabin route with static placeholder crates and area markers. At that stage, the objective was to expose spatial issues such as blocked access, confusing entry points and narrow walkways. As the team's real airplane and cargo systems advanced, the graybox was retained as an early design artifact rather than presented as the source of the production environment. The follow-on visual treatment focused on identifying the waiting area and the cargo destination without replacing the team-authored map.

The archived checklist distinguishes traversal checks from those requiring multiplayer or the final cargo code. That separation was important: a graybox marker did not mean a finished loading mechanic, and navigating the prototype alone did not prove the final plane would accommodate two active players in the same aisle.

### Testing and Evaluation

I opened the local walk-through preview and confirmed that a player could get into the airplane. That is the observed traversal result I can support. The archived [level testing checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/TEST_CHECKLIST.md) still has other cases marked untested; I do not count them as passes. My Developed claim rests on identifying and applying real design constraints to a different practical problem—the route from the apron into a cooperative game space—while recognizing the difference between an early prototype and final gameplay validation.

### Your Contribution

I provided the level-design requirements and spatial objectives, organized the isolated prototype, and reviewed the local traversal preview. An AI assistant generated parts of the graybox scenes and setup material. The finished airplane model, production airport assets, multiplayer player-spawning and complete cargo interactions are team contributions, not work I claim to have independently produced.

### Supporting Evidence

- [Level graybox branch](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox) — the isolated airport and airplane design artifact.
- [Level-design rationale and scene interfaces](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/README.md) — spatial constraints and limits of the prototype.
- [Walk-through scene](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/scenes/levels/level_walkthrough_preview.tscn) — route used for local traversal inspection.
- [QA checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/TEST_CHECKLIST.md) — planned tests and clearly unverified cases.
- [Loading-area guidance in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) — later, non-colliding visual cues.
- [Initial project plan](../../docs/initial-plan.pdf) — cooperative flight and role context.

## Competency Claim #3: Interaction Design — Mastered

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Cutscene Director, loading introduction, live takeoff camera, HUD visibility, cargo-direction cues.

### Claim

I am claiming **Mastered in Interaction Design** for diagnosing a player-facing communication problem in the loading and takeoff sequence and directing a revised presentation that separates cinematic guidance from active gameplay interaction. The problem was not simply that the scene needed a better-looking camera. Players needed to understand the loading objective, and interaction HUD elements were competing with the camera and captions during a period when normal controls were temporarily unavailable.

### Technical Approach

The merged [Cutscene Director](../../scripts/cutscenes/cutscene_director.gd) uses sequential camera shots, motion callbacks, fades and captions. It saves the previous active camera and mouse mode, then restores them after playback. The takeoff runtime follows the team's real departure clock instead of moving a second, independently simulated plane. This keeps the visual sequence local to the player and does not change shared airplane physics.

I considered the difference between placing more instructions directly on the gameplay HUD and using separate **cinematic** and **interactive** phases. The revised [cutscene runtime in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/cutscenes/cutscene_runtime.gd) reacts to cinematic start/finish events to hide and restore gameplay overlays. The [cargo guidance scene](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) adds visible directional treatment without making new gameplay obstacles. The intended result is to introduce the task through camera movement and captions, then return interaction prompts only when the player can act.

### Development and Iteration

The first step was the reusable director and a live loading/takeoff presentation in [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23). During local inspection, I noticed that cargo counters and **"Press E"** prompts could remain over the cutscene, and that the waiting/loading spaces lacked enough orientation cues. I requested a focused correction on the separate game-loop/polish branch. The iteration added HUD suppression/restoration tied to the director's events and local decoration around the lobby and cargo staging zone, while leaving the team-authored cargo interactions unchanged.

I also distinguished cinematic landing/crash visualization from the game-state decision that causes a landing or crash. A camera animation should give feedback about an outcome; it should not become a second controller of the shared networked airplane.

### Testing and Evaluation

The observed starting problem was HUD clutter over the loading/takeoff presentation. I used that observation to justify moving from always-visible prompts toward event-driven visibility and task-oriented scene cues. The branch passed targeted game-loop/cargo/takeoff automated tests, supporting the absence of the tested regressions. These tests do not directly measure player comprehension. A complete, recorded two-client before/after presentation and camera-restoration test was not part of the evidence available when this claim was prepared; it is not presented as passed.

### Your Contribution

I reviewed the live cinematic, identified the prompt overlap and weak spatial guidance, set the revision constraints, requested targeted UI/camera and environment adjustments, installed changes, and carried out preliminary testing. AI assistance generated substantial implementation code for cutscene/HUD handling and decorative scene nodes. I am claiming my diagnosis, design choices and verification work, not independent authorship of every generated GDScript function. The multiplayer plane and cargo systems belong to the team members who implemented them.

### Supporting Evidence

- [Merged cutscene PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) — the initial reusable cinematic and live takeoff presentation.
- [`cutscene_director.gd`](../../scripts/cutscenes/cutscene_director.gd) — camera shots, fade and restoration logic.
- [HUD and local-camera revision](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/cutscenes/cutscene_runtime.gd) — event-driven gameplay UI changes.
- [Cargo-area signs and staging accents](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) — visual orientation cues.
- [Lobby presentation](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/lobby_environment.gd) — local-only environment polish.
- [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) — iterative changes following the observed UI problem.

## Competency Claim #4: Evaluation and Iteration — Mastered

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Cutscene and game-loop validation, regression tests, level walk-through, integration/QA notes.

### Claim

I am claiming **Mastered in Evaluation and Iteration** for using observed gameplay problems to guide successive revisions and applying repeatable tests to decide what the changes actually established. I did not assume that a successful installer, a visually convincing preview or a green CI badge meant the complete multiplayer round had been verified.

### Technical Approach

I separated the work into successive, inspectable stages: the initial cutscene implementation, the game-loop branch, a landing-cinematic change, and a HUD/environment polish revision. This made it easier to connect a reported problem to a specific modification. I used the existing GdUnit4 framework for targeted verification, including a [small game-loop unit suite](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) checking the initial phase, phase labels and signal behavior, followed by cargo and takeoff regression tests to check adjacent game systems.

For a networked game, the result must be assessed at more than one level. A phase-state unit test can catch duplicate signals, and a cargo regression suite can catch a broken shared scene, but neither proves that two players remain synchronized through an entire flight. I treated automated behavior and manual gameplay experience as distinct kinds of evidence.

### Development and Iteration

I first inspected the loading intro and departure presentation and observed the HUD overlap and weak orientation discussed in Claim #3. I also saw that visual landing/crash previews existed separately from the live game phases. The follow-on patches added the explicit game-loop, connected local cinematics to phase events, and revised HUD visibility and decorative guidance. The [game-loop QA documentation](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/docs/game_loop) recorded the intended checks and boundaries of the changes.

The team's later results/payout merge exposed another integration problem: the branch's round-reset behavior differs from the merged results system's return-to-lobby behavior. I did not silently count one system's passing tests as validation of the two combined systems. That distinction informed my evaluation of what was ready to merge and what still needed coordination.

### Testing and Evaluation

In a recorded local Windows validation run, I obtained:

| Test suite | Observed result | What it establishes |
| --- | --- | --- |
| [`test_game_loop_manager.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) | **3/3 passed** | Initial state, readable phase names, and nonduplicate phase-change events |
| [`test_cargo.gd`](../../test/scene/test_cargo.gd) | **19/19 passed** | Cargo scene regression checks on the tested branch |
| [`test_takeoff.gd`](../../test/scene/test_takeoff.gd) | **14/14 passed** | Takeoff scene regression checks on the tested branch |
| **Total** | **36/36 passed, zero failures, zero orphan nodes, exit code 0** | The scoped local test run; not proof of end-to-end multiplayer behavior |

The [PR #30 GitHub Actions workflow](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) also passed. I distinguished these results from cases not yet demonstrated: two-client landing and crash synchronization, correct camera restoration through every end-of-flight outcome, and integration with the results/payout and ready-up flow. This claim is about using a **diagnosis → revision → repeatable check → qualified conclusion** process. Claim #3 is about the underlying interaction-design decisions.

### Your Contribution

I identified and reported the player-facing issues, directed the iteration scope, installed the changes, ran the Windows tests, inspected the results and identified the limits of their coverage. AI assistance generated portions of the scripts, test scaffolding, patch installers and QA instructions. Existing cargo and takeoff regression suites were authored as team work; I used them as tests but do not claim to have created all their code.

### Supporting Evidence

- [Game-loop unit tests](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) — focused automated behavior checks.
- [Cargo regression suite](../../test/scene/test_cargo.gd) — adjacent system checked for regressions.
- [Takeoff regression suite](../../test/scene/test_takeoff.gd) — adjacent flight system checked for regressions.
- [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) — documented implementation/test record and linked changes.
- [PR #30 CI](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) — passing automated workflow.
- [QA checklist and implementation notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/docs/game_loop) — explicit manual checks and development boundaries.
- [Merged results PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43) — system with which the game-loop work still needs to coordinate.
