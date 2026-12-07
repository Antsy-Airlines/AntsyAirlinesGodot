# Sound slots

Drop a file named `<slot>.ogg`, `<slot>.wav` or `<slot>.mp3` in this folder and the game plays it; no code
changes. A slot with no file stays silent. `.ogg` wins if more than one exists.

- **Positional** slots play from a spot in the world (3D): keep them mono.
- **UI** slots play flat, the same everywhere: menus, warnings and cinematic hits.
- **Loop** slots repeat until stopped. Cut them to loop cleanly (turning on Loop in the import settings is fine
  too, but not needed).

Every computer plays its own sounds when it shows a result, so all players hear them. A dedicated server plays
nothing.

| Slot | Kind | When it plays |
|---|---|---|
| `food_pickup` | positional | A player takes a meal from the food counter |
| `water_pickup` | positional | A player takes a bottle from the water counter |
| `food_serve` | positional | A player hands a meal to the passenger who asked for it |
| `water_serve` | positional | A player hands water to the passenger who asked for it |
| `food_dropoff` | positional | A meal goes back to the counter (put back, or dropped) |
| `water_dropoff` | positional | A bottle goes back to the counter (put back, or dropped) |
| `request_tick` | positional | Once a second from a passenger in the last 5 s of their food/water request |
| `crate_pickup` | positional | A light crate is picked up |
| `crate_drop` | positional | A light crate is put down |
| `heavy_crate_grab` | positional | The first player grabs one side of a heavy crate |
| `heavy_crate_pickup` | positional | The second player joins in and the heavy crate lifts |
| `heavy_crate_drop` | positional | A heavy crate is put down (or falls when its carriers drift apart) |
| `crate_loaded` | positional | A crate is put down inside the plane (plays with the drop sound) |
| `countdown_beep` | UI | Once a second in the last 10 s of the loading countdown |
| `sliding_door_open` | positional | The airport's automatic glass door slides open (a player walks up) |
| `sliding_door_close` | positional | The airport's automatic glass door slides shut (the last player walks away) |
| `takeoff` | positional | The takeoff starts (on top of the engine start sound) |
| `cabin_noise` | loop | Cabin white noise while the plane is flying (the engines are paused then) |
| `electrical_failure` | positional | The electrical box fails |
| `door_burst` | positional | The emergency door bursts open |
| `turbulence_start` | UI | The plane hits rough air |
| `altitude_switch` | positional | A player takes or lets go of the altitude lever on the cockpit console (turbulence) |
| `passenger_up` | positional | A passenger gets out of their seat on their own (the escort challenge) |
| `passenger_seated` | positional | A led passenger sits back down |
| `challenge_fixed` | positional | The electrical box is repaired, the door is shut, or the turbulence climb is done |
| `integrity_low` | UI | Integrity drops to 25 or below |
| `explosion` | UI | The fireball in the crash cinematic |
| `applause` | UI | The passengers clap when the results show after a safe landing (not after a crash) |
| `results_cash` | UI | The results screen finishes counting up the payout ("ka-ching") |
| `ready_up` | UI | A player presses Back to Lobby on the results screen |
| `ui_click` | UI | Any UI button press (title screen, lobby menu, results, debug panel); hooked up once in `Sfx`, a button with the meta `no_click` stays quiet |
| `skip_vote` | UI | We vote to skip the landing or crash cinematic (Space) |
| `passenger_blip` | 3D (per passenger) | One letter of a passenger's typed speech; replaces the generated blip, pitched per passenger |
| `death` | positional | A player dies in flight (fell out, or touched a spinning propeller) |

Code: `Sfx.play(&"slot", position)`, `Sfx.play_ui(&"slot")`, `Sfx.loop(&"slot", node)` / `Sfx.stop(player)`
(`scripts/audio/sfx.gd`). Add new slots to this table.
