# Singleplayer

Singleplayer runs the multiplayer game code unchanged, with no connection at all.

## How
- The title screen's Singleplayer sets `HighLevelNetworkHandler.is_singleplayer` and loads the lobby scene, which calls `start_singleplayer()`.
- That uses an `OfflineMultiplayerPeer`: no sockets, front desk or server. This computer is peer 1, so it is both the server (`multiplayer.is_server()`) and the only player: a local "listen server".
- We join ourselves through the same `_request_join` a client uses (name check, spawn slot, host). Every server-authoritative path (`_request_*` -> validate -> `_set_*`) then runs locally.

## Why
Any change to multiplayer gameplay applies to singleplayer automatically. There is no second code path to keep in sync.

## Rules that keep it working
- An RPC the server may call on itself (a request from the host, or a server-to-player message) must be `call_local`. Godot refuses a `call_remote` RPC sent to yourself. For real clients `call_local` changes nothing, and `get_remote_sender_id()` is 1 for local calls.
- To ask "is there a screen or speakers?", use `is_server_launch()` (dedicated server), not `multiplayer.is_server()`: the singleplayer server has a player.
- Branch on `is_singleplayer` only for wording and UI, never for game rules.
