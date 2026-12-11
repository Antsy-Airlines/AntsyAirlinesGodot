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
| Browser-playable game (itch.io) | [Play Antsy Airlines](https://rdor.itch.io/antsy-airlines) |
| Gameplay trailer | [Watch the gameplay trailer on YouTube](https://www.youtube.com/watch?v=lGXAphr3euA) |
| Press kit / public media page | [Antsy Airlines on itch.io](https://rdor.itch.io/antsy-airlines) — game description, visuals, and trailer |
| Project proposal / initial plan | [Initial plan](docs/initial-plan.pdf) |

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
| Carry an out-of-seat passenger back | Hold left click near the passenger to pick them up, carry them to the big red marker over their seat and let go (see [PR #45](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/45)) |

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

Create a room in one client, join with its code in the other, and start from the host. If `godot` is not available on the command line, use the full path to the Godot executable. The local front desk uses TCP port `42069` (WebSocket) and allocates room ports. Every build, including the browser one, connects with WebSocket; see `docs/production-notes/WEB_EXPORT.md` for exporting and hosting the Web build.

# External Code, Ideas, and Structure

This section identifies software, assets, outside guidance, and assisted work used in the project. The listed dependencies and author credits must remain separate from original team contributions.

| External source or tool | How it was used | Source / license information |
| --- | --- | --- |
| **Godot Engine 4.7.2** | Game engine, 3D scenes, scripting, animation, input, networking, camera and UI systems | [Godot](https://godotengine.org/) — MIT license |
| **GdUnit4 6.2.0** | Automated Godot unit, scene and network test suites in `test/` | [GdUnit4](https://github.com/MikeSchulze/gdUnit4) — [MIT license](addons/gdUnit4/LICENSE) (bundled version in `addons/gdUnit4/plugin.cfg`) |
| **Airport and airplane/environment assets** | External airport, environment and aircraft resources used in gameplay scenes; the repo's [airport PR #5](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/pull/5) refers to an *Airport Pack Total* asset | Airport Pack Total by assetfactory (Sketchfab Standard license), credited in [docs/external-assets.md](docs/external-assets.md). The airplane model was made by Ralph Doria for this project, so it has no external license. |
| **External asset credits** | Sources for downloaded 3D models and the recorded sound sources | [docs/external-assets.md](docs/external-assets.md) (model creators and licenses; sound-source playlist) |
| **Tutorials, reference implementations and technical guidance** | References used during development | [Godot Multiplayer Tutorial: The Quick and Easy High-Level API](https://www.youtube.com/watch?v=YnfsyZJRsL8&t=2s) informed the first `high_level_network_handler.gd` ([initial commit](https://github.com/Antsy-Airlines/AntsyAirlinesGodot/commit/dd8c4e0)); [Character modeling for beginners - Blender](https://www.youtube.com/watch?v=O6HQhs-gk50&t=543s) was used by Ralph for the low-poly character. |
| **Generative AI assistance** | Assistance with some scene/script generation, installation helpers, test scaffolding and documentation drafts | See the [individual contribution and competency records](#team-member-contributions) for member-specific disclosure and scope. |

Game-specific design ideas, architecture, and existing team code must not be represented as independently implemented by a member who only integrated, reviewed, or tested them. The individual sections below distinguish those contributions.

# Team Member Contributions

Each member's contributions and competency claims are in their own doc under `docs/contributions/`.

## Pranav Kapoor — GitHub: [@PranavKapoor123](https://github.com/PranavKapoor123)

**Main Role:** Level & World Designer  
**Sub-Role:** Gameplay Testing

**Contributions and competency claims:** [docs/contributions/pranav-kapoor.md](docs/contributions/pranav-kapoor.md)

## Kushagra Sehgal — GitHub: [@ks18062006](https://github.com/ks18062006)

**Main Role:** User Interface & Input  
**Sub-Role:** Player Onboarding & Tutorial Design

**Contributions and competency claims:** [docs/contributions/kushagra-sehgal.md](docs/contributions/kushagra-sehgal.md)

## Hishaan Rajwani — GitHub: [@hrajwani-ucdavis](https://github.com/hrajwani-ucdavis)

**Main Role:** Gameplay Programming  
**Sub-Role:** Multiplayer Networking

**Contributions and competency claims:** [docs/contributions/hishaan-rajwani.md](docs/contributions/hishaan-rajwani.md)

## Ralph Doria — GitHub: [@ralphDoria](https://github.com/ralphDoria)

**Main Role:** Network Programmer  
**Sub-Role:** UX Programmer

**Contributions and competency claims:** [docs/contributions/ralph-doria.md](docs/contributions/ralph-doria.md)

## Aseel Lakadia — GitHub: [@aseel332](https://github.com/aseel332)

**Main Role:** Game Systems Designer  
**Sub-Role:** Network & Gameplay Programming

**Contributions and competency claims:** [docs/contributions/aseel-lakadia.md](docs/contributions/aseel-lakadia.md)
