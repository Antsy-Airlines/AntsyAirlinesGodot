# Hishaan Rajwani — Contributions

GitHub: [@hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)

[← Back to README](../../README.md)

## Main Role

**Gameplay Programming.** **[TO BE FILLED BY HISHAAN: describe actual work completed in this role, technical decisions, implementation links and evaluation.]**

## Sub-Role

**Multiplayer Networking.** **[TO BE FILLED BY HISHAAN: describe contributions to this role, including exact code and tests.]**

## Contributions outside of roles

**[TO BE FILLED BY HISHAAN: identify and explain contributions outside the assigned roles; enter 'None' if there were none.]**

## Joint contributions

**[TO BE FILLED BY HISHAAN: identify genuinely shared work, describe your own part, and name collaborators.]**

**Existing GitHub work to inspect while preparing these sections:** [Passenger NPC system](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/26); [Network tests](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/27); [Integrity and emergency challenges](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41); [Challenge director and loading timer](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42).

## Competency Claim #1: Engine Usage — Mastered

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** Passenger boarding, integrity meter, Godot high-level multiplayer, headless network tests.

### Claim

I am claiming **Mastered in Engine Usage** for using Godot 4.7.2's high-level multiplayer API differently for each system I owned, choosing what to send over the network based on what each system actually needs. I owned networking for passengers and integrity in Antsy Airlines, our team's co-op multiplayer game.

### Technical Approach

Instead of putting a `MultiplayerSynchronizer` on every passenger, the server owns a boarding clock in [`boarding.gd`](../../scripts/gameplay/boarding.gd) and each client poses passengers from it. Only seats, the clock and the boarding lines are sent, not every passenger's transform every frame ([PR #26](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/26)).

Integrity in [`integrity.gd`](../../scripts/gameplay/integrity.gd) is server-owned and sent in whole points, so a slow drain does not flood the network with tiny updates ([PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41)).

### Development and Iteration

