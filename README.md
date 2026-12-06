# Antsy Airlines

**ECS 179: Gameplay Programming · Fall 2026 · UC Davis**  
**Engine:** Godot 4.7.2 · **Genre:** cooperative multiplayer, time management and flight-crew simulation · **Intended players:** 2–4

> Your crew has one job: get the plane there in one piece.

Antsy Airlines is a cooperative game about running a small cargo-and-passenger flight. The players are crew members, not traditional flight-simulator pilots. They load cargo at an airport, board the aircraft, take off, and split up to handle passenger requests and emergencies. The pressure comes from deciding what to fix first: every missed task can cost passenger satisfaction or damage the plane.

This README provides the gameplay guide, technical architecture, team contributions, testing evidence and individual competency documentation for the ECS 179 final project.

## Contents

1. [Game and submission links](#1-game-and-submission-links)
2. [How to play](#2-how-to-play)
3. [Implemented systems and release status](#3-implemented-systems-and-release-status)
4. [Technical approach](#4-technical-approach)
5. [Team roles and evidence](#5-team-roles-and-evidence)
6. [Pranav Kapoor: four competency claims](#6-pranav-kapoor--individual-competency-claims-4-of-4)
7. [Other team members: competency evidence](#7-other-team-members-competency-evidence)
8. [Testing evidence](#8-testing-evidence)
9. [Development record and credits](#9-development-record-and-credits)

## 1. Game and submission links

| Resource | Link / status |
| --- | --- |
| Project repository | [Antsy-Airlines/AntsyAirlinesGodot](https://github.com/Antsy-Airlines/AntsyAirlinesGodot) |
| **Web-playable game** | **[TEAM TO ADD]** Verified public itch.io URL, with working multiplayer instructions |
| Gameplay trailer | **[TEAM TO ADD]** Video link **and** confirmation that the source video was submitted to the course's `Trailers` location |
| Press kit | **[TEAM TO ADD]** Public link to game summary, screenshots, logo/cover, credits and contacts |
| Initial plan | [Antsy Airlines: Initial Plan](docs/initial-plan.pdf) |
| Progress report(s) | **[TEAM TO ADD]** Actual progress-report link(s) in the course project-group listing |
| Festival slideshow | [FestivalSlideshow2026](https://docs.google.com/presentation/d/18DdqWpRDYOYHGNDdb1UIt9uS6s0xNsXP4nWcZs8rlfA/edit) — **[TEAM TO ADD OUR 1–2 SLIDES]** |
| Team listing | **[TEAM TO VERIFY]** Repository, initial-plan and progress-report links in `Gameplay Programming Project Groups` |

### Run locally in Godot

Open `project.godot` in **Godot 4.7.2**, wait for assets to import, and use the main scene `res://scenes/ui/title_screen.tscn`. To test locally, start the front-desk server in a terminal from the repository root:

```bat
godot --headless --path . -- --server
```

Then launch two game clients in separate windows:

```bat
godot --path .
```

Enter a username, use **Create Lobby** on one client, join with that code on the other, and have the host start. Use the absolute Godot executable path if `godot` is not in `PATH`. The local front desk defaults to UDP port `42069` and allocates room ports; remote players require correct server addresses, port access, and a compatible deployment.

**Web build boundary:** The existing network implementation uses ENet/UDP, and the repository's `export_presets.cfg` currently lists Linux and macOS, not a verified Web export. A working browser-based itch.io multiplayer release has **not** been established by these source files alone. The team must solve or obtain guidance on this requirement rather than treating a desktop export as a web-playable game.

## 2. How to play

### Controls

| Action | Input |
| --- | --- |
| Walk and look | W / A / S / D and mouse |
| Sprint with empty hands | Shift |
| Jump / leave a seat | Space |
| General interactions: cargo, seats, doors, cockpit and passenger handoff | E, as shown by the on-screen prompt |
| Take or return food/water at the galley | Q (after the Passenger Rating / galley input update) |
| Switch camera perspective | V |
| Lobby / pause menu | Esc |
| Lead an out-of-seat passenger | Hold left mouse button **after passenger-escort PR #45 reaches `main`** |
| Debug-only landing / Game Over in the unmerged game-loop branch | F8 / F9, host during flight |

Follow the game's interaction prompts; challenge actions may require holding an input or cooperating with another player.

### Gameplay walkthrough

1. **Lobby:** One player creates a code-based room, friends join, and the host starts. The intended game is 2–4 players, although the code permits a solo host for development.
2. **Airport loading:** Crew members find and load eight crates: six regular and two heavy crates that require cooperation. The merged loading timer starts at **four minutes** and can trigger takeoff with the cargo loaded so far. The HUD tracks the count and cargo value.
3. **Takeoff:** A crew member uses the cockpit handle; the airplane transitions from runway roll and climb to the scrolling flight environment. The merged cutscene system has a live loading intro and takeoff camera presentation.
4. **In flight:** Passengers ask for food or water; take the correct item from a galley counter with **Q** and deliver it with **E**. The aircraft also has an Integrity meter, electrical repair with a toolkit, an emergency door requiring two players, and turbulence controlled from the cockpit. The challenge director schedules tasks more frequently as flight time increases.
5. **Outcome and results on current `main`:** Integrity reaching zero triggers a crash outcome. The merged results system computes a payout on a successful flight and provides a results screen and a **Back to Lobby** ready-up flow. It currently controls its own flight-ending timer. A crash pays nothing.
6. **Additional cinematic/game-loop flow in PR #30:** This branch adds live landing/crash cinematics and a repeat-round reset while preserving the multiplayer room. **It is not yet reconciled with the merged results system.** Do not describe the combined ending as working until the team has integrated and tested it.

An effective crew splits up: two players coordinate heavy cargo or the emergency door, while others handle the cockpit, galley and other repairs.

## 3. Implemented systems and release status

| System | Evidence | Status on December 6 |
| --- | --- | --- |
| Lobby codes, server-authoritative rooms, player spawns | [`scripts/network/`](scripts/network/), [PR #4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4) | Merged |
| Airport and plane model, doors and seats | [`airport.tscn`](scenes/levels/airport.tscn), [`Plane.tscn`](scenes/Plane.tscn) | Merged |
| Normal/heavy cargo and in-plane loading | [`cargo_manager.gd`](scripts/gameplay/cargo_manager.gd), [PR #11](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/11), [PR #20](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/20) | Merged |
| Loading countdown, cargo value display | [`loading_timer.gd`](scripts/gameplay/loading_timer.gd), [PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42) | Merged |
| Takeoff, flight background and cloud transition | [`takeoff.gd`](scripts/gameplay/takeoff.gd), [`flight_loop.gd`](scripts/levels/flight_loop.gd), [PR #25](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/25) | Merged |
| Passenger boarding, food/water requests, Passenger Rating | [`boarding.gd`](scripts/gameplay/boarding.gd), [`food_service.gd`](scripts/gameplay/food_service.gd), [`passenger_rating.gd`](scripts/gameplay/passenger_rating.gd), [PR #31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31) | Merged |
| Integrity, two-player emergency door, toolkit repair | [`integrity.gd`](scripts/gameplay/integrity.gd), [`emergency_door.gd`](scripts/gameplay/emergency_door.gd), [`electrical_box.gd`](scripts/gameplay/electrical_box.gd), [PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41) | Merged |
| Challenge director and initial turbulence response | [`challenge_director.gd`](scripts/gameplay/challenge_director.gd), [`turbulence.gd`](scripts/gameplay/turbulence.gd), [PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42) | Merged |
| Final payout and return-to-lobby results UI | [`flight_results.gd`](scripts/gameplay/flight_results.gd), [`results_screen.tscn`](scenes/ui/results_screen.tscn), [PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43) | **Merged December 6**; integrated multiplayer QA pending |
| NPC escort / turbulence throwing passengers out of seats | [PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45), [PR #46](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/46) | #46 merged into #45's feature branch; **#45 not yet in `main`** |
| Reusable director and live loading/takeoff cinematics | [`cutscene_director.gd`](scripts/cutscenes/cutscene_director.gd), [`cutscene_runtime.gd`](scripts/cutscenes/cutscene_runtime.gd), [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) | Merged; intro/takeoff locally observed |
| Live landing/crash presentations, second round, HUD suppression, environmental polish | [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) | **Open; now has integration conflicts against `main`**, automated checks passed on its branch; not yet end-to-end verified |
| Lobby reliability diagnostics | [PR #44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44) | Open; room disconnections have been reported during local play |

## 4. Technical approach

### Multiplayer rules and presentation

The game uses server-owned decisions for shared actions such as cargo carrying, passenger requests and challenge outcomes. Each player controls a local camera. This separation matters for cinematics: a cutscene should change the local view without moving a networked airplane or breaking another player's movement. The live takeoff runtime follows the existing takeoff phase and clock; it does not take over the server's takeoff physics.

**Source:** [`interactor.gd`](scripts/interaction/interactor.gd), [`cutscene_runtime.gd`](scripts/cutscenes/cutscene_runtime.gd), [`takeoff.gd`](scripts/gameplay/takeoff.gd).

### Cinematic director

`CutsceneDirector` supplies reusable camera shots, motion callbacks, captions and fades. It saves the previous active camera and mouse mode before playback and restores them afterward. The original cutscene preview also contains **landing and crash visual demonstrations**; those should not be confused with live server-authoritative landing or crash simulation. The later [game-loop branch](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) connects local landing/crash presentations to its end-of-flight phase events.

**Source:** [`cutscene_director.gd`](scripts/cutscenes/cutscene_director.gd), [`cutscene_preview.tscn`](scenes/cutscenes/cutscene_preview.tscn), [cutscene documentation](docs/cutscenes/README.md).

### The remaining end-of-round integration

There are **two currently different ending policies**:

- **PR #30** enters `LANDING` or `GAME_OVER`, plays a cinematic, and automatically restores a new airport/LOADING phase in the same room (initial flight duration: **150 seconds**).
- **Merged PR #43** ends a flight with results, waits for ready-up or a **15-second** countdown, and returns the crew to the waiting lobby (initial flight duration: **600 seconds**).

These must be reconciled before the final demo. The intended single sequence is **flight → landing/crash cinematic → results and payout → return to lobby → host starts next round**. Only one controller should decide when the flight ends and when the scene is replaced. The cinematic must not destroy the `FlightResults` node before its results are collected and shown. The precise behavior remains a team integration task, **not an already verified implementation**.

### Level and world design

An earlier [graybox branch](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox) contains a walkable airport and airplane prototype with cargo-zone markers, spawn points, a cockpit, seating and a testing checklist. It was an isolated prototype rather than the source of the production airport scene on `main`. The later [polish scenes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/scenes/polish) add local-only lobby and loading-area guidance; they do not add networked obstacles or gameplay collisions.

## 5. Team roles and evidence

These main/sub-roles come from the [initial plan](docs/initial-plan.pdf). Evidence links identify code or PR contributions and are not substitutes for each teammate's own competency explanation.

| Member | Original main role / sub-role | Selected evidence |
| --- | --- | --- |
| **Pranav Kapoor** | Level & World Designer / Gameplay Testing | [graybox prototype](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox), [cutscene PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23), [game-loop/polish PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) |
| **Kushagra Sehgal** | User Interface & Input / Player Onboarding & Tutorial Design | [flight scenery PR #22](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/22), [transition PR #25](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/25), [results/payout PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43) |
| **Hishaan Rajwani** | Gameplay Programming / Multiplayer Networking | [passenger PR #26](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/26), [network tests PR #27](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/27), [Integrity/challenges PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41), [director/timer PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42) |
| **Ralph Doria** | Network Programmer / UX Programmer | [airplane model PR #13](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/13), [core plane PR #16](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/16); add direct evidence of separate networking work if claimed |
| **Aseel Lakadia** | Game Systems Designer / Network & Gameplay Programming | [lobby PR #4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4), [heavy cargo PR #11](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/11), [takeoff PR #21](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/21), [food requests PR #28](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/28), [escort PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45) |

## 6. Pranav Kapoor — Individual competency claims (4 of 4)

**Main role:** Level & World Designer  
**Sub-role:** Gameplay Testing  
**Additional responsibilities:** Cutscene management, game-loop work, cinematic usability feedback and regression testing.

| Claim | Syllabus competency | Domain | **Claimed level** |
| --- | --- | --- | --- |
| **#1** | **Versioning and Team Development** | Software Engineering | **Mastered** |
| **#2** | **Design Context** | Design | **Developed** |
| **#3** | **Interaction Design** | User Experience | **Mastered** |
| **#4** | **Evaluation and Iteration** | User Experience | **Mastered** |

### Claim #1 — Versioning and Team Development | **Mastered**

**Competency:** Versioning and Team Development (Software Engineering)  
**Claimed level:** **Mastered**

**Problem and my contribution.** Antsy Airlines is a multiplayer game with interconnected lobby, cargo, airplane and flight systems that several people were changing in parallel. A cutscene implementation that edits the shared airport or networked airplane carelessly can break gameplay for everyone. I organized my work into a standalone cutscene feature and then a separate game-loop feature rather than making unreviewed changes to `main`. I used a dedicated Git worktree for game-loop changes, reviewed its file status before and after patch installation, and checked the staged scope to avoid including unrelated Godot-generated resource changes such as `walk.res`.

**Technical judgment and coordination.** I kept the reusable camera director and the later game-loop additions in different review units so each could be assessed independently. [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) was merged into `main`; [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) records the separate phase manager, lobby changes, landing/crash presentations, visual polish and tests. This division let the team integrate the working intro/takeoff cinematics without simultaneously accepting an untested end-of-round reset.

The coordination problem became more important when the team's results system landed in [PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43). The two implementations currently take different approaches: PR #30 restarts an airport round automatically, while `FlightResults` shows payout and returns players to the lobby through a ready-up flow. I treated that as a real branch-integration risk, not a harmless implementation detail. The correct integration needs **one authority for ending the flight**, a defined ordering for the local cinematic and shared results, and a safe lobby transition. PR #30 remains open rather than being pushed directly into `main` while those behaviors compete.

**Direct evidence.** [Merged cutscene PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23); [game-loop PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30); [`game_loop_manager.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/gameplay/game_loop_manager.gd); [my branch's lobby integration](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/levels/lobby.gd); [team's merged `flight_results.gd`](scripts/gameplay/flight_results.gd); [game-loop implementation and QA notes](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-game-loop/docs/game_loop).

**Evaluation and level rationale.** My local branch passed a scoped verification run of **3/3 game-loop**, **19/19 cargo**, and **14/14 takeoff** tests, with **0 failures**, **0 orphan nodes**, and process exit code **0**. [GitHub Actions also passed on PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990). I did not treat either result as proof that the newest merged systems work together. Keeping the game-loop PR separately reviewable, recognizing the conflicting ending policies and preventing a premature integration are the team-development decisions for which I am requesting the Mastered level. The resolution and combined multiplayer retest are still outstanding at the status date below.

**Material assistance and attribution.** I used an AI assistant to generate substantial cutscene/game-loop code, installation scripts, test scaffolding and documentation drafts. My contribution includes setting feature constraints, inspecting live gameplay, requesting targeted changes, running the installers and tests, reviewing the resulting scope, and keeping the integration risk visible. I do not claim that all code in these PRs was independently handwritten or that the unmerged integration is already verified. Other teammates authored the original network, cargo, takeoff and payout systems.

### Claim #2 — Design Context | **Developed**

**Competency:** Design Context (Design)  
**Claimed level:** **Developed**

**Problem and design context.** The game is not a realistic flight simulator. It is a cooperative time-management game in which the airport, loading ramp, cabin and cockpit must support readable objectives and player cooperation. This changes how I evaluated space: the crucial questions were whether players could locate cargo and the airplane, fit through the access points, navigate around seats and props, and reach tasks without confusing the walkable path. The first-/third-person player camera and character collision also affect how a narrow cabin feels in practice.

**My contribution and choices.** For early level-design work, I prepared an isolated airport-and-airplane graybox with a cargo staging zone, a rear plane entrance, passenger seating, an aisle, a galley/cockpit area, spawn markers and placeholder interaction locations. I kept it in a standalone walkthrough scene so I could examine space and collision before the team's networked loading and passenger systems were complete. Its source notes document the provisional dimensional choices (including an approximately **1.8 m aisle** and metric-scale space). Those were development assumptions to test, not a claim that a prototype should replace the final aircraft model.

I used that separation deliberately: an independent graybox allowed early spatial iteration without changing other teammates' authoritative lobby, cargo and airplane functionality. As the production model and airport assets arrived, the prototype remained evidence of the design investigation rather than being presented as the source of the final production environment. The more recent [lobby environment](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/lobby_environment.gd) and [loading-area guidance](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) continue the same emphasis on visual orientation without adding new collision to a working multiplayer level.

**Direct evidence.** [Graybox branch](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox); [design constraints and scene interfaces](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/README.md); [walkthrough preview](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/scenes/levels/level_walkthrough_preview.tscn); [level QA checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-level-graybox/docs/level_design/TEST_CHECKLIST.md); [original game design plan](docs/initial-plan.pdf); [visual scene-polish changes in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30).

**Verification and level rationale.** I opened the walkthrough preview locally and confirmed that the player could enter the airplane. That observation established a useful initial traversal check; it does **not** mean every collision test passed. The accompanying archived checklist still records the broader test cases as not tested. I am claiming Developed for applying cooperative-game and player-camera constraints to an actual, changed design problem: making an airport-to-airplane route inspectable before full multiplayer integration, while explicitly preserving the distinction between a prototype and a production level.

**Material assistance and attribution.** AI-assisted tooling generated parts of the graybox scenes and setup documentation based on the level-design scope I provided. I reviewed the preview and spatial goals. The production airport assets, final plane model and broader networked interactions were implemented collaboratively or by other team members and are not claimed as my solo asset creation.

### Claim #3 — Interaction Design | **Mastered**

**Competency:** Interaction Design (User Experience)  
**Claimed level:** **Mastered**

**Problem and player-facing design.** At the beginning of a round, a player needs to understand where the crates are and where they must be delivered. During takeoff, the player should see a clear transition into flight rather than ordinary interaction prompts overlaid on a cinematic camera. In an early playable cutscene run, the cargo counters and **“Press E”** prompts remained visible over parts of the loading/takeoff presentation. The airport waiting/loading surroundings also offered limited visual guidance. These problems involved the clarity and timing of information, not just camera animation.

**My contribution and design reasoning.** I helped define the cinematic requirements and reviewed their presentation in the live game. The merged director provides camera-shot sequencing, captions, fade transitions, and restoration of the previous camera and mouse mode. After observing the HUD overlap and sparse guidance, I requested a scoped visual revision on the game-loop branch rather than changing the server-owned cargo or airplane logic. The revised [runtime](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/cutscenes/cutscene_runtime.gd) responds to cinematic start/finish events by hiding and restoring gameplay UI, and the [loading-area decor](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd) adds clearer signage and staging-area accents.

My design choice was to separate **task guidance** from **task interaction**. The camera and captions can communicate the loading objective; the non-colliding signs reinforce where to move; the interaction prompts belong to the moment when player control is restored. This avoids making a cutscene look like an interactive state when it is not, while reducing the chance that visual polish changes the cargo collision or network rules. The same principle informs the landing/crash presentations: they are local camera/visual sequences rather than a second implementation of the server's airplane physics.

**Direct evidence.** [Merged cutscene architecture, PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23); [`cutscene_director.gd`](scripts/cutscenes/cutscene_director.gd); [HUD/camera changes on PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/cutscenes/cutscene_runtime.gd); [cargo objective guides](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/airport_loading_decor.gd); [waiting-room visual treatment](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/scripts/polish/lobby_environment.gd).

**Evaluation and level rationale.** The interface change responds to **observed** problems with prompts and visual hierarchy, rather than adding effects without a gameplay purpose. I chose to preserve server-authoritative game state, use temporary visual cues that can be removed with the phase, and tie UI visibility to the director's existing start/finish signals. I am requesting Mastered for identifying a concrete usability problem, reasoning about different forms of player feedback and directing a focused revision that preserves the multiplayer architecture. The replacement branch passed its targeted automated tests, but the final two-client visual and camera-restoration check has not yet been recorded; the result of that check is not represented here as a verified success.

**Material assistance and attribution.** An AI assistant generated substantial implementation code for the extra camera framing, HUD toggling and decorative scene nodes. My contribution was the user-experience diagnosis, stated design constraints, requested revision, installation and preliminary inspection. I am not claiming to have hand-authored all of those GDScript changes or independently measured a user-comprehension improvement.

### Claim #4 — Evaluation and Iteration | **Mastered**

**Competency:** Evaluation and Iteration (User Experience)  
**Claimed level:** **Mastered**

**Problem.** A cinematic can look acceptable when played in isolation but still damage the actual round by hiding information at the wrong time, leaving controls disabled, changing shared game objects, or resetting the airport while another subsystem is displaying results. I needed a repeatable way to compare what was expected with what actually happened and distinguish a patch that installed successfully from a feature that was proven to work.

**My testing and iteration process.** I inspected the live cargo introduction and takeoff presentation and reported the overlapping HUD and weak visual orientation. I also identified the absence of a live landing sequence from the current playable flow despite there being a standalone visual preview. The resulting work proceeded in scoped steps: a separate cutscene manager, a game-loop branch, a landing-cinematic patch and then a combined HUD/environment polish patch. I kept these changes isolated from `main` so errors could be traced to the appropriate change set rather than mixed with another teammate's new systems.

After installation, I ran an actual automated validation sequence instead of accepting the installer's success message as proof. The recorded Windows CMD output for that run was **3 of 3 game-loop unit tests, 19 of 19 cargo regression tests, and 14 of 14 takeoff scene tests passed**: **36 tests passed, 0 failures, 0 errors and 0 orphan nodes**, overall exit code **0**. The [game-loop tests](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) specifically check initial phase state, readable phase names and the `phase_changed` signal not firing twice for the same phase. [PR #30's GitHub CI run](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) also passed.

**What I concluded from those results.** These checks establish that specific scene and state behavior did not regress in the tested branch. They do **not** establish that two player clients remain synchronized through landing or crashing, that the cinematic camera is restored after every transition, or that a payout screen and the next round can safely coexist. The merged [`flight_results.gd`](scripts/gameplay/flight_results.gd) takes a different end-of-flight path from PR #30; the final result needs a combined test with the actual latest `main` rather than treating separate passing PRs as proof of integration. Separating these levels of evidence changed what I considered “done” for the game loop.

**Direct evidence.** [Local game-loop unit tests](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd); [team's cargo regression suite](test/scene/test_cargo.gd); [team's takeoff regression suite](test/scene/test_takeoff.gd); [passing PR #30 CI](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990); [game-loop QA checklist](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/docs/game_loop/QA_CHECKLIST.md); [code updates in PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30).

**Evaluation and level rationale.** I am requesting Mastered for using observed gameplay issues to drive successive changes, running repeatable regression checks and judging the **limits** of each form of evidence instead of equating a green test result with a good player experience. This claim is about the diagnosis–revision–verification process; Claim #3 focuses on the interface decisions themselves. A complete two-client success/crash/replay walkthrough is still a required integration test, not a result I have fabricated or marked as passed.

**Material assistance and attribution.** AI assistance contributed generated scripts, tests, patch installers and draft QA procedures. I initiated the testing workflow, executed the Windows commands, inspected the output and distinguished the verified tests from unresolved multiplayer behavior. Tests authored by other team members are cited as regression coverage, not as code I claim to have written.

### Other project contributions (not extra final-project claims)

My [graybox level prototype](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/tree/feature/pranav-level-graybox), [cutscene PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23) and [game-loop PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30) also provide evidence of Engine Usage, Game Systems and Debugging and Testing. Those competencies are **not additional claims in this final-project submission**. A separate upgrade to Code Standards and Review, if pursued, must use another eligible course activity approved by the instructional team; it is not a fifth project claim.

## 7. Other team members: competency evidence

**Each teammate may submit up to four individual claims, not four claims for the team as a whole.** Each person must select the exact syllabus competencies/levels, state their own contribution and judgment, link directly to the implementation or test, and disclose material assistance including AI. The evidence suggestions below are starting points, **not claims made on their behalf**.

### Kushagra Sehgal

**[KUSHAGRA TO ADD: up to four specific competency claims with levels, individual decisions, evaluation and assistance disclosure.]** Evidence candidates: [environment PR #22](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/22), [flight transition PR #25](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/25), [payout/results PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43), [results UI script](scripts/ui/results_screen.gd). Add screenshots, usability decisions and relevant tests.

### Hishaan Rajwani

**[HISHAAN TO ADD: up to four specific competency claims with levels, independent design decisions, evaluation and assistance disclosure.]** Evidence candidates: [passenger PR #26](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/26), [network tests PR #27](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/27), [Integrity/emergencies PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41), [challenge director/loading timer PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42), [network test folder](test/net/).

### Ralph Doria

**[RALPH TO ADD: up to four specific competency claims with levels, individual design/implementation choices, evaluation and assistance disclosure.]** Evidence candidates: [plane model PR #13](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/13), [plane functionality PR #16](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/16), [`Plane.tscn`](scenes/Plane.tscn). Add direct evidence of networking/hosting work if those are claimed.

### Aseel Lakadia

**[ASEEL TO ADD: up to four specific competency claims with levels, personal technical judgments, evaluation and assistance disclosure.]** Evidence candidates: [lobby PR #4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4), [heavy cargo PR #11](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/11), [takeoff PR #21](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/21), [food-service PR #28](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/28), [escort PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45), [turbulence follow-on PR #46](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/46).

## 8. Testing evidence

### Recorded checks for Pranav's unmerged game-loop branch

| Suite | Actual observed result | Scope |
| --- | --- | --- |
| [`test_game_loop_manager.gd`](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/blob/feature/pranav-game-loop/test/unit/test_game_loop_manager.gd) | **3/3 passed**, 0 orphans | Initial state, phase labels, event emission |
| [`test_cargo.gd`](test/scene/test_cargo.gd) | **19/19 passed** | Cargo scene regression |
| [`test_takeoff.gd`](test/scene/test_takeoff.gd) | **14/14 passed** | Takeoff scene regression |
| **Total** | **36/36 passed**, exit code 0 | Targeted local run; **not** combined end-to-end multiplayer verification |

The GitHub Actions checks for [PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/actions/runs/47216632990) and the subsequently merged gameplay PRs have reported success. Those checks do not establish smooth frame rates or correct ordering across every newly combined system.

## 9. Development record and credits

- [Initial design and roles](docs/initial-plan.pdf) — original scope, challenges and allocation.
- Core rooms/cargo: [PR #4](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/4), [PR #10](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/10), [PR #11](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/11), [PR #20](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/20).
- Flight, visuals and cutscenes: [PR #21](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/21), [PR #22](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/22), [PR #23](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/23), [PR #25](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/25).
- More recent challenges, scoring and results: [PR #31](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/31), [PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41), [PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42), [PR #43](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/43).
- Outstanding integration: [game-loop PR #30](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/30), [escort PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45), [room-logs PR #44](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/44).

The project uses [Godot](https://godotengine.org/) and [GdUnit4](https://github.com/MikeSchulze/gdUnit4). The airport imports assets including an **Airport Pack Total** described in [PR #5](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/5). **[TEAM TO ADD]** Exact asset authors, source URLs, licenses and credit notices for all externally obtained aircraft, character, terrain, sound and environment assets. The individual competency sections must accurately credit collaborative and AI-assisted work, rather than treating all commits as evidence of independently handwritten code.
