# Web export (browser build)

The same project exports to Windows, macOS, Linux (server) and the Web. Platform differences live in two places:

- `scripts/platform/platform.gd` (`Platform`): `is_web()`, `can_quit()`, page URL params, https or not, and `copy_text()` (in an itch.io iframe the clipboard API is blocked, so it copies through a hidden text box and `document.execCommand("copy")`).
- `scripts/network/net_transport.gd` (`NetTransport`): makes every connection (front desk, rooms, players).

Gameplay code never checks `OS.has_feature("web")` itself.

## Why WebSocket

Browsers can't open UDP or raw TCP sockets, so ENet (UDP) can't work there. Godot's browser build only has
HTTP, WebSocket and WebRTC. All builds therefore connect with WebSocket (TCP) by default, so desktop and browser
players can share the same lobby.

- Desktop can still use ENet with `--transport=enet` (or `ANTSY_TRANSPORT=enet`) for LAN tests. The server
  and every player must then use ENet, and browsers can't join.
- TCP resends lost packets in order, so on a lossy network movement can stutter briefly where ENet would have
  dropped the stale update. That's fine for a 2-4 player co-op game.
- `GAME_VERSION` went to 2 with this change: the old ENet servers and the new builds can't talk to each other.

## Exporting

1. Install the 4.7.2 **Web** export templates (Editor > Manage Export Templates).
2. Project > Export > **Web** preset (already in `export_presets.cfg`): single-threaded (no special headers
   needed), VRAM compression for desktop and mobile, output `exports/web/index.html`.
3. The renderer switches by itself: `rendering/renderer/rendering_method.web` defaults to `gl_compatibility`
   (WebGL 2), while desktop keeps Forward+. Check the look in the editor with the Compatibility renderer
   (Project > Project Settings > Rendering > Renderer), since lighting differs slightly.
4. Test locally: Godot's "Run in browser" button (the Web preset is runnable), or serve the folder with any static
   server. Opening `index.html` from disk doesn't work.

## Hosting the page

- itch.io: zip the contents of `exports/web/` (with `index.html` at the top) and upload it as an HTML game.
  itch.io serves over **https**, so the game must connect with **wss://** (see below).
- Self-hosted over plain **http** (e.g. a static server on the EC2 box): plain `ws://` works, no certificate needed.
- Serve `.wasm` as `application/wasm`. Gzip or Brotli on `.wasm` and `.pck` makes loading much faster.

Pick the server with `?host=` in the page address, e.g. `https://example.itch.io/antsy?host=play.example.com`.
Without it, `HighLevelNetworkHandler.DEFAULT_HOST` is used.

## Secure connections (wss://) for https pages

An https page may only open `wss://` connections (browsers block "mixed content"), and the browser checks the
certificate. That rules out a bare IP address and self-signed certificates. The full setup of the live server
(`play.rdor.net`: Elastic IP, DNS record, certificate, run commands) is in server_export.md. In short:

1. A domain name pointing at the server (e.g. `play.example.com` -> the EC2 Elastic IP).
2. A certificate for it, e.g. Let's Encrypt (`certbot certonly --standalone -d play.example.com`).
3. The server started with the certificate. The front desk passes it on to every room it starts:
   ```
   ./server.x86_64 --headless --server --tls-cert=/etc/letsencrypt/live/play.example.com/fullchain.pem \
       --tls-key=/etc/letsencrypt/live/play.example.com/privkey.pem
   ```
   (or set `ANTSY_TLS_CERT` / `ANTSY_TLS_KEY`). The server refuses to start if it can't read them.
4. Players use `wss://` by default for internet servers (always on an https page), and plain `ws://` for
   localhost and LAN addresses. Override with `--tls` / `--no-tls` (or `ANTSY_TLS=1/0`), e.g. a LAN server
   with a certificate, or a remote server without one.

## Browser limitations to know

- **Mouse lock:** browsers only lock the mouse from a click or key press, so after a scene change the player
  clicks the game once to look around (the camera already locks the mouse on click). Esc is taken by the browser to unlock the mouse, so the first Esc frees the mouse and a second
  one opens the menu.
