# Nightshift network security and performance review

## Direct rooms (branch network/webrtc-p2p, 2026-12-28)

Not released. Real homes, phones and browsers are untested. Design and settings are in [p2p/README.md](p2p/README.md). Everything below this section describes 1.8.0, whose relay rooms and custom UDP duel remain only for old codes and for hosts who set `transport=legacy`.

### What changed for security

- **Addresses.** Everyone in an online room can learn the host's public IP address, and the host learns every guest's. Guests do not connect to each other, and the game does not send them each other's addresses. Setup messages share keys made from the room code, though, so someone in the room with a modified client could read them. The game explains this once before the first online room. This replaces the relay-only grids and the per-duel confirmation, by owner decision. No address is published to the online list or written to reports. The STUN and signaling operators see the addresses that contact them, as before.
- **Local addresses.** Connection candidates can include private LAN addresses, sent only inside the encrypted setup messages, so players on one network can connect.
- **Signaling.** Setup messages use AES-CBC with HMAC-SHA256 and separate keys per direction, derived from the room code. They authenticate the DTLS certificate fingerprints, so the public server cannot insert itself. Anyone who has the code can imitate the host or a guest during setup, as in 1.8.0. Room codes hold 80 random bits.
- **Gameplay.** DTLS encrypts all game traffic. The connection identifies the sender. Guests cannot speak for one another. Reconnecting needs a secret that only that guest and the host hold.
- **Host authority.** Guests send steering, throttle, target and trigger input. The host runs one input per tick, so faster sending gives nothing, and it applies its own limits for ammunition, locks and cooldowns.
- **Limits.** Per connection: 500 packets/s, 400 kB/s, 512 queued packets. Reliable messages that the host repeats to everyone: 12/s in Racing, 6/s in Air. New connection attempts: 4/s. Size, count, range and finite-number checks run on every packet. These limits do not stop someone who knows an address from flooding the internet connection behind it.
- **Library.** Pinned upstream binaries, verified at download and again before loading. The Windows game unpacks the DLL to its profile folder. Another program running as the same user could already change the game itself.
- **No silent fallback.** If no direct path exists, joining fails after about 20 seconds with an explanation. Gameplay never moves to MQTT.

### Measurements

All runs used the real games in separate processes, with both ends driving themselves for 20 s. *Simulated* means Linux network namespaces with NAT and netem on one computer. *Live* means the public broker from one connection in India, with both players on the same computer. No row involves a second home.

Racing, one guest. "Other cars" compares the two computers' pictures of the same car at the same race time.

| Path | RTT ms p50 | Update gap ms p50 / p95 | Age of host state ms p50 / p95 | Other cars differ m p50 / p95 / p99 |
|---|---|---|---|---|
| 1.8.0 relay, live | 567 | 67 / 466 | 351 / 701 | 0.045 / 0.48 / 0.76 |
| 1.8.0 relay, simulated distance and broker cap | 350 | 67 / 400 | 245 / 546 | 0.058 / 0.47 / 0.81 |
| Direct, simulated 50 ms | 66 | 17 / 17 | 50 / 50 | 0.014 / 0.08 / 0.12 |
| Direct, simulated 60 ms, 8 ms jitter, 2% loss | 83 | 17 / 34 | 50 / 67 | 0.021 / 0.10 / 0.17 |
| Direct, simulated 150 ms, 10 ms jitter, 3% loss | 166 | 17 / 34 | 95 / 112 | 0.045 / 0.22 / 0.41 |
| Direct, simulated 50 ms, 1% loss, 4 guests | 66 | 33 / 50 | 58 / 75 | 0.019 / 0.17 / 0.63 |

RTT includes waiting for the next frame at both ends, about 17 ms. The guest's own car needed a median correction of 0.00 m and at most 0.05 m on the direct paths with one guest and no TURN.

Air, a cannon chase. "Target error" is how far the jet a guest aims at is from where the host has it when that input runs.

