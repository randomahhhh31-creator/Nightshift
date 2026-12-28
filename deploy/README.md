# Optional servers

Nothing here is needed to play or build. Direct rooms use a public MQTT server for setup and public STUN servers. These two containers replace the shared signaling server and add a relay for networks that block direct play. They were started and stopped locally. They have not been deployed.

1. Copy `example.env` to `.env` and set each value. Use a long random password. Git ignores the file.
2. **Signaling**: `docker compose --profile signaling up -d`. It listens on 127.0.0.1:9001. Put a TLS reverse proxy in front and forward `wss://<domain>/mqtt`. Room contents are encrypted with the room code, but anyone can use an anonymous server, so add rate limits at the proxy.
3. **TURN**: `docker compose --profile turn up -d`. Open UDP 3478 and UDP 49160–49200 in both the cloud firewall and the server's own firewall. On a cloud server with a private address, set `TURN_PUBLIC_IP` to `public/private`.
4. Test on two computers before changing any default. In each player's `user://network.cfg`:

```ini
[network]
broker="wss://<domain>/mqtt"
turn="turn:<domain>:3478"
turn_user="..."
turn_password="..."
```

Before shipping TURN to everyone, replace the fixed password with short-lived credentials (`--use-auth-secret` in coturn) issued by a small authenticated endpoint. A password inside a game build is public. TURN is used only when no direct path works. It does not hide addresses in this build, because the upstream extension does not expose relay-only mode.

Rough traffic per relayed guest, from measured game traffic: 14–26 kB/s down and about 3–8 kB/s up, so about 0.1 GB per guest-hour.
