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
- **Background tabs:** the browser pauses a hidden tab. See Known issues.
- **Audio** starts after the first click or key press (browser autoplay rule). Web audio uses "Sample" playback,
  which doesn't support audio effects; positional sounds may sound slightly different.
- **Saves** (`user://player.cfg`, the username) live in the browser's IndexedDB. Private windows forget them.
- **No Quit button** on the web (a tab can't close itself); `Platform.can_quit()` hides it.
- Servers (front desk, rooms) are desktop/Linux only: they start processes and listen on ports.

## Server firewall

Rooms and the front desk now listen on **TCP**: open TCP 42069-42089 in the EC2 security group (UDP is no longer
needed unless you run with `--transport=enet`). See server_export.md.

## Known issues

### Tabbing out of the browser desyncs that player (new since the move from UDP to TCP)

**What happens:** a browser player who switches tab (or minimises the browser) freezes, because the browser pauses
a hidden tab's game loop. When they come back, their game state and cutscenes no longer match everyone else's
(e.g. still in a cutscene the others finished, or a phase behind).

**Why it's new:** with ENet (UDP), a client that went quiet was dropped after 20-40 s (`DROP_AFTER_MIN/MAX`) and
sent back to the title screen; rejoining with the code made them a late joiner, which snaps to the server's current
state (`_request_state` / `_apply_state`). They lost their place, but never ran out of sync.
Over WebSocket (TCP) the connection never times out: the browser keeps the socket open while the tab is hidden,
so the player is never dropped and never resynced. When the tab comes back, the game resumes from where it
froze and works through whatever arrived meanwhile in one go: cutscenes and timers that are animated locally
start late, and if the backlog overflowed the WebSocket buffers (`NetTransport.BUFFER_SIZE`, `MAX_QUEUED`),
some reliable messages are lost entirely. Desktop builds aren't affected: they keep running in the background.

**Likely fix:** detect the return from a long pause on the web (a big frame delta or the page's
`visibilitychange` event) and resync: either rerun the late-joiner path (every system's `_request_state`, and
cutscenes jump to the current phase), or, as a quick stopgap, have the server drop players that stay silent
too long, like ENet did, so they rejoin fresh.
