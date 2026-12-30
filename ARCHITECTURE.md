# Nightshift architecture
- Racing starts in main.tscn at the root. The host runs the simulation and owns finish order, the deadline and results. duel.gd coordinates two-player and grid rooms. Online rooms use p2p_grid.gd over [p2p/](p2p/README.md). room_relay.gd and grid_room.gd remain for the online list and 1.8.0 rooms. See [network transports and trust boundaries](NETWORK_SECURITY.md).
- Air is an independent Godot project under air/ with its own main scene, imports, user profile and export presets. The root scanner skips this directory via .gdignore. flight handles aircraft and bindings, combat handles weapons and damage, ui handles HUD and menus, world supplies terrain and weather, and network handles sessions. network/p2p_session.gd runs online flights over an identical copy of p2p/ Assets and adapted helpers live under assets and vendor.
- backend contains directory code and SQL migrations. Both games consume existing services. The Docker build has no running backend, ports or deployment step.
- Windows WPF and Android Java launchers read three independent JSON feeds. A card downloads only its own platform artifact on request. Local play survives feed outages. [Update paths and trust model](release/README.md).
- The Linux Docker builder imports each project separately and uses the existing PowerShell launcher build. The final stage exports only the three Windows files. Android signing stays outside the source tree and image.

## Online synchronization

The host simulates everything at 60 ticks per second. Guests send inputs, never positions or hits. Each snapshot is unreliable and replaces the one before. Names, chat, damage, results and room control are reliable.

- Inputs are numbered by simulation tick. Each packet repeats the last ten ticks, so a few lost packets change nothing. The host runs each input on its own tick, at most one per tick.
- **Racing** guests run slightly ahead of the host, by the round trip plus a small margin that adapts. On each snapshot the guest restores its own car exactly and replays its inputs since then. Other cars continue along their measured acceleration, and leftover differences fade out over a few frames.
- **Air** cannot replay the physics engine. A guest compares each snapshot with its own record of the same tick and blends the difference into its jet and its records. Other jets are drawn where they will be when the guest's current input runs, using measured acceleration and turn rate. Aim therefore matches what the host tests, without rewinding the world. The host counts every shot, lock and flare itself.
- Racing sends each guest its own car in full and others in 27 bytes. Air uses 36 bytes per jet, including part damage, and 15 per projectile. The unreleased build 23 uses 43 and 16, for weapons on stations, missile types and nozzles.