| Path | Target error m p50 / p95 | Own jet error m p50 / p95 | Rounds hit |
|---|---|---|---|
| 1.8.0 duel, simulated 50 ms | 29.7 / 56.6 | 42.0 / 71.7 | 31 of 41 |
| Direct, simulated 50 ms | 0.05 / 0.12 | 0.001 / 0.001 | 44 of 44 |
| Direct, simulated 60 ms, 8 ms jitter, 2% loss | 0.07 / 0.14 | 0.001 / 0.015 | 43 of 43 |
| Direct, simulated 150 ms, 10 ms jitter, 3% loss | 0.14 / 0.34 | 0.001 / 0.004 | 44 of 44 |

A test pilot fires only when lined up, so the hit counts compare networking, not players. The 1.8.0 guest also lacked the small cannon assist the host had. Direct rooms give it to both.

Setup, simulated: a guest joins in 0.9–1.4 s on clean paths and 2.3–2.8 s at 150 ms with 3% loss. Live signaling took 2.3 s. Two routers that use a new port per destination fail without TURN and connect with it. Blocked UDP fails with the same message. A 3 s outage continues on the same connection. After a 9 s outage play resumed about 4 s after the network returned.

Traffic: Racing host to one guest 23 kB/s with two AI, about 14 kB/s per guest at 30 Hz with four guests. Each guest sends about 3 kB/s. Physics time stayed near 1–1.4 ms per frame in Air. Late in a long outage the pictures differ by tens to hundreds of metres until play resumes.

## 1.8.0 review

The room privacy changes reviewed here (Racing 5299f24 → cf8ad19, Air 1388231 → 88d3801) shipped in Racing and Air 1.8.0. The backend change is not deployed. No paid services are used. Play with trusted participants. Public matchmaking is not implemented. The global directory is a discovery surface.

## Root cause: relay latency and apparent loss (measured 2026-12-28)

Measured from one Wi-Fi connection in India, using `relay_probe_test.gd` with the real room codec, synthetic rooms and both ends on one clock. No remote player took part.

**1. The broker discards messages above about 10 per second per sending client.** This explains the high "loss". The cap is observed behavior. EMQX publishes no figure for it.

| Sent per second by host | Snapshots delivered | One-way p50 / p99 ms | Probes unanswered |
|---|---|---|---|
| 5 snapshots + 1 reply | 125/125 | 173 / 173 | 0/25 |
| 7 + 1 | 175/175 | 166 / 166 | 0/25 |
| 8 + 1 | 200/200 | 166 / 173 | 2/25 |
| 12 + 0.2 | 230/300 | 173 / 173 | 3/5 |
| 15 + 2 (current grid) | 357/600 | 173 / 180 | 47/80 |
| 20 + 2 (old relayed duel) | 238/500 and 237/500 | 173 / 180 | 38/50 and 37/50 |
| 30 + 2 | 248/750 | 173 / 180 | 48/50 |

- Payload size does not matter. At 15 Hz, 8 floats delivered 239/375 and 440 floats 238/375. The cap is per sender: four guests at 8.5/s each delivered 800/800 inputs to one host.
- Surviving messages were not late, no probe reply arrived after the 1.8 s expiry, and local queues and rate limiters stayed at zero. That rules out retransmission, queuing and client-side limits here. The same codec at 30 Hz through the offline forwarder delivered 150/150.
- The 27 December reports match. Both ends show 0% median timeout in menus, and 68% (guest) and 73% (host) while racing, with about 350 ms RTT throughout. Guest update gaps had a 683 ms median. The 20 Hz probe reproduced 74–76% timeouts and 655 ms gaps.
- Dropped messages include ones the grid treats as reliable: roster, countdown, chat, recovery, room exit and results. QoS is 0, so nothing is resent by MQTT. Some of these repeat on a timer. Guests also send on every input change, so analog steering can exceed the cap alone.

**2. The broker is far away.** `broker.emqx.io` resolves to one server in Ireland and one in Oregon. Players may land on either.

| Path | Measured RTT ms |
|---|---|
| TCP to Mumbai / Hyderabad AWS | 38 / 40 |
| TCP to broker, Ireland / Oregon | 171 / 277 |
| Player to player, both Ireland | 340–352 |
| Player to player, both Oregon | 559 |
| Player to player, one on each | 580 |

