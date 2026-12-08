# Sound slots

Drop a file named `<slot>.ogg`, `<slot>.wav` or `<slot>.mp3` in this folder and the game plays it; no code
changes. A slot with no file stays silent. `.ogg` wins if more than one exists.

- **Positional** slots play from a spot in the world (3D): keep them mono.
- **UI** slots play flat, the same everywhere: menus, warnings and cinematic hits.
- **Loop** slots repeat until stopped. Cut them to loop cleanly (turning on Loop in the import settings is fine
  too, but not needed).

Every computer plays its own sounds when it shows a result, so all players hear them. A dedicated server plays
nothing.

| Slot | Kind | When it plays | Status |
|---|---|---|---|
| `food_pickup` | positional | A player takes a meal from the food counter | real (`clothes_rustle`) |
| `water_pickup` | positional | A player takes a bottle from the water counter | real (`clothes_rustle`) |
| `food_serve` | positional | A player hands a meal to the passenger who asked for it | real (`task_completed`) |
| `water_serve` | positional | A player hands water to the passenger who asked for it | real (`task_completed`) |
| `food_dropoff` | positional | A meal goes back to the counter (put back, or dropped) | real (`clothes_rustle`) |
| `water_dropoff` | positional | A bottle goes back to the counter (put back, or dropped) | real (`clothes_rustle`) |
| `request_tick` | positional | Once a second from a passenger in the last 5 s of their food/water request | no file (silent) |
| `request_failed` | positional | A passenger's food/water request runs out unserved (from the passenger) | real (`task_failed`) |
| `crate_pickup` | positional | A light crate is picked up | real (`clothes_rustle`) |
| `crate_drop` | positional | A light crate is put down | real (`wood_crate_drop`) |
| `heavy_crate_grab` | positional | The first player grabs one side of a heavy crate | real (`clothes_rustle`) |
| `heavy_crate_pickup` | positional | The second player joins in and the heavy crate lifts | real (`clothes_rustle`) |
| `heavy_crate_drop` | positional | A heavy crate is put down (or falls when its carriers drift apart) | real (`metal_crate_drop`) |
| `crate_loaded` | positional | A crate is put down inside the plane (plays with the drop sound) | no file (silent) |
| `countdown_beep` | UI | Once a second in the last 10 s of the loading countdown | no file (silent) |
| `sliding_door_open` | positional | The airport's automatic glass door slides open (a player walks up) | real (`sliding_door_open`) |
| `sliding_door_close` | positional | The airport's automatic glass door slides shut (the last player walks away) | real (`sliding_door_close`) |
| `takeoff` | UI | The takeoff starts; flat because the chase camera is far from the plane, and fades out when a crew skip jumps past the takeoff | real (`takeoff`) |
| `cabin_noise` | loop | Cabin white noise while the plane is flying | real (`airplane_white_noise_loop.ogg`, imported with Loop on) |
| `electrical_failure` | positional | The electrical box fails | real (`short_circuit`) |
| `electrical_repair` | loop | Crackling at the electrical box while a player repairs it with the toolkit (stops on pause, fix or reset) | real (`electricity_sound`) |
| `toolkit_pickup` | positional | A player takes the toolkit from its spot | real (`clothes_rustle`) |
| `toolkit_dropoff` | positional | The toolkit goes back on its spot (put back, dropped, or its holder left) | real (`clothes_rustle`) |
| `door_burst` | positional | The emergency door bursts open | no file (silent) |
| `turbulence_start` | UI | The plane hits rough air | no file (silent) |
| `altitude_switch` | positional | A player takes or lets go of the altitude lever on the cockpit console (turbulence) | temporary lever copy |
| `passenger_up` | positional | A passenger gets out of their seat on their own (the escort challenge) | no file (silent) |
| `passenger_seated` | positional | A led passenger sits back down | no file (silent) |
| `challenge_fixed` | positional | The electrical box is repaired, the door is shut, or the turbulence climb is done | real (`task_completed`) |
| `integrity_low` | UI | Integrity drops to 25 or below | real (`task_failed`) |
| `explosion` | UI | The fireball in the crash cinematic (over `crash_impact`, 4 dB quieter; not when a crew skip jumps past it, and fades out on a skip) | real (`explosion_8_bit`) |
| `plane_impact` | UI | The landing cinematic: starts on its first frame (like the takeoff roar) and ends as it fades to black; not when a crew skip already reached the end, and fades out on a skip. 7.33 s (the landing's length): the start of the clip, 0.4 s fade-in, 0.15 s fade-out | real (`landing_or_crash`, trimmed) |
| `crash_impact` | UI | The crash cinematic: starts on its first frame and ends as it fades to black (the `explosion` comes in at the fireball); not when a crew skip already reached the end, and fades out on a skip. 6.67 s (the crash's length): the start of the clip, 0.4 s fade-in, 0.15 s fade-out | real (`landing_or_crash`, trimmed) |
| `applause` | UI | The passengers clap when the results show after a safe landing (not after a crash) | no file (silent) |
| `flight_success` | UI | Stinger when the results show after a safe landing (with the applause) | real (`flight_success`) |
| `flight_fail` | UI | Stinger when the results show after a crash | real (`flight_fail`) |
| `results_cash` | UI | The results screen finishes counting up the payout ("ka-ching") | no file (silent) |
| `ready_up` | UI | A player presses Back to Lobby on the results screen | no file (silent) |
| `ui_click` | UI | Any UI button press (title screen, lobby menu, results, debug panel); hooked up once in `Sfx`, a button with the meta `no_click` stays quiet | real (`ui_interact`) |
| `skip_vote` | UI | We vote to skip the landing or crash cinematic (Space) | no file (silent) |
| `passenger_blip` | 3D (per passenger) | One letter of a passenger's typed speech; replaces the generated blip, pitched per passenger | no file: uses the blip generated in code (add a file here to replace it) |
| `death` | positional | A player dies in flight (fell out, or touched a spinning propeller) | no file (silent) |

Status: "no file (silent)" slots have no sound yet; drop a file in to give them one. A "temporary lever copy" slot
still holds a copy of `assets/plane/Sounds/mechanical_lever.mp3`; replace the file to give it its real sound.

Code: `Sfx.play(&"slot", position)`, `Sfx.play_ui(&"slot")`, `Sfx.loop(&"slot", node)` / `Sfx.stop(player)`;
stop or fade a kept one-shot player with `Sfx.stop_if_playing(player, &"slot")` / `Sfx.fade_out(player, &"slot", seconds)`
(`scripts/audio/sfx.gd`). Add new slots to this table.
