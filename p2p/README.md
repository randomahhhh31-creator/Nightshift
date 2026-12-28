# Direct rooms

Shared transport for online play in both games. The host simulates the match. Each guest has one WebRTC data connection to the host. `air/p2p` is a byte-for-byte copy, because the two games are separate Godot projects. After editing, run `cp p2p/*.gd air/p2p/`. `p2p_room_test.gd` fails if they differ.

| File | Purpose |
|---|---|
| room.gd | Players, joining, reconnecting, packets in and out. The only file a game talks to |
| peer.gd | One connection: a reliable `events` channel and an unordered `state` channel, plus RTT, jitter and loss |
| mqtt.gd, seal.gd | Setup messages over MQTT, encrypted and authenticated with the room code. No game data |
| flow.gd, bucket.gd | Sequence numbers, stale and duplicate rejection, rate limits |
| native.gd, Fetch.ps1 | Loading and pinned download of the WebRTC library |
| config.gd | Endpoints and the one-time IP address notice |
| check.gd, journal.gd | Connection check and one-row-per-second CSV reports |

## Upstream library

[godotengine/webrtc-native](https://github.com/godotengine/webrtc-native) 1.2.2-stable, the official Godot extension (MIT). It bundles libdatachannel and libjuice (MPL-2.0), Mbed TLS (Apache-2.0), usrsctp and libsrtp (BSD-3-Clause) and plog (MIT). The unmodified upstream binaries are used. The archive is pinned by SHA-256 in Fetch.ps1 and the Dockerfile. To update, change the version and digest in both, and `VERSION` and `DIGEST` in native.gd.

Run `./p2p/Fetch.ps1` once after cloning. It fills `addons/webrtc_native` in both projects, which Git ignores.

- **Windows** exports stay one file, because the launcher installs one file per game. The DLL is packed inside, unpacked to `user://native`, checked against its digest and then loaded.
- **Android** exports include the arm64 and x86_64 libraries through the normal extension file.
- **Browser** exports use the browser's own WebRTC. See below.

## Settings

Defaults need no changes. Put overrides in `user://network.cfg` under `[network]`, or pass them after `--`, for example `Nightshift.exe -- --net-rate=30`.

| Key | Default | Meaning |
|---|---|---|
| transport | p2p | `legacy` hosts 1.8.0 relay grids and custom UDP duels, for comparison |
| broker, broker_user, broker_password | public EMQX over WSS | Signaling server |
| stun | Cloudflare and Google | Up to two, separated by a comma |
| turn, turn_user, turn_password | empty | Optional relay for networks that block direct play |
| rate | 0 | State updates per second. 0 picks 60 for up to 3 guests and 30 above |

Every player in a room needs the same `broker`. A TURN server helps if either side has it. Keep TURN credentials in the local file. Command-line values are visible to other programs.

## Why it recovers

- Setup messages repeat everything known so far, so losing one only costs time.
- State older than 60 ms is not retransmitted. If answers stop, only five updates a second are sent until they return, so an outage does not replay old positions.
- After five seconds of silence a guest builds a new connection beside the old one and proves its seat with a secret from the first connection. After 25 seconds the seat is released.

## Browser status

Not exported or tested. The game code uses only Godot's WebRTC and WebSocket classes, which a browser export provides, and the extension file excludes itself from web builds. A browser player can only be a guest or host over WSS signaling, and still needs:

- a Web export preset with `addons/webrtc_native/*` excluded, and web export templates
- a renderer check, since browser exports use the Compatibility renderer
- a replacement for the UDP part of check.gd and for LAN rooms, because browsers have no raw UDP
- on portals such as CrazyGames, permission for the WebSocket and STUN hosts, a single-threaded export unless the page is cross-origin isolated, and their SDK rules
- a decision on keeping the tab active, because browsers slow down hidden tabs and a hidden host would stall the room

## Checks

- `godot --headless --script p2p_room_test.gd` for the transport
- `godot --headless --script p2p_grid_test.gd` and, in air, `godot --headless --script tests/p2p_rooms.gd` for each game
- [netlab](../netlab/README.md) for delay, loss, router types and outages
- `Nightshift.exe -- --net-check` on a player's computer