This is distance. Client tuning cannot bring this path to 60–150 ms.

**3. TCP head-of-line blocking is real but secondary.** Linux netem, 700-byte updates at 15 Hz for 50 s:

| RTT, injected loss | TCP one-way p50 / p95 / p99 / max ms | UDP p50 / p99 ms, delivered |
|---|---|---|
| 40 ms, 1% | 20 / 20 / 127 / 194 | 20 / 21, 740/750 |
| 40 ms, 3% | 20 / 60 / 212 / 374 | 20 / 20, 728/750 |
| 340 ms, 1% | 170 / 311 / 537 / 604 | 170 / 171, 741/750 |
| 340 ms, 3% | 170 / 577 / 725 / 985 | 170 / 170, 730/750 |

**4. The 6000 ms report is not reproduced.** Racing discards probe replies after 1800 ms, so its RTT display cannot show it. Its update-gap field can, and recorded 9084 and 8083 ms. Air keeps the last ten direct-path probes, sent up to 1 s apart while disconnected, so its PING can show several seconds. A screenshot or CSV naming the game and field is needed.

**Connection setup.** The broker closed 2 of about 39 connections during the TLS handshake. The tests opened several at once, so normal use may differ. The game does not retry and shows "Relay offline".

**Main thread.** Probe runs peaked at 7–13 ms per headless frame. The recorded races show a 17 ms frame time in sampled rows and one 134 ms maximum. Neither explains sustained loss.

**Direct path.** No WAN test between two homes exists. This connection keeps one port mapping across three STUN servers and has IPv6, which favors direct play. The other player's network matters equally.

### Broker access
An anonymous client in a throwaway namespace could subscribe with a wildcard, see another client's topic and publish into it. Outsiders can therefore find active room topics, observe timing and size, and send junk. They cannot read or forge messages without the invite. Junk consumes the shared receive budget before authentication, so a flood can starve a room. Any invite holder can impersonate the host or another grid driver.

