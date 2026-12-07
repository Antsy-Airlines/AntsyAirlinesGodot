# Antsy Airlines

**ECS 179: Gameplay Programming — Fall 2026, UC Davis**  
**Engine:** Godot 4.7.2  
**Genre:** Cooperative multiplayer / time-management / flight-crew simulation  
**Players:** Designed for 2–4

## Summary

*Your crew has one job: get the plane there in one piece.*

Antsy Airlines is a cooperative multiplayer game in which a small flight crew works together to move cargo, prepare an aircraft, and keep passengers safe and satisfied during a flight. Players begin at an airport, carry crates into the plane, take off, and respond to increasingly frequent in-flight problems. Food and water requests affect the passenger rating, while unresolved emergencies—including a damaged electrical box, an open emergency door, and turbulence—put the flight at risk. Success depends on dividing work, communicating, and deciding which problems need attention first. The flight ends in a landing or crash, with crew performance reflected in the results and payout system.

## Project Resources

| Resource | Location |
| --- | --- |
| Source repository | [Antsy-Airlines/AntsyAirlinesGodot](https://github.com/Antsy-Airlines/AntsyAirlinesGodot) |
| Web-playable version (itch.io) | **[TO BE FILLED BY TEAM: public URL and instructions for starting multiplayer in a browser]** |
| Gameplay trailer | **[TO BE FILLED BY TEAM: trailer link and confirmation that the source video file was submitted to the course `Trailers` location]** |
| Press kit | **[TO BE FILLED BY TEAM: public press-kit URL]** |
| Project proposal / initial plan | [Initial plan](docs/initial-plan.pdf) |
| Progress reports | **[TO BE FILLED BY TEAM: links to submitted progress reports]** |
| Festival slides | [FestivalSlideshow2026](https://docs.google.com/presentation/d/18DdqWpRDYOYHGNDdb1UIt9uS6s0xNsXP4nWcZs8rlfA/edit) — **[TO BE FILLED BY TEAM: link to Antsy Airlines' 1–2 slides]** |
| Course project-group listing | **[TO BE FILLED BY TEAM: verify that the repository, initial plan, and progress reports are linked]** |

## Gameplay Explanation

### Starting a game

Open the game and enter a username. One player selects **Create Lobby** and shares the room code; the other players use the code to join. The host then starts the game. The intended experience is a two- to four-person crew because some cargo and emergency tasks require more than one person.

### Controls

| Action | Control |
| --- | --- |
| Move / look around | W, A, S, D / mouse |
| Sprint while hands are free | Shift |
| Jump or leave a seat | Space |
| Interact with crates, doors, seats, passengers, the galley, and the cockpit | E, according to the on-screen prompt (look at what you want: a marker floats over what E will use) |
| Switch camera view | V |
| Lobby / pause menu | Esc |
| Escort an out-of-seat passenger | Hold E near the passenger, where the escort feature is available (see [PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45)) |

### How a round works

1. **Form a crew.** Create or join a code-based lobby, then have the host start the flight.
2. **Load cargo.** Move crates from the airport staging area into the aircraft. The cargo set includes six regular crates and two heavy crates that require two players. The loading timer starts at four minutes; takeoff can proceed with whatever cargo has been loaded when the timer expires. Cargo contributes to the final payout.
3. **Take off.** Use the cockpit controls to depart. The camera presentation introduces the cargo objective and the aircraft's departure before the normal in-flight view resumes.
4. **Respond to passengers.** Take food or water from the galley with **E** and deliver the requested item with **E**. Missed requests lower the passenger rating.
5. **Handle flight emergencies.** Check the Integrity meter. Repair electrical failures using the toolkit, close an emergency door with two players, and use the cockpit altitude control when turbulence occurs. The challenge director schedules problems more often as the flight continues.
6. **Finish the flight.** The flight lands after ten minutes, or crashes if Integrity reaches 0. At that moment the payout is locked in and no new problems start. Everyone watches a landing or crash cinematic, then the results screen shows cargo value, passenger-rating effects, bonuses for fast repairs, and deductions for damage. A crash has no payout. The **Back to Lobby** ready-up returns the crew to the waiting room, where the host can start the next round.

### Recommended crew strategy

Split up before the loading countdown begins. Use two players for heavy crates and the two-person emergency door, and leave another player available for food or water requests. During the flight, respond to Integrity-draining problems quickly; a good passenger rating cannot compensate for a crash. Watch the HUD and communicate when leaving the galley, the toolkit, or the cockpit to someone else.

### Running the Godot project locally

Open `project.godot` in **Godot 4.7.2** and allow the assets to import. The main menu scene is `res://scenes/ui/title_screen.tscn`. From the repository root, launch the front-desk server:

```bat
godot --headless --path . -- --server
```

Launch two clients in separate windows:

```bat
godot --path .
```

Create a room in one client, join with its code in the other, and start from the host. If `godot` is not available on the command line, use the full path to the Godot executable. The local front desk uses UDP port `42069` and allocates room ports. A remote or browser-based multiplayer build requires compatible hosting and networking; the repository's current export presets do not establish a working Web build by themselves.

# External Code, Ideas, and Structure

This section identifies software, assets, outside guidance, and assisted work used in the project. The listed dependencies and author credits must remain separate from original team contributions.

| External source or tool | How it was used | Source / license information |
| --- | --- | --- |
| **Godot Engine 4.7.2** | Game engine, 3D scenes, scripting, animation, input, networking, camera and UI systems | [Godot](https://godotengine.org/) — MIT license |
| **GdUnit4** | Automated Godot unit, scene and network test suites in `test/` | [GdUnit4](https://github.com/MikeSchulze/gdUnit4) — check the dependency's included license and version |
| **Airport and airplane/environment assets** | External airport, environment and aircraft resources used in gameplay scenes; the repo's [airport PR #5](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/5) refers to an *Airport Pack Total* asset | **[TO BE FILLED BY TEAM: each asset's creator, exact asset name, original URL, license and affected scene/folder]** |
| **Additional models, textures, audio, fonts and effects** | External media where applicable | **[TO BE FILLED BY TEAM: per-asset author, source URL, license/permission and location in repository; list 'none' if a category was not used]** |
| **Tutorials, reference implementations and technical guidance** | External conceptual or implementation references used by any team member | **[TO BE FILLED BY TEAM: source links and an explanation of what was adapted; state 'none' when applicable]** |
| **Generative AI assistance** | Assisted portions of scene/script generation, installation helpers, test scaffolding and documentation drafts  | Disclosed specifically under each of  competency claims. **-** |

Game-specific design ideas, architecture, and existing team code must not be represented as independently implemented by a member who only integrated, reviewed, or tested them. The individual sections below distinguish those contributions.

# Team Member Contributions

## Pranav Kapoor — GitHub: [@PranavKapoor123](https://github.com/PranavKapoor123)

### Main Role

**Level & World Designer.** My primary responsibility was preparing and evaluating the airport-to-airplane space from the player's perspective. I worked on an early walkable graybox of the airport and cabin, including the cargo staging area, rear airplane entry, passenger aisle, cockpit, galley and provisional spawn/interaction markers. The graybox was an isolated design prototype, not the production airport map. I also directed additional visual orientation work in the lobby and cargo area through a separate polish branch.

**Evidence:** [Graybox branch](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox), [level-design notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/README.md), [visual staging cues in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30).

### Sub-Role

**Gameplay Testing.** I evaluated traversal and the player-facing loading/takeoff presentation, observed gameplay prompts that remained visible over cinematics, and ran targeted game-loop and regression tests on a dedicated working branch. I treated passing automated checks as evidence for specific behavior, not as proof of untested network transitions or frame-rate stability.

**Evidence:** [Archived level QA checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/TEST_CHECKLIST.md), [game-loop test](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd), [PR #30 CI](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990).

### Contributions outside of roles

I contributed to the reusable cinematic system in [merged PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) and the server-phase game-loop and landing/crash cinematic work in [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30). These features extended beyond the originally assigned level-design role. I also reviewed how cutscene camera ownership, HUD visibility, and end-of-flight transitions interact with the rest of the game.

### Joint contributions

The flight and cargo systems, airplane model, networked rooms, passenger tasks and payout logic were developed by other members of the team. My cinematic and game-loop work depended on those interfaces. In particular, the live cutscene camera follows the existing takeoff state rather than moving the network-owned airplane, and the eventual ending flow must coordinate my separate game-loop branch with the results system implemented in [PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43). My role was to specify, inspect and test my changes against those shared systems, not to claim their original implementation as mine.

### Competency Claim #1: Versioning and Team Development — Mastered

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Cutscene Director, gameplay phase management, lobby integration, Git branches/worktree and PR review.

#### Claim

I am claiming **Mastered in Versioning and Team Development** for coordinating my cutscene and game-loop contributions around existing multiplayer systems, using isolated reviewable changes, and identifying a significant cross-branch integration risk before presenting the work as complete. The project involved several teammates modifying the same airport, lobby and gameplay states; keeping my changes separate from unrelated work was necessary to avoid destabilizing `main`.

#### Technical Approach

I split the work into two independent units. [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) contains the reusable cutscene components and live loading/takeoff presentation. The follow-on [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) contains the game-loop manager, lobby integration, landing/crash presentation, HUD changes and environmental guidance. I used a dedicated Git worktree for game-loop changes and checked the file scope before staging so that unrelated Godot-generated files were not committed by accident.

The alternative would have been to change the shared lobby and airplane scenes together with the cinematics in one large patch. I kept the camera work separate because a cinematic should take control of a player's **local view**, not overwrite the state of the networked airplane or break other players' controls. Distinct PRs gave the team smaller changes to review and allowed the completed cutscene work to be merged without requiring an immediate acceptance of the more invasive round-reset code.

#### Development and Iteration

The first cutscene work was developed and merged independently as [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23). I then worked in [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) to tie landing and Game Over camera presentations to explicit round phases and keep a room alive for a subsequent airport round.

The team subsequently merged the separate payout and results design in [PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43). Comparing the behaviors exposed a real dependency: my branch automatically resets the airport after an ending, while the team's `FlightResults` displays a payout and sends players back to the lobby after ready-up. Both cannot independently control the same flight ending. I kept this dependency visible as a coordination issue rather than assuming that two green PRs would automatically work together. PR #30 has not been described as merged or fully integrated.

#### Testing and Evaluation

The dedicated local validation run reported **3/3 game-loop tests, 19/19 cargo tests and 14/14 takeoff tests passing**, with no failures or orphan nodes and an overall exit code of zero. The [PR #30 GitHub Actions run](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) also passed. This confirms that the tested branch retained the selected behavior under automated tests. It does not establish that the latest merged payout code and my game-loop branch complete a synchronized two-client success/crash/replay session. The latter was still unverified in the recorded evidence.

#### Your Contribution

I defined the feature boundaries, requested and reviewed scoped changes, installed the patches, ran the tests in Windows, checked the changed-file scope and assessed the integration dependency with the team's code. I used an AI assistant to produce substantial cutscene/game-loop scripts, installation helpers, tests and documentation drafts. My independent contribution was the scope definition, integration decisions, execution and interpretation of tests, and follow-up review; I am not claiming to have handwritten all of the generated GDScript. The underlying networking, cargo, takeoff and results systems were created by teammates.

#### Supporting Evidence

- [Merged PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) — separate cinematic deliverable accepted into `main`.
- [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) — scoped game-loop, presentation and polish implementation, with test summary and open integration status.
- [`game_loop_manager.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/gameplay/game_loop_manager.gd) — phase and round-state management.
- [Game-loop design and QA notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/docs/game_loop) — branch scope, intended behavior and testing boundaries.
- [Merged payout/results PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43) — the competing end-of-flight implementation that requires coordination.
- [Passing GitHub Actions checks](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) — automated verification of the PR #30 branch.

### Competency Claim #2: Design Context — Developed

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Airport and airplane graybox, cargo staging, walkable cabin, player movement/collision, visual orientation.

#### Claim

I am claiming **Developed in Design Context** for applying the needs of a cooperative, time-pressured game to the spatial design of the airport and aircraft. Antsy Airlines is not a detailed flight simulator: the play space must tell several players where work is located and allow them to move between cargo, passenger and cockpit tasks. I treated walkability, field of view and readable routes as gameplay constraints rather than purely visual layout questions.

#### Technical Approach

I prepared a separate [airport and airplane graybox](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox) containing a cargo staging area, rear plane entrance, passenger seats, aisle, galley, cockpit and placeholder spawn/interaction markers. The [scene notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/README.md) document provisional dimensions, including a roughly **1.8-meter aisle**, and identify the difference between a visible marker and a fully implemented cargo interaction.

I chose an isolated walk-through scene over immediately replacing the team's production lobby or airplane. The prototype let me examine movement and collision with the existing player scene before networked cargo and the final aircraft model had been integrated. Later, in [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30), I directed additional **local-only** lobby and cargo-area visual cues. These were designed not to introduce networked collision or change the rules for carrying cargo.

#### Development and Iteration

The graybox began as a self-contained airport-to-cabin route with static placeholder crates and area markers. At that stage, the objective was to expose spatial issues such as blocked access, confusing entry points and narrow walkways. As the team's real airplane and cargo systems advanced, the graybox was retained as an early design artifact rather than presented as the source of the production environment. The follow-on visual treatment focused on identifying the waiting area and the cargo destination without replacing the team-authored map.

The archived checklist distinguishes traversal checks from those requiring multiplayer or the final cargo code. That separation was important: a graybox marker did not mean a finished loading mechanic, and navigating the prototype alone did not prove the final plane would accommodate two active players in the same aisle.

#### Testing and Evaluation

I opened the local walk-through preview and confirmed that a player could get into the airplane. That is the observed traversal result I can support. The archived [level testing checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/TEST_CHECKLIST.md) still has other cases marked untested; I do not count them as passes. My Developed claim rests on identifying and applying real design constraints to a different practical problem—the route from the apron into a cooperative game space—while recognizing the difference between an early prototype and final gameplay validation.

#### Your Contribution

I provided the level-design requirements and spatial objectives, organized the isolated prototype, and reviewed the local traversal preview. An AI assistant generated parts of the graybox scenes and setup material. The finished airplane model, production airport assets, multiplayer player-spawning and complete cargo interactions are team contributions, not work I claim to have independently produced.

#### Supporting Evidence

- [Level graybox branch](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox) — the isolated airport and airplane design artifact.
- [Level-design rationale and scene interfaces](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/README.md) — spatial constraints and limits of the prototype.
- [Walk-through scene](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/scenes/levels/level_walkthrough_preview.tscn) — route used for local traversal inspection.
- [QA checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/TEST_CHECKLIST.md) — planned tests and clearly unverified cases.
- [Loading-area guidance in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) — later, non-colliding visual cues.
- [Initial project plan](docs/initial-plan.pdf) — cooperative flight and role context.

### Competency Claim #3: Interaction Design — Mastered

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Cutscene Director, loading introduction, live takeoff camera, HUD visibility, cargo-direction cues.

#### Claim

I am claiming **Mastered in Interaction Design** for diagnosing a player-facing communication problem in the loading and takeoff sequence and directing a revised presentation that separates cinematic guidance from active gameplay interaction. The problem was not simply that the scene needed a better-looking camera. Players needed to understand the loading objective, and interaction HUD elements were competing with the camera and captions during a period when normal controls were temporarily unavailable.

#### Technical Approach

The merged [Cutscene Director](scripts/cutscenes/cutscene_director.gd) uses sequential camera shots, motion callbacks, fades and captions. It saves the previous active camera and mouse mode, then restores them after playback. The takeoff runtime follows the team's real departure clock instead of moving a second, independently simulated plane. This keeps the visual sequence local to the player and does not change shared airplane physics.

I considered the difference between placing more instructions directly on the gameplay HUD and using separate **cinematic** and **interactive** phases. The revised [cutscene runtime in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/cutscenes/cutscene_runtime.gd) reacts to cinematic start/finish events to hide and restore gameplay overlays. The [cargo guidance scene](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) adds visible directional treatment without making new gameplay obstacles. The intended result is to introduce the task through camera movement and captions, then return interaction prompts only when the player can act.

#### Development and Iteration

The first step was the reusable director and a live loading/takeoff presentation in [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23). During local inspection, I noticed that cargo counters and **"Press E"** prompts could remain over the cutscene, and that the waiting/loading spaces lacked enough orientation cues. I requested a focused correction on the separate game-loop/polish branch. The iteration added HUD suppression/restoration tied to the director's events and local decoration around the lobby and cargo staging zone, while leaving the team-authored cargo interactions unchanged.

I also distinguished cinematic landing/crash visualization from the game-state decision that causes a landing or crash. A camera animation should give feedback about an outcome; it should not become a second controller of the shared networked airplane.

#### Testing and Evaluation

The observed starting problem was HUD clutter over the loading/takeoff presentation. I used that observation to justify moving from always-visible prompts toward event-driven visibility and task-oriented scene cues. The branch passed targeted game-loop/cargo/takeoff automated tests, supporting the absence of the tested regressions. These tests do not directly measure player comprehension. A complete, recorded two-client before/after presentation and camera-restoration test was not part of the evidence available when this claim was prepared; it is not presented as passed.

#### Your Contribution

I reviewed the live cinematic, identified the prompt overlap and weak spatial guidance, set the revision constraints, requested targeted UI/camera and environment adjustments, installed changes, and carried out preliminary testing. AI assistance generated substantial implementation code for cutscene/HUD handling and decorative scene nodes. I am claiming my diagnosis, design choices and verification work, not independent authorship of every generated GDScript function. The multiplayer plane and cargo systems belong to the team members who implemented them.

#### Supporting Evidence

- [Merged cutscene PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) — the initial reusable cinematic and live takeoff presentation.
- [`cutscene_director.gd`](scripts/cutscenes/cutscene_director.gd) — camera shots, fade and restoration logic.
- [HUD and local-camera revision](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/cutscenes/cutscene_runtime.gd) — event-driven gameplay UI changes.
- [Cargo-area signs and staging accents](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) — visual orientation cues.
- [Lobby presentation](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/lobby_environment.gd) — local-only environment polish.
- [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) — iterative changes following the observed UI problem.

### Competency Claim #4: Evaluation and Iteration — Mastered

**GitHub Username:** [PranavKapoor123](https://github.com/PranavKapoor123)  
**Relevant Game System(s):** Cutscene and game-loop validation, regression tests, level walk-through, integration/QA notes.

#### Claim

I am claiming **Mastered in Evaluation and Iteration** for using observed gameplay problems to guide successive revisions and applying repeatable tests to decide what the changes actually established. I did not assume that a successful installer, a visually convincing preview or a green CI badge meant the complete multiplayer round had been verified.

#### Technical Approach

I separated the work into successive, inspectable stages: the initial cutscene implementation, the game-loop branch, a landing-cinematic change, and a HUD/environment polish revision. This made it easier to connect a reported problem to a specific modification. I used the existing GdUnit4 framework for targeted verification, including a [small game-loop unit suite](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) checking the initial phase, phase labels and signal behavior, followed by cargo and takeoff regression tests to check adjacent game systems.

For a networked game, the result must be assessed at more than one level. A phase-state unit test can catch duplicate signals, and a cargo regression suite can catch a broken shared scene, but neither proves that two players remain synchronized through an entire flight. I treated automated behavior and manual gameplay experience as distinct kinds of evidence.

#### Development and Iteration

I first inspected the loading intro and departure presentation and observed the HUD overlap and weak orientation discussed in Claim #3. I also saw that visual landing/crash previews existed separately from the live game phases. The follow-on patches added the explicit game-loop, connected local cinematics to phase events, and revised HUD visibility and decorative guidance. The [game-loop QA documentation](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/docs/game_loop) recorded the intended checks and boundaries of the changes.

The team's later results/payout merge exposed another integration problem: the branch's round-reset behavior differs from the merged results system's return-to-lobby behavior. I did not silently count one system's passing tests as validation of the two combined systems. That distinction informed my evaluation of what was ready to merge and what still needed coordination.

#### Testing and Evaluation

In a recorded local Windows validation run, I obtained:

| Test suite | Observed result | What it establishes |
| --- | --- | --- |
| [`test_game_loop_manager.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) | **3/3 passed** | Initial state, readable phase names, and nonduplicate phase-change events |
| [`test_cargo.gd`](test/scene/test_cargo.gd) | **19/19 passed** | Cargo scene regression checks on the tested branch |
| [`test_takeoff.gd`](test/scene/test_takeoff.gd) | **14/14 passed** | Takeoff scene regression checks on the tested branch |
| **Total** | **36/36 passed, zero failures, zero orphan nodes, exit code 0** | The scoped local test run; not proof of end-to-end multiplayer behavior |

The [PR #30 GitHub Actions workflow](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) also passed. I distinguished these results from cases not yet demonstrated: two-client landing and crash synchronization, correct camera restoration through every end-of-flight outcome, and integration with the results/payout and ready-up flow. This claim is about using a **diagnosis → revision → repeatable check → qualified conclusion** process. Claim #3 is about the underlying interaction-design decisions.

#### Your Contribution

I identified and reported the player-facing issues, directed the iteration scope, installed the changes, ran the Windows tests, inspected the results and identified the limits of their coverage. AI assistance generated portions of the scripts, test scaffolding, patch installers and QA instructions. Existing cargo and takeoff regression suites were authored as team work; I used them as tests but do not claim to have created all their code.

#### Supporting Evidence

- [Game-loop unit tests](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) — focused automated behavior checks.
- [Cargo regression suite](test/scene/test_cargo.gd) — adjacent system checked for regressions.
- [Takeoff regression suite](test/scene/test_takeoff.gd) — adjacent flight system checked for regressions.
- [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) — documented implementation/test record and linked changes.
- [PR #30 CI](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) — passing automated workflow.
- [QA checklist and implementation notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/docs/game_loop) — explicit manual checks and development boundaries.
- [Merged results PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43) — system with which the game-loop work still needs to coordinate.

## Kushagra Sehgal — GitHub: [@ks18062006](https://github.com/ks18062006)

### Main Role

**User Interface & Input.** 

### Sub-Role

**Player Onboarding & Tutorial Design.** 

### Claims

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

Assistance: I used an AI assistant for organizing and writing the competency claims.


## Hishaan Rajwani — GitHub: [@hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)

### Main Role

**Gameplay Programming.** **[TO BE FILLED BY HISHAAN: describe actual work completed in this role, technical decisions, implementation links and evaluation.]**

### Sub-Role

**Multiplayer Networking.** **[TO BE FILLED BY HISHAAN: describe contributions to this role, including exact code and tests.]**

### Contributions outside of roles

**[TO BE FILLED BY HISHAAN: identify and explain contributions outside the assigned roles; enter 'None' if there were none.]**

### Joint contributions

**[TO BE FILLED BY HISHAAN: identify genuinely shared work, describe your own part, and name collaborators.]**

**Existing GitHub work to inspect while preparing these sections:** [Passenger NPC system](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/26); [Network tests](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/27); [Integrity and emergency challenges](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41); [Challenge director and loading timer](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42).

### Competency Claim #1: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** **[TO BE FILLED BY HISHAAN]**

#### Claim

**[TO BE FILLED BY HISHAAN: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY HISHAAN: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY HISHAAN: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY HISHAAN: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY HISHAAN: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY HISHAAN: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**

### Competency Claim #2: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** **[TO BE FILLED BY HISHAAN]**

#### Claim

**[TO BE FILLED BY HISHAAN: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY HISHAAN: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY HISHAAN: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY HISHAAN: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY HISHAAN: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY HISHAAN: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**

### Competency Claim #3: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** **[TO BE FILLED BY HISHAAN]**

#### Claim

**[TO BE FILLED BY HISHAAN: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY HISHAAN: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY HISHAAN: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY HISHAAN: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY HISHAAN: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY HISHAAN: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**

### Competency Claim #4: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** **[TO BE FILLED BY HISHAAN]**

#### Claim

**[TO BE FILLED BY HISHAAN: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY HISHAAN: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY HISHAAN: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY HISHAAN: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY HISHAAN: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY HISHAAN: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**

## Ralph Doria — GitHub: [@ralphDoria](https://github.com/ralphDoria)

### Main Role

**Network Programmer.** **[TO BE FILLED BY RALPH: describe actual work completed in this role, technical decisions, implementation links and evaluation.]**

### Sub-Role

**UX Programmer.** **[TO BE FILLED BY RALPH: describe contributions to this role, including exact code and tests.]**

### Contributions outside of roles

**[TO BE FILLED BY RALPH: identify and explain contributions outside the assigned roles; enter 'None' if there were none.]**

### Joint contributions

**[TO BE FILLED BY RALPH: identify genuinely shared work, describe your own part, and name collaborators.]**

**Existing GitHub work to inspect while preparing these sections:** [Plane mesh import](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/13); [Core airplane model/functionality](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/16).

### Competency Claim #1: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** **[TO BE FILLED BY RALPH]**

#### Claim

**[TO BE FILLED BY RALPH: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY RALPH: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY RALPH: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY RALPH: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY RALPH: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY RALPH: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**

### Competency Claim #2: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** **[TO BE FILLED BY RALPH]**

#### Claim

**[TO BE FILLED BY RALPH: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY RALPH: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY RALPH: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY RALPH: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY RALPH: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY RALPH: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**

### Competency Claim #3: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** **[TO BE FILLED BY RALPH]**

#### Claim

**[TO BE FILLED BY RALPH: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY RALPH: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY RALPH: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY RALPH: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY RALPH: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY RALPH: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**

### Competency Claim #4: [TO BE FILLED — Exact Syllabus Competency] — [TO BE FILLED — Unlocked / Developed / Mastered]

**GitHub Username:** [ralphDoria](https://github.com/ralphDoria)  
**Relevant Game System(s):** **[TO BE FILLED BY RALPH]**

#### Claim

**[TO BE FILLED BY RALPH: what competency and level are you claiming, and what specific work demonstrates it? If you are making fewer than four claims, delete unused claim blocks.]**

#### Technical Approach

**[TO BE FILLED BY RALPH: describe the problem, design/technical choices, alternatives and direct code links.]**

#### Development and Iteration

**[TO BE FILLED BY RALPH: describe initial approach, issues, revisions and commits/PRs that show development.]**

#### Testing and Evaluation

**[TO BE FILLED BY RALPH: give real test/playtest evidence, observed results and limitations; do not assume unrun tests passed.]**

#### Your Contribution

**[TO BE FILLED BY RALPH: distinguish personal vs. joint work; disclose substantial code, tutorials, libraries and AI assistance, and what you personally verified or changed.]**

#### Supporting Evidence

**[TO BE FILLED BY RALPH: provide precise links to relevant functions, scenes, test results, commits, PRs, issue discussions or demos, each with a short explanation.]**



## Aseel Lakadia — GitHub: [@aseel332](https://github.com/aseel332)

### Main Role

**Game Systems Designer.** My main role was designing and implementing the different challenges that passengers create during a flight. I also made sure these challenges were handled by the server and properly synced across all players.

- Food and water requests ([#28](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/28))
- Passenger Rating system ([#29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29), merged into `main` through [#31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31))
- Passenger escort system ([#45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45))
- Passengers getting knocked out of their seats during turbulence ([#46](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/46))

Before working on the passenger challenges, I implemented the cargo system which included carrying crates, having two players carry heavier crates together and loading them inside the plane ([#10](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/10), [#11](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/11), [#20](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/20)). I also worked on the plane takeoff and flight loop ([#21](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/21)).

### Sub-Role

**Network & Gameplay Programming.**

- **Front end and lobby:** I worked on the title screen, setting usernames, displaying names above players and creating a lobby system where players could create and join rooms using a code ([#1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/1)–[#4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4)).
- **Server:** I implemented a front desk server which generates lobby codes and starts a separate room server for each lobby.
- **Airport:** I worked on the airport map, allowing the host to start the game and also built the terminal door interactions which took a lot of time.([#5](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/5)–[#9](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/9)).
- **Server logs:** I added separate log files for each room server and more detailed logging to help us understand why rooms were closing ([#44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44)).

### Contributions outside of roles

- **Tests and CI:** I set up automated testing using gdUnit4 and GitHub Actions ([#14](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/14)). I also created a network testing setup which starts actual servers and connects bot players. Our main branch now has 383 tests across 41 files, out of which I wrote 18 files and my teammates added the rest using the same setup.
- **Integration:** I merged a lot of my teammates' PRs into `main` after checking that the tests passed. I also helped resolve the merge conflict on Hishaan's passenger NPC branch.

### Joint contributions

- **The challenge director:** Hishaan implemented the challenge director which decides when challenges start ([#42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42)). I integrated my challenges with it using `can_start()`, `start()` and `active_count()`.
- **The results screen and payout:** Kushagra implemented the results screen and payout system ([#43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43)), which uses my Passenger Rating system to calculate the final payout.
- **Merging my last PRs:** Kushagra merged #44, #45 and #46 and resolved the conflict in `airport.tscn` when merging #45 into `main`.
- **Passenger NPCs:** Hishaan implemented the passenger NPCs which I used for my food and water, escort and turbulence challenges.

---

### Competency Claim #1: Debugging and Testing — Mastered

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Automated test suite and CI, network test harness, front desk and room servers, cargo crates.

#### Claim

I am claiming **Mastered in Debugging and Testing** because I built the automated testing setup for our project and used it throughout development to find and fix bugs. Since our game is multiplayer, just testing individual functions was not enough, so I implemented a way to test the game using actual server processes and bot players.

Using this setup I found bugs in the cargo system, figured out why a test was failing on Linux but not on Windows and improved our server logging to help debug players getting disconnected.

#### Technical Approach

Initially we did not have automated tests, so we had to manually open multiple game windows and play through the interactions. This became more difficult as we added more multiplayer features.

I decided to split testing into three levels:

- **Unit tests:** Test individual parts of the game like username validation, lobby codes, server rules and passenger rating calculations.
- **Scene tests:** Load the actual game scenes and test how different nodes and gameplay systems interact with each other.
- **Network tests:** Start a real room server and multiple bot players as separate processes. The tests send commands to the bots and check whether the game state is consistent across players.

I wanted separate network tests because certain problems would not show up when testing a scene locally, like players joining late, the host leaving or a player not receiving an updated game state.

In [`net_suite.gd` `_launch`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/helpers/net_suite.gd#L63), each process starts with its own log file. I configured CI to upload these logs whenever a test fails so we could see what happened instead of just getting a failed assertion.

#### Development and Iteration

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

#### Testing and Evaluation

- **Automated test results:** Our main branch has 383 tests which run on every PR and push to `main`. The last full CI runs passed all 383 tests.

- **Use by other teammates:** My teammates were able to use the testing setup for their own features. There are now 8 network test files using `net_suite.gd` along with the bot and test-room helpers. For example, Hishaan added [`test_full_round_net.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/net/test_full_round_net.gd) in [#60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60), which tests two complete rounds using 3 bots.

- **Debugging actual gameplay issues:** The logs I added in #44 are being used to investigate players getting disconnected during actual playtests ([#49](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/issues/49)).

- **Limitation with network testing:** Some network tests still rely on fixed waiting times using `STEP_WAIT`. This makes them slower and there is a possibility that the state has not synced before the next action. Ideally more tests should wait for a specific game state rather than a fixed amount of time.

- **Limitation with the disconnect issue:** I have not completely solved the disconnect issue. The new logs give us more information to work with when it happens again and #49 is still open.

#### Your Contribution

- **Mine:** I set up gdUnit4, created the GitHub Actions workflow, implemented the network testing helpers in `test/helpers` and `test/net` and wrote 18 of the 41 test files. I also fixed the crate collision bug, diagnosed the Linux CI failure and improved the server logs in #44.
- **Teammates':** My teammates added the remaining test files using the same setup. Hishaan added `test_full_round_net.gd` and changed the test timeouts in #60.
- **AI assistance:**&#x20; I used AI to get assistance on writng and figuring out edge cases. i asked thing like what could break and what htings I should be careful about. Secondly, I used AI and GDScript docs to get assistance on writing the tests. I copied the test library from one of the execise and understood and wrote tests based on that. Secodly I asked AI to summarise my work on writing test, so I have all the context in one place before I wirte my claims. 

#### Supporting Evidence

- [PR #14](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/14): Initial automated testing setup and CI workflow.
- [`tests.yml`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/.github/workflows/tests.yml): Running tests on every PR and uploading logs on failure.
- [Failing CI run 45517958424](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/45517958424) and [fix a9728a1](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a9728a1b9e831f23ede15a9e03b324a10f12882f): The Linux specific test failure and its fix.
- [Commit a81779b](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/a81779b5c2ce48e463f8c7d801a087fd53a87767): Fixing the crate collision bug.
- [PR #44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44): Improving the room server logs.
- [Issue #49](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/issues/49): Using the logs to investigate disconnects.

---

### Competency Claim #2: Versioning and Team Development — Mastered

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Git branches and PRs, CI, merging and conflict resolution across the team.

#### Claim

I am claiming **Mastered in Versioning and Team Development** because throughout the project I followed a structured development process using feature branches, detailed pull requests and automated testing before merging into `main`.

Since we had multiple developers working on the same game, I also spent a good amount of time integrating my teammates' work and resolving conflicts. I made a few mistakes during this process which helped me improve how I handled dependent branches and PRs later in the project.

#### Technical Approach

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

#### Development and Iteration

- **Integrating work from other developers:** I merged several of my teammates' PRs into `main` after checking the CI results. These included #22, #23, #25, #26, #27, #31, #41 and #42.

- **Resolving a merge conflict on Hishaan's branch:** When integrating the passenger NPCs, Hishaan's branch had a conflict with `main` in `scenes/levels/airport.tscn`. Both branches had added an `ext_resource` with the same ID 43.

  Instead of accepting one version and removing the other person's changes, I merged `main` into his branch, assigned a new ID to the boarding script and updated the `Passengers` node to reference it. This allowed both the flight scene changes and passenger NPCs to work together.

  I also fixed a race condition in one of the network tests during this merge ([dc24dc6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dc24dc64d8ba25545e57cea13a8d6e38296e9a19)).

- **A mistake I made with stacked PRs:**

  - My Passenger Rating PR ([#29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29)) was based on `feature/food-water-requests`. I merged #29 into that branch after it had already been merged into `main` through #28. Because of this the Passenger Rating changes never reached `main`.
  - Hishaan later brought those changes into `main` through [#31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31).
  - I already had the merge order documented, so the mistake was in how I followed it. After this I started checking whether a base branch had already been merged before merging a dependent PR. If it has, the dependent PR needs to be retargeted to `main`.
  - I followed the correct order with #45 and #46. #46 was merged into its base before that branch went into `main`. Both commits, 50ad692 and 92c7f7f, are present on `main`.

#### Testing and Evaluation

- **Working across the team:** Other teammates added tests to the same CI pipeline through PRs like #26, #27, #41, #42, #47 and #60. Kushagra also merged my last three PRs (#44–#46).

- **My overall contribution:** I authored 18 merged PRs and 49 out of the 115 non-merge commits on `main`, along with integrating changes from other developers.

- **Limitation:** We followed a PR-based workflow but did not have branch protection on `main` or require formal GitHub approvals. For example, #30 and #45 were merged by Kushagra without formal PR reviews.

  If I were to improve this workflow, I would require at least one approving review and a passing Tests check before allowing a PR to be merged.

#### Your Contribution

- **Mine:** The branching and PR structure I followed, CI workflow, merges mentioned above, conflict resolution on Hishaan's branch and project folder reorganization.
- **Teammates':** Kushagra merged #44–#46 and Hishaan brought the missing changes from #29 into `main` through #31.
- **AI assistance:** Since there are all 6 people working on this repo, it was harder to follow through all the prs. Thus, I used AI to summarise all the PRS and tell me the work order and what each prs implemeted. I also sometimes used it before merging to test if it was going to break the future prs, so I can fix it later or before merging it. Secodly, I documented all my work by hand written and AI summaries, so that my teammates can understand what my pr does and how they can test them. 

#### Supporting Evidence

- [PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45): Example of my PR structure, testing instructions and stack table.
- [Merge dc24dc6](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dc24dc64d8ba25545e57cea13a8d6e38296e9a19): Resolving a teammate's merge conflict and fixing a network test.
- [Reorganization 931c5af](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/931c5af7b42c91153a8f6c85b2a36cfce0110a8a): Moving project files into feature folders while preserving references.
- [PR #29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29) and [PR #31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31): The stacked PR mistake and its fix.
- [`tests.yml`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/.github/workflows/tests.yml): Automated testing before integrating changes.

---

### Competency Claim #3: Interaction Loops — Mastered

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Food and water requests, Passenger Rating, passenger escort, turbulence knock-out.

#### Claim

I am claiming **Mastered in Interaction Loops** because I designed and implemented several of the passenger challenges that make up the gameplay during a flight.

While designing these challenges I wanted each of them to have a clear problem, an action the player can perform and feedback based on whether they completed it successfully. I also wanted the challenges to affect each other indirectly so players would have to communicate and prioritize tasks rather than just completing independent actions.

During development I also revised the interactions and controls based on problems that came up while testing.

#### Technical Approach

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

#### Development and Iteration

- **Changing the pick up interaction to Q:** Initially the pick-up function used E to pick up food and water. However, the counters were near the front doors which also used E, so players could accidentally interact with the wrong thing.

  I changed the pick-up interaction to Q ([9b51f5f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9b51f5f6326172e6275c3c99eec3e2254766efa7)) and updated the interactor to display the nearest E and Q interactions on separate lines.

- **Using hold-left-click for escorting passengers:** I chose the left mouse button because E was already used for serving passengers. Holding down the mouse button also felt more natural since the player is supposed to be holding onto the passenger and guiding them.

  There were two edge cases I had to handle:

  - Clicking to capture the mouse again after closing the Esc menu should not accidentally start an escort ([`_mouse_was_in_game`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/interaction/interactor.gd#L25)).
  - If the player switches out of the game window while holding the mouse button, the passenger needs to be released instead of getting stuck following them.

- **Reusing the escort interaction for turbulence:** I built #46 on top of the passenger escort system from #45 instead of introducing a completely different interaction. Players already know how to guide passengers, so it made more sense to reuse the same action in another situation.

#### Testing and Evaluation

- **Automated testing:** I added scene tests for the passenger challenges and network tests to check whether the gameplay state was properly synced between players.

  - [`test_food_service.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_food_service.gd) and [`test_food_net.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/net/test_food_net.gd)
  - [`test_passenger_rating.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_passenger_rating.gd)
  - [`test_passenger_escort.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_passenger_escort.gd) and [`test_escort_net.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/net/test_escort_net.gd)
  - [`test_turbulence.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/test/scene/test_turbulence.gd)

  I also tested edge cases like players joining late and receiving active requests, players disconnecting during an escort and the server not receiving the release input.

- **Limitation with balancing the challenges:** The 35 second timer, rating changes of -0.5, +0.1 and +0.2 and different drain rates were based on our team's own play sessions. We still need feedback from outside playtesters to know whether these values are balanced for new players. The full-crew playtest is still open ([#50](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/issues/50)).

- **Limitation with the fast-fix bonus:** The escort system emits the same `fixed(ids, seconds)` signal as other challenges, but it is not included in the payout system's `fixables` list. So players do not receive a fast-fix bonus for quickly escorting passengers yet.

#### Contribution

- **Mine:** I designed and implemented the food and water requests, galley interactions, Passenger Rating, passenger escort and knock-out behaviour during turbulence. I also wrote their tests and revised the interaction controls.
- **Teammates':** Hishaan implemented the passenger NPCs and challenge director which controls when my challenges start. Kushagra implemented the results screen and payout system which uses the Passenger Rating.
- **AI assistance:** I used AI to help me plan loops and sytems. I first described my idea of how I want the loop to look like and then I aksed AI to figure out things that can break and things that can ruin the game exoerience. It gave me useful insights on what further things I can add to my loops to make the player's experience better. For Coding, I wrote classes for for all the systems and used AI assistance to code the loop from it. I designed a proper layout with file structures, classes, functions headers and what I want them to and the logic. I then used ai assitacne to code it. Lastly, since it is a big repo it was hard to keep track of all the things I did, so I used AI to summarise my work before I wrote the claims. 

#### Supporting Evidence

- [PR #28](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/28), [PR #29](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/29), [PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45), [PR #46](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/46): Passenger interaction systems and their testing instructions.
- [`passenger_rating.gd` L32–41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_rating.gd#L32-L41): Rewards and penalties affecting the Passenger Rating.
- [Commit 9b51f5f](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/9b51f5f6326172e6275c3c99eec3e2254766efa7): Revising the interaction controls after testing.

---

### Competency Claim #4: Code Standards and Review — Developed

**GitHub Username:** [aseel332](https://github.com/aseel332)
**Relevant Game System(s):** Gameplay and network scripts, project structure.

#### Claim

I am claiming **Developed in Code Standards and Review** because I maintained a consistent coding style across the gameplay and networking systems I worked on, following the documentation and organization practices from our previous course exercises.

Since our game is multiplayer, I paid particular attention to documenting which functions should only be called by the server and which parts of the game state are server owned. I also reorganized the project files to make the codebase easier for our team to work with.

#### Technical Approach

I followed a similar coding style to what we used in our previous assignments. One example is [`passenger_rating.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_rating.gd).

- I used `##` comments at the beginning of scripts to explain what they do and which part of the game uses or claims their script. 
- I separated constants and tracking variables into sections with labels using  comments explaining their purpose.
- I used `##` documentation comments for functions, their parameters and whether they are server only.
- For early returns I used comments like `# Guard case for ...` to explain why the function needs to return.
- I used named constants like `MISS_COST` and `RATING_STEP` instead of hardcoding values inside functions. This makes it easier to adjust balancing values later.

Documenting server-only functions was especially important because another teammate might otherwise call a function from the client which should only change state on the server.

#### Development and Iteration

- **Reorganizing the project files:** As we added more features, I reorganized the project into the feature-folder structure we used in the course ([931c5af](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/931c5af7b42c91153a8f6c85b2a36cfce0110a8a)).

  Moving files around in Godot can break scene and script references, so I moved the `.uid` files along with their scripts. I also updated references in `project.godot`, the `ext_resource` references and constants containing scene paths.

- **Fixing an outdated file reference:** After reorganizing the project, I found an outdated reference to `JohnDavisRig` which produced errors whenever the game launched. I updated it in [cec11f3](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/cec11f3244b4e48288a25ec47986afb7bf833854).

- **Making my PRs easier to review:** I included a breakdown of changes made in each commit and instructions on how to test the feature. This allowed my teammates to understand my implementation without going through every line of the diff first.

#### Testing and Evaluation

- **Checking the project reorganization:** After reorganising, I ran the systems again to test if it was working, this caused some hidden issues, which I had to later fix in tests pr. Thus, the reorganistaion was tested during the next phase of the development, but it helpe keep the repo organised and files structured. 
- **Consistency across different systems:** The Passenger Rating and passenger escort scripts follow a similar structure even though they have different responsibilities. Both document server-owned state along ewith using named constants and also separating responsibilities into functions. This makes them easier to understand and integrate with other systems.


#### Your Contribution

- **Mine:** I implemented the code in the cited files and commits. I also followed the documentation structure and reorganized the project folders and fixed outdated references. I also wrote detailed PR descriptions to make my changes easier to review.
- **AI assistance:** I used AI to understand the code Standards and help me implement it. I also used it to ask summaries for my teammates prs to better understand it before reviewing. 
- **other assistance:** I used the assignment structures in this repo too to make it more consistent with the class. 

#### Supporting Evidence

- [`passenger_rating.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_rating.gd): An example of my coding and documentation style.
- [`passenger_escort.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/875328a058dd8c37eb805667291fd40f01f475d3/scripts/gameplay/passenger_escort.gd): Following the same standards in a larger multiplayer script.
- [Reorganization 931c5af](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/931c5af7b42c91153a8f6c85b2a36cfce0110a8a): Reorganizing project folders while preserving references.
- [Commit cec11f3](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/cec11f3244b4e48288a25ec47986afb7bf833854): Fixing the outdated asset reference.
- [PR #44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44): An example of how I documented changes for other developers to review.
