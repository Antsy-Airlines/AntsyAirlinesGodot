# Deploying the game server on AWS EC2

How the live server at `play.rdor.net` is set up: EC2 instance, fixed IP, domain, certificate, export, upload, run.
Every build (Windows, macOS, browser) connects with WebSocket over TCP; internet servers use encrypted `wss://`,
which needs a domain and a certificate. See WEB_EXPORT.md for the browser build itself.

## 1. EC2 instance
1. Launch an Ubuntu EC2 instance (ensure there's enough compute; the AWS docs walk through it).
2. Security group, inbound rules, source 0.0.0.0/0:
   - **TCP 42069-42089**: the front desk (42069) and the lobby rooms (42070-42089).
   - **TCP 80**: Let's Encrypt checks it when it issues and renews the certificate. Keep it open.
   - **TCP 22**: SSH.
   - UDP is no longer needed (only with `--transport=enet`).

## 2. Fixed IP (Elastic IP)
A normal public IPv4 changes every time the instance is stopped and started. An Elastic IP stays the same.
1. EC2 console > Network & Security > **Elastic IPs** > **Allocate Elastic IP address**.
2. Select it > Actions > **Associate Elastic IP address** > Resource type: Instance > pick the server > Associate.
3. Check: the instance's details now show the IP under both "Elastic IP addresses" and "Public IPv4 address".
   Allocating alone is not enough: an unassociated Elastic IP shows "-" on the instance (and is billed anyway).

Cost: AWS bills every public IPv4 the same small hourly rate, Elastic or not. An Elastic IP kept while the
instance is stopped is still billed.

## 3. Domain record
In Porkbun (rdor.net) > DNS, add an **A record**: host `play`, answer = the Elastic IP. Subdomains are free and
don't affect the website on the main domain.
- Check from your PC: `nslookup play.rdor.net` returns the Elastic IP.
- If the domain's DNS is managed elsewhere (e.g. Cloudflare), add the record there, as "DNS only" (not proxied):
  Cloudflare's proxy doesn't forward ports 42069-42089.
- `DEFAULT_HOST` in `scripts/network/high_level_network_handler.gd` is `play.rdor.net`. Using the name instead of
  the IP means an IP change only needs this DNS record updated, not a new game build.

## 4. Certificate (once, on the server)
SSH in: `ssh -i antsy-airlines-key.pem ubuntu@play.rdor.net`
```
sudo apt install certbot
sudo certbot certonly --standalone -d play.rdor.net
```
Answer the prompts: a real email (for renewal warnings), Y to the terms, either for the EFF list. Success ends with
"Successfully received certificate" and files in `/etc/letsencrypt/live/play.rdor.net/`.

The files there belong to root, so copy them where the game can read them (two commands):
```
sudo cp /etc/letsencrypt/live/play.rdor.net/{fullchain,privkey}.pem ~/
sudo chown ubuntu ~/fullchain.pem ~/privkey.pem
```
(`{fullchain,privkey}` is shell shorthand for both files; type it as is.) `ls -l ~/*.pem` should list both.

**Renewal:** certbot renews automatically before expiry (the first one expires 2027-03-10), but the game only reads
the files when it starts. After each renewal, repeat the two copy commands and restart the server.

## 5. Export the server (on your PC)
1. Export from the branch/checkout that has the version you want to run.
2. Project > Export > **Linux** preset.
3. Resources tab: **"Export all resources in the project"**, NOT "Export as dedicated server" (that one makes the
   server crash with a segmentation fault on the instance).
4. Export Project. You get `<server_name>.x86_64` and `<server_name>.pck`.

## 6. Upload (from your PC)
```
scp -i antsy-airlines-key.pem <server_name>.* ubuntu@play.rdor.net:~/
```
Both the `.x86_64` and the `.pck` are needed; the wildcard sends both.

## 7. Run (on the server)
Stop the old server first (Ctrl+C in its terminal, or `pkill -f x86_64`). Then:
```
chmod +x <server_name>.x86_64
./<server_name>.x86_64 --headless --server --tls-cert=$HOME/fullchain.pem --tls-key=$HOME/privkey.pem
```
Without the two `--tls-*` arguments the server only speaks plain `ws://`, and players (who use `wss://` for
`play.rdor.net`) can't connect. The front desk passes the certificate on to every room it starts.

To skip typing them, save this as `~/start.sh`, run `chmod +x ~/start.sh` once, then start with `~/start.sh`:
```
#!/bin/sh
cd ~ && ./<server_name>.x86_64 --headless --server --tls-cert=$HOME/fullchain.pem --tls-key=$HOME/privkey.pem
```
(Or set `ANTSY_TLS_CERT` / `ANTSY_TLS_KEY` in `~/.bashrc`.) To keep it running after you log out, start it inside
`tmux` or `screen`.

## 8. Check it works
1. **Server log:** `[desk] front desk listening on WebSocket (TCP) port 42069`. If it can't read the certificate it
   logs "Couldn't load the TLS certificate" and quits.
2. **On the server:** `ss -tlnp | grep 4206` lists port 42069 (and a room port once a lobby exists).
3. **From your PC (PowerShell):** `Test-NetConnection play.rdor.net -Port 42069` gives `TcpTestSucceeded : True`.
   If not, check the security group and the DNS record.
4. **Certificate:** `curl -v https://play.rdor.net:42069` shows the TLS handshake and `play.rdor.net` in the
   certificate (the request itself then fails, which is fine: it isn't a web page).
5. **Desktop:** Multiplayer > Create lobby. The front desk log shows `starting room ... ready`.
6. **Browser:** run the web build (editor "Run in browser", or the itch.io page) > Multiplayer > Join with that
   code. Both players should see each other in the lobby. Then the other way round: create in the browser,
   join from desktop. Start a flight to check gameplay syncs.
7. **If the browser can't connect:** F12 > Console in the browser shows the WebSocket error (certificate, refused,
   timeout). Room logs on the server: `~/.local/share/godot/app_userdata/Antsy Airlines/logs/room_<CODE>.log`.

Builds and servers must share `GAME_VERSION` (3 since heartbeats and rejoin keys; 2 was the WebSocket change).
After pulling a version bump, redeploy the server and re-export the Windows, macOS and web clients together.