### Options
| Option | Expected effect | Cost and gaps |
|---|---|---|
| A. Pace each client to 8 messages/s on the broker, reliable messages first | Removes the cap drops. RTT stays 340–580 ms | Client-only, small. Snapshots at about 6–7 Hz. Needs a gameplay test |
| B. Relay-only UDP through TURN ([Cloudflare](https://developers.cloudflare.com/realtime/turn/) or [coturn](https://github.com/coturn/coturn)) | Hides peer IPs and avoids head-of-line blocking. Cloudflare STUN from here: 50 ms median RTT, 266 ms max, served near Hyderabad. Rough estimate 60–110 ms between Indian players, not measured | Cloudflare lists 1000 GB/month free, then $0.05/GB. Needs an owner account, a hard usage stop and a small credential endpoint. Host upload grows with each guest |
| C. Own MQTT broker in India with room ACLs | Small code change, no cap, about 80 ms estimated | Needs a host. Keeps TCP stalls |

Recommended: A as a stopgap, then a two-player prototype of B against a local coturn before any account is created. Keep relay failure closed, with no direct fallback. Godot's [webrtc-native](https://github.com/godotengine/webrtc-native) supports TURN and is prebuilt, but does not expose relay-only mode. Its underlying libdatachannel does, so it needs a small patched build. The alternative is a minimal TURN client carrying the existing encrypted packets.

Rerun: `godot --headless --max-fps 250 --script relay_probe_test.gd -- routes=dns,dns hz=15 secs=25`. This uses the live broker, so keep it short.



```mermaid
flowchart TD
  R[Racing] -->|signed HTTPS| API[Account and leaderboard service]
  A[Air] -->|signed HTTPS| API
  R -->|signed presence and encrypted invites| M[Public EMQX broker over WSS]
  A -->|separate Air topics| M
  R -->|Host 12 or directory invitation| G[Grid host and guests]
  G <-->|all grid traffic| M
  R -->|explicit confirmation| D[Private duel]
  A -->|trusted pilot warning| D
  D <-->|room signaling and control| M
  D -->|IPv4 mapping| S[Google STUN]
  D <-->|direct encrypted UDP including global IPv6 where available| P[Other player]
  R -->|explicit LAN| L[ENet on selected private IPv4]
  A -->|explicit LAN| L
```

### Exposure and controls

- Racing duel.gd, grid_room.gd, paddock.gd and social.gd. Previously inviting a driver from the public list created a direct duel. It now creates a FA12 relay-only grid, also suitable for two. Manual Duel and incoming direct codes require confirmation before connecting. The debug loopback test path is separate. Grid rooms never initiate discovery, reject direct negotiation and UDP, and fail closed when the broker fails. Existing clients can still create direct invites. Treat the code as a bearer secret.
- Air network/session.gd, network/friends.gd and ui/panel.gd. Online duels require direct UDP. Friend and multiplayer UI warn about IP sharing. No protected Air internet mode. A separate explicit LAN path can host 12 pilots. Neither game should offer automatic public pairing on the direct path.
- Both direct_path.gd copies use IPv4 STUN and optionally a global IPv6 address. Mapping and candidate offers travel inside encrypted room messages. The peer learns public IP and port. The service operator and STUN provider see source addresses. Global IPv6 can identify a device. No automatic forwarding. NATs that change mapping per destination, blocked UDP, CGNAT or lack of hairpin can prevent direct connection. WSS grids need outbound TCP only. Racing direct waits for UDP and ends a race after prolonged interruption. Air can continue an established direct path after signaling failure. Neither current duel implementation falls back to broker gameplay. Older releases did.
- LAN. Previously Racing advertised arbitrary interfaces and accepted any encoded IPv4. Air admitted clients by address alone. Both now bind a selected private IPv4 and check peer scope. Headless hosting uses loopback. Racing retains the 32-bit nonce in a 16-hex invite including reversible IP, with connection throttling. Changing adapter regenerates the code. Air requires a 96-bit random ticket appended to the private address in the invite, presented on guest packets. No confidentiality or cryptographic peer identity on LAN. A local observer can reuse the ticket during admission. Use a trusted network. Hosts close new admission after ten minutes, existing play can continue. Expiry is local to the host, not broker-enforced revocation.
- Directory and logs. Signed public presence exposes stable IDs, nicknames and game records. Invites encrypt the code for the recipient. No automatic candidate or LAN-address field found in public presence. Players can type identifying data into chat or names. Racing CSV has endpoint service name, route, timing and candidate-presence flags only. Never share codes, clipboard contents, screenshots of the lobby, identity key files, .testinvite or entire user profiles. No provider-side log access was available.

### Ports and Docker

| Path | Local binding or destination | Purpose |
|---|---|---|
| Racing LAN host | UDP 31846 selected IPv4 | ENet room |
| Air LAN host | UDP 27467 selected IPv4 | ENet room |
| LAN guests | ephemeral UDP | ENet return traffic |
| Trusted duel only | OS-selected UDP on IPv4 wildcard and optionally IPv6 wildcard | peer traffic and NAT probes, open during session |
| STUN | outbound UDP 19302 stun.l.google.com | IPv4 mapping |
| EMQX | outbound TLS TCP 8084 broker.emqx.io/mqtt | presence, signaling, control, grid data |
| Account API and updater | outbound HTTPS TCP 443 | accounts, records and GitHub downloads |
| Offline benchmark | random TCP 127.0.0.1, loopback UDP | temporary socket fixture |

Dockerfile has no EXPOSE, daemon or port publication. docker ps showed no running published services. Build inputs are allowlisted, tests, local profiles, backend, keys and build outputs excluded. Export steps have network disabled. No Docker change needed. No system firewall or router change. The backend test uses in-memory SQLite without a listener. Keep development binds on loopback. Scope any LAN firewall permission to a trusted subnet. No host-wide port scan was performed.

### Integrity, rate limits and residual risk

- room_relay.gd in each repo retains existing Godot AES-CBC and HMAC-SHA256 with separate directional keys and random IVs. Tag checked before decryption. WSS adds transport TLS. Keys derive from random invite codes, 96 bits for duels and 80 random bits for grids. This is an existing application protocol without an independent security review. No new cipher or key scheme. Room membership does not prove account identity. Code holders share secrets and can impersonate roles or other grid IDs. Generate a fresh room after disclosure.
- Sequence rejection applies within a session, per sender for grids and with a 64-position reorder window for UDP. No durable replay cache across restarts. Message size caps are 1200 bytes direct, 2048 duel WSS, 3072 grid and 4096 MQTT remaining length. Reject non-finite floats, invalid lengths and disallowed path transitions. Local token buckets limit pre-decrypt work, bytes, queued packets (128), public feed parsing, grid senders, LAN connections and gameplay. Racing grid aggregate ceiling 840 packets/s, per ID 90/s, duel 150/s, encrypted input 196608 B/s. Bursts can discard legitimate updates. Rate controls run after OS or engine receipt. Racing RPC limits apply after decoding. They cannot prevent link saturation, abuse by a trusted participant or denial of service at the public broker.
- backend/index.js verifies signed device requests using RSA-2048 with SHA-256, a five-minute timestamp tolerance and stored nonce receipts for 620 seconds. Account pairing hashes expire after five minutes and are consumed. Local patch bounds streaming bodies at 8192 bytes even without Content-Length. No deployment. No verified edge throttling, participant-level broker ACL or short-lived relay authorization in production. Public EMQX allows other users to observe messages. Its operator warns against sensitive traffic. [EMQX public broker](https://www.emqx.com/en/mqtt/public-mqtt5-broker)

## Evidence

### Previously recorded relay runs

Two separate local Racing reports, 422 guest and 448 host rows. No correlation ID, player location, relay PoP or ISP. Percentiles across valid one-second smoothed RTT readings, excluding -1. Timeout percentages are rolling sample ratios.

| Role | Median / p95 / p99 / max RTT ms | Median / p95 jitter ms | p95 probe timeout | Worst update gap | Max frame | Max correction |
|---|---|---|---|---|---|---|
| Guest | 351 / 362 / 372 / 383 | 4 / 18 | 93% | 9084 ms | 134 ms | 15.34 m |
| Host | 355 / 383 / 430 / 496 | 8 / 68 | 93% | 983 ms | 17 ms | 0 m |

These logs corroborate high relay RTT and stalls. They do not establish a 6000 ms round trip, actual IP loss, the reported pair's location or identical sessions. Both show zero counted sender skips. The old a9fbab2 probe logic tracked attempts even when no response was possible and discarded answers past 1800 ms. Smoothed RTT can stay near 350 ms through an outage. WSS runs over ordered TCP, so a delayed segment can block subsequent game updates. The later live measurement above identifies the broker message cap as the main cause. Frame stalls alone do not explain every gap.

### Controlled before and after

Windows, Godot 4.5, same machine, 500 FPS cap. One short run per condition, 150 encrypted 180-float updates plus 150 echo pairs at 30 Hz per run. Baseline used 5299f24 codec with a test-only loopback URL. Fixture forwards WebSocket messages locally without TLS, broker authentication or internet routing. UDP uses the real encrypted codec on loopback. Both set up the WS fixture. Setup excludes public signaling, DNS, TLS, matching and NAT traversal. Jitter here is mean absolute successive RTT difference. CPU is approximate sampled process time in 15.625 ms increments including engine and fixture. Busy is wall time in the test send/receive loop. Payload counts both directions excluding lower layers.

| Path | p50 / p95 / p99 ms | Jitter ms | B/s | Setup ms | CPU ms / busy | Max update gap ms |
|---|---|---|---|---|---|---|
| UDP before | 7.040 / 7.184 / 7.442 | 0.141 | 27493 | 4.53 | 15.6 / 3.09% | 35.66 |
| UDP after | 7.063 / 7.325 / 7.537 | 0.163 | 27494 | 4.71 | 31.3 / 2.85% | 35.18 |
| WS before | 13.910 / 14.008 / 14.138 | 0.137 | 27456 | 4.52 | 31.3 / 3.17% | 35.09 |
| WS after | 13.934 / 14.053 / 14.362 | 0.179 | 27455 | 4.99 | 62.5 / 3.34% | 35.09 |

All four runs received every application update and echo. Sample size, timer resolution and concurrent desktop activity preclude a precise CPU regression estimate. These tests do not measure wire loss or India internet latency.

### Regression checks

- Source security tests in both projects passed wrong-key, modified/truncated/oversize data, replay, NaN, candidate filtering, budget/refill and reorder tests. A deliberate missing sequence and duplicate were counted separately. Air rejected a wrong LAN ticket and expired admission. Local backend tests passed replay, expired timestamp, invalid body, missing-length oversized streams, one-use pairing, friends and game data separation.
- Racing in-memory 12-seat fanout reached finish with 12 unique drivers. All checked clients had unbound direct sockets, no STUN query and blocked candidate/probe sends. Packaged manual host and join both showed confirmation with no connection before consent. This is application-level evidence. Live provider traffic and browser ICE were not captured.
- Racing Windows security01 guest crashed on host departure after results twice. Deferred peer teardown until after ENet polling. Security02 passed two consecutive two-process races with rematch, AI, damage, names, chat and clean exits. One guest CSV reached 39% probe timeout with ENet estimating 0% in that row. These are different estimators. Underlying packet loss remains unknown. Air authenticated UDP loopback and 11 guest seats plus host passed. Packaged Air LAN joined at tick 4 and had 0.1114 m peak position error over the test window. All four AI/SAM modes passed. Both rendered gameplay on Windows. Android and WAN remain untested.

## Relay decision and cost

Keep relay-only Racing grids for IP separation. Do not use the open broker as an authenticated matchmaking service. No TURN server, subscription or additional public port was created. The games currently have no way to deny third-party use of the public broker. Private MQTT with per-room publish/subscribe ACLs and short-lived authenticated sessions would address broker control but retain ordered delivery.

For browser trials compare WebRTC DataChannels with unordered, limited-retransmission state and a reliable control channel. Require relay-only ICE at both endpoints, filter candidate and SDP metadata, reject non-relay pairs and fail closed on allocation failure. Gate credentials on authenticated room membership, issue short-lived per-session allocations from a server, enforce quotas and deny private/loopback relay targets. Keep secrets server-side. Validate expiration, renewal, revocation, traffic isolation, IPv6 and Android native behavior before switching. Godot native builds require a plugin. TURN is not a drop-in replacement for the existing packet API. [Godot WebRTC](https://docs.godotengine.org/en/4.5/tutorials/networking/webrtc.html), [W3C relay policy](https://www.w3.org/TR/webrtc/), [coturn time-limited authentication](https://github.com/coturn/coturn)

Planning example only. At 27.5 kB/s aggregate plus 25% allowance, one relay egress copy is about 0.124 GB per two-player hour. At 10000 room-hours that is 1238 GB. With an otherwise unused shared 1000 GB monthly allowance and $0.05/GB thereafter, estimated egress is about $12. Two billed copies would be about $74. Real traffic, fanout, billing topology and region must be measured. Excludes API, hosting, taxes and support. [Cloudflare Realtime pricing](https://developers.cloudflare.com/realtime/pricing/)

## Next field test

Use matching builds on two consenting devices in India. Compare Racing Host 12 with two drivers against Duel using identical track, no AI, same devices, then swap hosts. Repeat three five-minute runs per path on Wi-Fi and mobile. Record failed connections as well as successes. Compare steady race windows separately from loading. Keep clocks aligned, label runs manually, share only sanitized network CSVs. Capture RTT percentiles, jitter, setup, bytes, gaps, corrections, peak poll and frame times. Use guest setup for connection timing since host setup includes human wait. Compare UDP missing/confirmed deltas after retirement, late packets, duplicates and sender skips independently. WSS has no raw loss metric. Do not infer region from distance or DNS. Obtain provider PoP evidence before attributing routing. Target 60–150 ms on healthy paths. No remote fix is claimed.