- **Background tabs:** the browser pauses a hidden tab's game. See "Hidden tabs and rejoining" below.
- **Audio** starts after the first click or key press (browser autoplay rule). Web audio uses "Sample" playback,
  which doesn't support audio effects; positional sounds may sound slightly different.
- **Saves** (`user://player.cfg`, the username) live in the browser's IndexedDB. Private windows forget them.
- **No Quit button** on the web (a tab can't close itself); `Platform.can_quit()` hides it.
- Servers (front desk, rooms) are desktop/Linux only: they start processes and listen on ports.

## Server firewall

Rooms and the front desk now listen on **TCP**: open TCP 42069-42089 in the EC2 security group (UDP is no longer
needed unless you run with `--transport=enet`). See server_export.md.

## Hidden tabs and rejoining

A hidden browser tab (another tab, minimised) pauses the game, but the browser keeps its WebSocket open, so
without help the player would come back out of sync: cutscenes and timers behind everyone else's, and reliable
messages lost if the backlog overflowed `NetTransport.BUFFER_SIZE` / `MAX_QUEUED`. This is how it's handled:

- **Rejoin on return.** `Platform.take_hidden_seconds()` reads how long the page was hidden (a `visibilitychange`
  listener). If it was `HighLevelNetworkHandler.REJOIN_AFTER` (3 s) or more, the player leaves and the title
  screen joins the same lobby again through the front desk ("Catching up: rejoining ABCDE..."). They come back
  as a late joiner, which snaps every system to the server's current state. A lost connection
  (`server_disconnected`) rejoins the same way, once; if that fails, the title screen says why.
- **Nothing is lost.** On joining, the server gives each player a secret rejoin key (`_join_accepted`). Joining
  again with it gets back the same name and spawn slot, drops the old connection if the server hadn't noticed
  it was gone, and restores what systems saved with `HighLevelNetworkHandler.remember()` on `player_left`:
  money and upgrades (`Wallet`), a death in the same flight (`Life`: no reviving by reconnecting) and the flight's
  stats (`FlightResults`: survival time, crates loaded, requests served, fixes). The room remembers the last
  `AWAY_KEEP` players who left.
- **The plane waits.** A living player leaving no longer crashes the plane at once when everyone else is dead:
  `GameLoopManager.crew_grace_seconds` (20 s) gives them time to rejoin.
- **Silent players are dropped.** Every player sends a heartbeat every `HEARTBEAT_SEND` (2 s). The server drops
  anyone it hasn't heard from in `SILENT_DROP` (30 s, `--silent-drop=<s>` for tests), so a tab hidden for a long
  time doesn't block the crew (skip votes, the results screen) or sit frozen in the plane. When the tab comes back
  it rejoins as above.
- Late joins work in every phase: waiting room, loading, takeoff and flight (placed in the cockpit through
  `Airport.respawn_spot`), the landing/crash cinematic (dark transition, counted in the skip vote) and the results.
  `test/net/test_rejoin_net.gd` checks each of these.

Limits: a player who is away at the exact moment the flight ends isn't paid for it (the payout goes to the players
in the room). Hiding the tab for under 3 s isn't resynced: their cutscenes run up to 3 s behind until the next phase.
Singleplayer never rejoins (there is no server to fall behind).

## Known issues

### Network tests flake under load (also on main)

When the machine is busy (editor and browser open alongside the 5-6 headless processes a network test starts),
some `test/net` tests fail without a code cause. Two symptoms, seen while testing the rejoin work (Dec 2026):

- **A bot never loads the lobby:** its state keeps an empty scene and its log never prints "Client mode".
- **The host's start never takes:** bot `a` is the host and sends start, but the room stays in the waiting room
  (phase 0). Seen in detail on `fix/web-tab-resync`. On `main` the cargo tests failed the same way ("did not get
  into the airport"), but the cause there wasn't confirmed.

The cause is unknown, probably timing under load. Killed test processes lose the end of their logs, and each net
run deletes the previous run's folder in `net_tests/`, so read the bots' `.out` files right after a failing run.
Next step: rerun the suite on an idle machine. If it still fails, make the test room log more so the cut-off logs
keep the reason.