I verified the networking with tests that run a real server and two headless bot clients ([PRs #27](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/27), [#47](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/47), [#60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60)). These tests caught a late-join bug in the boarding clock, which I fixed in [PR #63](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/63) and covered with [`test_catch_up.gd`](../../test/scene/test_catch_up.gd).

### Testing and Evaluation

The network suites in [`test/net/`](../../test/net/) start a real server and two headless bot clients ([`net_bot.gd`](../../test/net/net_bot.gd), [`net_room.gd`](../../test/net/net_room.gd)) and check that state matches across them; for example, [`test_passengers_net.gd`](../../test/net/test_passengers_net.gd) checks that every computer shows the same passengers in the same seats at the same point of boarding. The late-join clock bug was found by these tests, not by hand, and [`test_catch_up.gd`](../../test/scene/test_catch_up.gd) now checks the fix.

### Your Contribution

My commits in PRs #26, #27, #41, #47, #60 and #63. Teammates built the lobby, rooms and takeoff. Claude (AI) helped me review code, track CI, and suggest improvements to code quality.

### Supporting Evidence

- [PR #26](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/26) — [`boarding.gd`](../../scripts/gameplay/boarding.gd): server-owned boarding clock; clients pose passengers from it.
- [PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41) — [`integrity.gd`](../../scripts/gameplay/integrity.gd): server-owned integrity sent in whole points.
- [PRs #27](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/27), [#47](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/47), [#60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60) — [`test/net/`](../../test/net/): real-server, two-bot-client network tests.
- [PR #63](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/63) — [`test_catch_up.gd`](../../test/scene/test_catch_up.gd): fix and test for the late-join clock bug.

## Competency Claim #2: Game Systems — Mastered

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** In-flight challenge system: integrity, emergency door, electrical box, toolkit, turbulence, challenge director, loading timer, flight ending.

### Claim

I am claiming **Mastered in Game Systems** for building the in-flight challenges as one system around a shared integrity meter: unfixed problems drain it, and reaching 0 means a crash.

### Technical Approach

Each challenge needs something different (two players, the toolkit, or the cockpit lever), so the crew has to split up ([PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41): integrity, emergency door, electrical box, toolkit).

The [challenge director](../../scripts/gameplay/challenges/challenge_director.gd) picks challenges by weight and ramps from one challenge every 30 s up to four at once every 10 s ([PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42), along with turbulence and the loading timer). I chose this over a scripted sequence, which would be predictable, and over pure randomness, which has no pacing.

### Development and Iteration

The challenges first ran on their own per-challenge timers. I replaced those with the director so pressure could be paced across the whole flight ([PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42)), then added the flight ending ([PR #48](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/48)). A teammate later turned the director's interface into a `Challenge` base class without having to change the director itself.

### Testing and Evaluation

I tested every piece of the system. For example, [`test_toolkit_net.gd`](../../test/net/test_toolkit_net.gd) has a bot client take and return the toolkit and checks that every computer agrees who holds it, and the electrical box's rules are tested offline in [`test_electrical_box.gd`](../../test/scene/test_electrical_box.gd).

### Your Contribution

My commits in PRs #41, #42 and #48. Teammates built cargo, food requests and the rating. Claude (AI) helped me review code, track CI, and suggest improvements to code quality.

### Supporting Evidence

- [PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41) — integrity, emergency door, electrical box, toolkit.
- [PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42) — [`challenge_director.gd`](../../scripts/gameplay/challenges/challenge_director.gd), turbulence, loading timer.
- [PR #48](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/48) — flight ending.

## Competency Claim #3: Game Design Reasoning — Mastered

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** Challenge design, pacing, fail states, loading timer, in-game hints.

### Claim

I am claiming **Mastered in Game Design Reasoning** for the design of the game's challenges, pacing and fail states. The goal is co-op pressure where the crew has to prioritize.

### Technical Approach

Integrity is a hard fail and passenger rating is a soft score, rather than one shared health bar, so players learn "fix the door, the snack can wait." Tasks need two people or a fixed spot, so the crew has to divide up. Pressure ramps over the flight ([PRs #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41), [#42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42)). When the loading timer runs out, the plane takes off with whatever is loaded instead of failing the round ([PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42)), and the flight ends clearly ([PR #48](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/48)).

### Development and Iteration

To make the priorities readable, I added an alert list, hints and loading guidance ([PRs #60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60), [#62](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/62)).

### Testing and Evaluation

While testing, I found it was hard to see things and keep track of everything happening at once.

### Your Contribution

These design decisions and my commits in PRs #41, #42, #48, #60 and #62. Teammates designed cargo and food requests. Claude (AI) helped me review code, track CI, and suggest improvements to code quality.

### Supporting Evidence

- [PR #41](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/41) — integrity as the hard fail state; two-person and fixed-spot tasks.
- [PR #42](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/42) — pressure ramp and the loading timer that takes off instead of failing.
- [PR #48](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/48) — flight ending.
- [PRs #60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60), [#62](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/62) — alert list, hints and loading guidance.

## Competency Claim #4: Design Context — Mastered

**GitHub Username:** [hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)  
**Relevant Game System(s):** Round structure, onboarding, in-game hints.

### Claim

I am claiming **Mastered in Design Context** for shaping the game's round structure and onboarding around its genre and its audience: first-time players at the course festival.

### Technical Approach

Like *Dear Passengers*, Antsy Airlines uses short rounds of simple tasks that pile up. Our audience was first-time festival players with a few minutes each, so I made a round one flight with a clear end: a cinematic, the results screen, then back to the lobby ([PR #48](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/48)). I chose in-game hints over a tutorial level because festival players would not sit through one.

### Development and Iteration

I added in-game hints ([PRs #60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60), [#62](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/62)), and fixed late-join catch-up in [PR #63](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/63).

### Testing and Evaluation

The game was shown at the course festival and is playable on [itch.io](https://rdor.itch.io/antsy-airlines).

### Your Contribution

My commits in PRs #48, #60, #62 and #63. Teammates built the lobby, cutscenes and results screen; Ralph Doria made the web build. Claude (AI) helped me review code, track CI, and suggest improvements to code quality.

### Supporting Evidence

- [PR #48](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/48) — one flight per round with a clear end.
- [PRs #60](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/60), [#62](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/62) — in-game hints in place of a tutorial level.
- [PR #63](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/63) — late-join catch-up.
- [Antsy Airlines on itch.io](https://rdor.itch.io/antsy-airlines) — the playable web build.
