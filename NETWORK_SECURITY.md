# Nightshift network security and performance review

Local review branches security/room-privacy. Racing 5299f24 → cf8ad19 and Air 1388231 → 88d3801. Changes are unmerged. No cloud changes, external stress tests, purchases or releases. These Windows builds are for controlled play with trusted participants. Public matchmaking is not implemented. The global directory is a discovery surface.

## Connection paths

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

These logs corroborate high relay RTT and stalls. They do not establish a 6000 ms round trip, actual IP loss, the reported pair's location or identical sessions. Both show zero counted sender skips. The old a9fbab2 probe logic tracked attempts even when no response was possible and discarded answers past 1800 ms. Smoothed RTT can stay near 350 ms through an outage. WSS runs over ordered TCP, so a delayed segment can block subsequent game updates. Broker queues, host stalls, scheduling and long routes are plausible. No packet trace establishes their respective contribution. Frame stalls alone do not explain every gap.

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

Use matching private builds on two consenting devices in India. Compare Racing Host 12 with two drivers against Duel using identical track, no AI, same devices, then swap hosts. Repeat three five-minute runs per path on Wi-Fi and mobile. Record failed connections as well as successes. Compare steady race windows separately from loading. Keep clocks aligned, label runs manually, share only sanitized network CSVs. Capture RTT percentiles, jitter, setup, bytes, gaps, corrections, peak poll and frame times. Use guest setup for connection timing since host setup includes human wait. Compare UDP missing/confirmed deltas after retirement, late packets, duplicates and sender skips independently. WSS has no raw loss metric. Do not infer region from distance or DNS. Obtain provider PoP evidence before attributing routing. Target 60–150 ms on healthy paths. No remote fix is claimed.
