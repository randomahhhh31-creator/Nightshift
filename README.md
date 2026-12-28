# Nightshift

Two Godot 4.5 games. Open `project.godot` for Racing or `air/project.godot` for Air. See [Contributing](CONTRIBUTING.md), [architecture](ARCHITECTURE.md), [known issues](KNOWN_ISSUES.md) and [licenses](THIRD_PARTY_NOTICES.md).

[Windows launcher](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/NightshiftLauncher.exe) · [Windows game](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/Nightshift.exe) · [Android launcher](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/NightshiftLauncher.apk) · [Android APK](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/Nightshift.apk) · [Releases and checksums](https://github.com/randomahhhh31-creator/Nightshift/releases/latest)

## Two-game launcher

Install the current launcher once for side-by-side access to Racing and Nightshift Air. Earlier launchers can update Racing only. The two games install independently. Android requires system installer confirmation. Open Air's F2 or SYS menu for pilot name, online list, persistent best scores and account linking. Press Enter in a room for chat. Air binaries and [credits](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/Air-Credits.zip) are included in the release. Launcher 1.3 reads separate [Racing](release/racing.json), [Air](release/air.json) and [launcher](release/launcher.json) feeds from main. The links above use the combined bridge release. Older launchers need a one-time launcher upgrade for later independent updates. See [release and recovery instructions](release/README.md).

![Garage](docs/garage.jpg)

![Driving in Halcyon with the touch controls visible](docs/touch.jpg)

## Gamepad

Use the left stick or D-pad to move the selection, A to select, B to go back and Start to race. LB and RB switch tracks. Text entry still uses a keyboard or touchscreen.

Steer with the left stick. RT accelerates and LT brakes or reverses. A slides, B recovers, X looks back and Y changes camera. The right stick orbits. D-pad up toggles gearbox mode and LB/RB shift down/up in manual. Start pauses solo or opens room options online. Disconnecting pauses a solo race.

## Windows

Run NightshiftLauncher.exe on 64-bit Windows with .NET Framework 4.8. Click **Install** and then **Play**. Godot is embedded in the game. The launcher reads the separate game and launcher feeds on main. It compares SHA-256 digests and replaces the game only after verifying the download. Use **Roll back** to restore the previous build. Play is available offline once installed.

The launcher manages %LOCALAPPDATA%\Nightshift\Game. A standalone copy elsewhere stays separate. Both use the same Windows profile for saves. Put personal music in a Radio folder beside the game executable. [Driving and radio instructions](PLAY.txt)

## Android

Install NightshiftLauncher.apk on a 64-bit ARM or x86-64 Android device running Android 7.0 or newer with OpenGL ES 3.0. Open the launcher and tap **Install** or **Update**. Android may ask you to allow installs from this launcher. Confirm the game installation in Android. You can also install Nightshift.apk directly. Physical phone performance has yet to be measured.

Open **Settings → Edit Touch Layout**, drag buttons into position and tap **Save**. Red indicates overlap. You can also edit from the pause menu. **Reset** restores the defaults and **Cancel** discards changes.

![Control editor](docs/layout.jpg)

Use the arrows to steer and the pedals to accelerate or brake. Slide to **65% Gas** to feather the throttle. Tap **Slide** while turning to start a drift. Release the throttle or countersteer to recover.

## Drift and camera controls

Start with the Mako Turbo on Orbit Park. Turn at speed and use one of these inputs.

- **Grip** — hold the brake through turn-in, then accelerate. A brake held beyond 0.19 seconds skips drift entry.
- **Brake tap** — tap S or Brake briefly while steering, then return to gas. Keep the press under 0.19 seconds.
- **Lift** — release the gas for 0.07–0.36 seconds, then reapply it while steering. A quarter-second lift gives more rotation than a quick lift.
- **Slide** — tap Space or Slide for the strongest entry.

Steer into the slide to tighten the arc. Let steering centre to widen the line. Use Shift with W or the 65% Gas pedal to reduce angle. A short opposite tap trims the line. Hold opposite lock or lift to straighten out. With no steering, a slide unwinds after about a second.

The Mako holds the biggest angle. The Strada carries fast arcs, the Kestrel turns in quickly and the Vela stays planted. The chase camera follows your direction of travel through slides.

The entry controls draw on the [R4 driving manual](https://secure.cdn.us.playstation.com/manuals/classic/games/r4-ridge-racer-type-4-manual-en.pdf#page=6) and [EA's NFS Unbound handling guide](https://forums.ea.com/discussions/need-for-speed-unbound-discussion-en/under-the-hood-show-up-and-show-off/9398276/replies/9398279). Nightshift uses its own tyre forces and yaw control. Run `line_test.gd` for repeatable flat-road manoeuvres and `bowl_test.gd` for Orbit Park drift distances.

Press C or tap Camera to cycle through Chase, Wide, Hood and Bumper. Hold Z or hold Camera to look back. Drag with the right mouse button or swipe on an empty part of the race screen to orbit. Release to recenter. The mouse wheel adjusts chase distance.

## Friends and lap records

Select **+ Friend** beside a driver on the global leaderboard. The recipient can accept or decline from **Friends**. The list shows requests first, followed by connected friends and offline friends. Tap **Invite** to open a room without sending a code. Requests are stored online so friends can respond later. A teal dot means the driver is online.

![Friends list with example drivers](docs/friends.jpg)

Open **Account** on your main device and press **Create Link Code**. On your second device open **Account**, enter the private 16-character code and tap **Link This Device** within five minutes. Both devices should be visible. This switches the second device to the main account's friends list and keeps the faster time for each circuit. Existing friend lists are not merged. You can generate a fresh code from a linked device. Losing every linked installation means losing access. Keep the local profile key and link codes private.

**Global Leaderboard** ranks drivers per circuit, including offline drivers with saved times. Results are self-reported. A signature ties each update to a profile but cannot verify how the lap was driven. The [Nightshift API](https://nightshift-racing-31.playfulcuckoo256.chatgpt.site) stores personal bests and friends in D1 independently of live presence. Visible clients sync from the menu. The current feed covers up to 2,000 recently synced accounts. Hosting availability and quotas apply. To test the backend locally, run `node backend/test.mjs` on Node 24. The test uses in-memory SQLite.

![Sample circuit rankings](docs/board.jpg)

Visibility is on by default. Your in-game name, best laps, availability and stable public identifier are shared on public channels. Select **Visible** to disconnect from the list. Going hidden does not erase previously published records. The account service stores friend relationships. Invite codes are encrypted for the recipient. Only accept invites from people you trust.

## Online grids for 2–12 players

Choose your car and tap **Host 12**. Use **Invite Friends** or copy the private room code for **Join Code**. The host chooses the track, laps and optional AI for up to 14 total cars. Everyone should join before the host starts. The host simulates the race and broadcasts updates through the relay. Use a stable connection. The host leaving ends the session.

![Twelve-driver lobby preview](docs/grid_lobby.jpg)

## Two-player duels

Both drivers need the same version. Select **Username** in the garage, lobby or in-race Room menu to save a name of up to 12 characters on your device. The name updates for both players immediately. Choose a car before joining. For peer IP privacy, use **Host 12** even for two drivers. Directory invites now use this relay-only path. For trusted direct play, tap **Duel**, confirm public IP sharing and share the code privately. The other driver taps **Join Code**, enters or pastes it and taps **Join**. Use **LAN** or U for local hosting.

![Multiplayer room](docs/room.jpg)

The host selects any circuit, 1–5 laps and 0–12 AI drivers, then presses **Start Race**. The first finish starts a 90-second host timer. Finished drivers see live standings while waiting. Remaining drivers receive DNF at expiry. Both players stay connected after the finish. The host can change the settings on the results screen or use **Room → End Race** to return early. Esc or P opens the room menu while driving. Opening menus and typing releases your controls while the race continues.

- Tap **Chat** or press **Y**. Send with Enter or **Send**. The last 40 messages stay in memory until you leave the room.
- Nameplates identify cars. The live leaderboard follows your position. Yellow marks your car, cyan marks the other player and grey marks AI.
- The first human finisher starts a 90-second countdown in duels and grids. Finishers see live standings, time left and remaining distances. Results appear when all connected players finish or the timer expires. Unfinished drivers get DNF. AI cannot start the countdown.

![Race with driver labels and live standings](docs/grid.jpg)

![Room keypad](docs/join.jpg)

The host runs the authoritative simulation. The guest predicts nearby car movement and contact together, then eases position and heading corrections into the following frames. Damage and finishing order come from the host. During a stall the local car continues driving. The guest skips superseded updates and spreads corrections across frames. Extended outages can still cause a resync or disconnect.

### Multiplayer IP and port security

See the [network audit, diagram, port inventory, measurements and field protocol](NETWORK_SECURITY.md). Use matching builds. The Docker build opens no ports. It does not isolate the game when you run it on Windows.

- **P2P** shares your public IP address with the other driver. Direct play binds an available UDP port on all IPv4 interfaces and, when supported, IPv6. IPv4 discovery uses outbound STUN on UDP 19302. Only share invites with trusted players.
- **LAN** hosts listen on UDP 31846 on one private IPv4 interface. LAN codes contain the address. LAN traffic is unencrypted. Changing network regenerates the code. New admissions close after ten minutes. Restrict inbound access to trusted local networks. Do not forward this port to the internet.
- **Relay** uses outbound secure WebSockets on TCP 8084 for setup, chat and control. Host 12 carries grid gameplay over this connection without direct negotiation. Direct duels require UDP for driving. The public broker has no private relay authorization.

### Local network tests

Use Godot 4.5 and Node 24 from the Racing root. These tests need no live broker. Use the editor executable for script assertions.

```powershell
godot --headless --script security_test.gd
godot --headless --script grid_test.gd
godot --headless --max-fps 500 --script network_bench_test.gd
node backend/test.mjs
```

Check the PASS output and both benchmark rows for 150 replies and 150 updates. For two-process LAN, start `godot --headless --script duel_test.gd -- host` then `godot --headless --script duel_test.gd -- guest` in another terminal with the same disposable APPDATA directory. Headless LAN binds loopback. Do not commit the profile, test invites or raw logs.

### Diagnosing stutters

The HUD shows the route, smoothed round trip in milliseconds and probe timeout percentage. TIMEOUT counts unanswered game probes after 1.8 seconds over the last 40 completed samples. It does not measure raw wire loss on TCP. On relay rooms a high value during races mostly reflects the public broker discarding messages above its rate cap. In a race use **Room → Copy Network Report** to copy up to 60 seconds of samples. On Windows the latest CSV for each role is in `%APPDATA%/Godot/app_userdata/Nightshift/network-guest-*.csv` or `network-host-*.csv`. Reports are local only. They omit names, addresses, codes and chat.

- High RTT or jitter with normal frame times suggests transport delays.
- Long update gaps or coalesced packets indicate delayed or bursty delivery. Compare both reports for host stalls.
- High frame time can indicate local rendering, loading or simulation stalls. Correction distance measures how far the predicted pack diverged from the host.

Online rooms connect to the shared EMQX MQTT broker over secure WebSockets on port 8084. Messages are encrypted and authenticated using the private invite. Keep the code private. The shared service can be unavailable or slow. LAN and single-player modes run without it.

## Build from source

### Docker

Run this from the repository root with Docker BuildKit in Linux container mode.

```sh
docker build --platform linux/amd64 --output type=local,dest=build .
```

This writes `build/Nightshift.exe`, `build/NightshiftAir.exe` and `build/NightshiftLauncher.exe` to the host. The first build downloads Godot 4.5, its export templates and the launcher toolchain. No signing keys or port mappings are needed. Run the game executable directly to test local changes. The launcher downloads published releases.

### Native

Open project.godot in Godot 4.5, import assets, then run with F5. Use the matching export templates. For desktop touch testing pass `-- --touch` and inject Godot screen-touch events or use a touch display.

- **Windows** — export the Windows preset. It embeds the pack in one executable.
- **Launcher** — run `./launcher/Build.ps1` in PowerShell on Windows. This compiles the WPF launcher and embeds the UI and cover.
- **Android** — configure the JDK and Android SDK in the Godot editor. Export the Android preset, then run zipalign and apksigner on the unsigned file. Use your own private signing key for a fork. Increment the Android version code on every release.
- **Android launcher** — run `./android-launcher/Build.ps1` with JAVA_HOME and ANDROID_HOME set, SDK 35 and build tools 35.0.0. Sign unsigned.apk with the same certificate as the game. Forks must also update the repository in android-launcher/src/Main.java.
- **Releases** — see [independent updates](release/README.md). Forks must change both launcher repository constants and the manifest generator.

The main scene is built at runtime. race.gd handles presentation, touch.gd handles the mobile interface, drive.gd and chassis.gd simulate the cars, and course.gd and world.gd construct tracks. social.gd handles driver profiles, chat and room controls. duel.gd and room_relay.gd handle multiplayer.

### Tests

```
godot --headless --fixed-fps 60 --script controls_test.gd
godot --script touch_test.gd --fixed-fps 60 -- --touch
godot --script room_ui_test.gd --fixed-fps 60 -- --touch
godot --headless --script motion_test.gd
godot --headless --script circuit_test.gd
```

See [audio and music credits](music/CREDITS.txt) for individual asset licenses. Godot and third-party notices are available through Credits in the garage.
