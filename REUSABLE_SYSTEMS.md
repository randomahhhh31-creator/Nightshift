# Reusable systems in Nightshift Air

What can be lifted into another Godot 4.5 project, how each part is fed, and what it is tied to. All paths are under `air/`. Nothing here is a plugin yet: copy the files, then replace the listed ties.

`g` is the game node (`main.gd`), `a` the arena (`combat/arena.gd`), `j` one aircraft (`flight/jet.gd`).

## How easily each part moves

| Part | Files | Moves | Ties to replace |
|---|---|---|---|
| Aircraft data | `flight/airframe.gd`, `flight/station.gd`, `flight/airframes/*.tres` | On its own | None. `weapons` holds numbers from `combat/arsenal.gd` |
| Weapon data | `combat/missile.gd`, `combat/missiles/*.tres`, `combat/arsenal.gd` | On its own | None |
| Loadout and ammunition | `combat/stores.gd` | On its own | `tuning/weapons.tres`, `Hull.lost()` |
| Damage | `flight/hull.gd` | On its own | None. `skin.gd` and `wreck.gd` only draw it |
| Ballistics | `combat/ballistics.gd` | On its own | `tuning/weapons.tres` |
| Flight, propulsion, instructor | `flight/jet.gd` | Almost on its own | `tuning/controls.tres`, `Hull`, `Stores`. Ground height and wind are set from outside |
| Window sizes and HUD anchors | `ui/layout.gd` | On its own | Call `prepare` once and `measure` every frame. `off(x,y)` gives the offset for a corner of the 1280 × 720 grid |
| Countermeasure rules | `combat/seekers.gd` | Small adapter | `a.shots`, `a.spill`, `a.say`, `a.judged`, and `a.g` for sound and network |
| Aircraft looks, pylons, bays, propeller | `flight/skin.gd`, `ui/model_stand.gd`, `vendor/*.gdshader` | Small adapter | Mesh names in the .glb files (see below) |
| Clouds, light, fog | `world/weather.gd`, `world/*.gdshader*`, `tuning/weather.tres` | Small adapter | A camera, the sun, one full-screen quad. Shader globals in `project.godot` |
| Explosions and smoke | `combat/fx.gd`, `combat/puff*` | Small adapter | A parent node and the camera |
| Sound | `combat/radio.gd`, `tuning/audio.tres` | Small adapter | `g.player`, `g.actors`, `g.arena`, `g.cam` |
| AI pilots | `combat/tactics.gd`, `tuning/ai.tres` | Needs the arena | `a.shoot`, `a.hostile`, `a.seekers`, terrain height |
| Custom battles | `combat/battle.gd` | Needs the game node | `g.actors`, `g.arena`, `g.restart` |
| WebRTC rooms | `p2p/` | On its own | None. See `p2p/README.md` in the repository root |
| Match sync | `network/session.gd`, `p2p_session.gd`, `p2p_codec.gd`, `pilots.gd` | Tightly coupled | Knows jets, shots, stores and the arena |
| HUD, menus, arena | `ui/hud.gd`, `ui/panel.gd`, `combat/arena.gd`, `main.gd` | Tightly coupled | Best rebuilt as scenes in an editor-first project. Keep the rules, not the files |

## Flight (`flight/jet.gd`)
A `RigidBody3D` with its own `_integrate_forces`. Set `aim` (world direction), `throttle` (0 to 1, 1.3 is afterburner), `manual` (pitch, yaw, roll) and `instructor`. Read `speed`, `aoa`, `slip`, `gs`, `mach`, `stalled`, `spool`, `heat`. The instructor turns an aim direction into stick commands. Players and AI both use it. Thrust vectoring is `vectoring`, `hold` and `nozzle_ask`, and `nozzle` is where the nozzles are. `docs/AIR_FLIGHT_MODEL.md` explains the model.

- `fit(id)` loads an airframe. `Jet.NAMES` is the list. Its order crosses the network, so add at the end.
- **Jet engine**: `thrust`, spool delay, afterburner with heat.
- **Propeller**: set `propeller` and `power`. Pull is power divided by speed, limited by `thrust`, so it is strong when slow and fades when fast. `power` in watts, `disc_radius` for the blurred disc.
- `pace` scales landing, warning and AI speeds for slow aircraft. It is 1 for every jet.

## Aircraft file format (`flight/airframe.gd`)
One `.tres` per aircraft, edited in the Inspector. Groups: identity and era, mass and inertia, wing, drag, engine, maneuverability, afterburner, toughness and hit boxes, wheels, arms, signature, stations. `radar_sign` and `heat_sign` are game values: 1 is ordinary, below 1 is seen, locked and hit from less far. `stealth_range` hides an aircraft completely beyond that distance. `gun` and `cannon` point to files in `combat/guns/`. `dash`, `dash_low` and `cruise` set top speeds. `ratings()` gives the hangar bars.

**New aircraft**
1. Build a `.glb` with parts named `Body WingL WingR StabL StabR Fin Engine` and, where present, `AilL AilR Rudder RudderR Prop`. `tools/roster.py` does this from a source model in Blender, driven by `tools/roster.json`. `tools/probe.py` finds pylon positions.
2. Copy the closest `.tres`, change the numbers, add stations.
3. Add the name at the end of `Jet.NAMES`.
4. Run `tests/aero.gd`, `tests/landing.gd` and `tests/arsenal.gd` with `-- <number>` where supported, then look at it with `tests/look_fleet.gd`.

**Station**: `at` (position), `mount` (pylon, wing tip, belly, bay), `holds` (1 heat, 2 radar, 4 bombs and rockets, added up), `usual` (what a mixed load puts there), `drop` (pylon height). A station belongs to the wing it sits on. If the wing is lost, so is the weapon.

## Weapons (`combat/missile.gd`)
One `.tres` per weapon: name and texts, model, guidance (heat, needs the launcher's radar, own radar, none), rail or drop launch, motor, turn, range, lock time and cone, view, rear-only angle, warhead, and how hard it is to beat (`grip`, `window`). Add new ones at the end of `Arsenal.LIST`.

`Stores` decides what hangs where. A kit is 15 bits: a mix and one weapon of each kind. Kit plus airframe give the whole rack, so the network needs the kit and one bit per station.

Launch: `a.shoot(j,slot,target,direction)`. It picks the station, opens a bay first, and starts the shot at the mounted weapon with the aircraft's speed. Rail weapons light at once. Dropped ones fall for `drop_seconds` first.

## Missiles against countermeasures (`combat/seekers.gd`)
Invented rules, no chance involved. Each missile has a meter that must reach `grip`.

| Action | Adds |
|---|---|
| Right decoy inside the window (seconds to impact, per missile) | 1 |
| The same, too early / too late | .35 / .4. Nothing at more than twice the window |
| Flare with afterburner lit / throttle back | × .3 / × 1.3 |
| Chaff while crossing the missile's path / along it | × 1.3 / × .55 |
| Hard turn in the last 1.4 s | .75 each second |
| Heat seeker with the target in front of the sun | 1.1 each second. Not SCORPION |
| Heat seeker with the target in thick cloud | Lost after .8 s |
| Waiting | − .22 each second |

Low signature helps, high signature hurts. Early radar missiles are also lost when the launching aircraft turns away. Every result has a message for the target and the shooter. Values are in `tuning/weapons.tres`. The AI calls the same functions.

## Damage (`flight/hull.gd`)
Eight parts with levels 0 to 1 and flags for fire, leak and lost parts. `hit`, `level`, `lost`, `power`, `pack`/`unpack` (5 bytes). `arena.damage` applies hits, `skin.gd` hides lost parts and `wreck.gd` throws them.

## AI (`combat/tactics.gd`)
Scores 13 states a few times a second and flies the best. `label(j)` is the word shown over the target. Difficulty is in `tuning/ai.tres`: reaction, aiming error, burst, sight, courage, decoy timing. Teams come from `j.team`; -1 fights everyone.

## Clouds and light (`world/`)
Ray-marched clouds at reduced size with four graphics levels, drawn by one full-screen quad at priority 90. **Anything transparent must use a higher `render_priority`, or the clouds paint over it.** Skies are entries in `tuning/weather.tres`. `bank()` in `weather.gd` repeats the cloud shape for gameplay and must match `sky.gdshaderinc`.

## Sound (`combat/radio.gd`)
Loops follow the player. One-shots use 14 cockpit and 18 world voices. `play_fx(key)` is heard in the cockpit and `at(key,position)` in the world, delayed and dulled by distance. `ENGINES` picks a recording by propulsion, `GUNS` by the gun's `sound`, `tones()` decides which warning tones run, and `engine_pitch` in the airframe tunes it. `tools/cut_sounds.py` made the loops.

## Network
`p2p/` gives a room with a code, reliable and unreliable channels and no game knowledge. The game layer is host-authoritative: guests send inputs, the host sends snapshots. Per aircraft 42 bytes, per projectile 16. Aircraft, kit, loaded stations, bay doors, missile type, launch station and drop state are sent. Smoke, doors in motion and sound are made locally. Countermeasure results arrive as one reliable message. `BUILD` in `network/air_room.gd` must change when any of this changes. It is 22 now.

## Dependencies and licenses
Godot 4.5, `gl_compatibility`. Online rooms need webrtc-native 1.2.2 (`p2p/Fetch.ps1`). Blender and Python are only for the tools.

| What | License | Note |
|---|---|---|
| Sketchfab aircraft and weapons | CC BY 4.0 | Credit required |
| Raven model | CC BY 4.0 | Credit required |
| Warden, first missile, several shader ideas | MIT | Keep the texts in `vendor/` |
| Gnat, SAM, Kenney, Poly Haven, Freesound recordings | CC0 | |
| `wind.ogg`, `launch.wav`, `warning.wav`, `gun.mp3` | CC BY | Credit required |
| `blast.wav` and five recordings in `boom/` | CC BY-SA 3.0 | Changed versions keep that license |
| Nightshift's own code | No license chosen yet | |

Full list: `air/ASSET_MANIFEST.md`, `air/THIRD_PARTY_NOTICES.md`.
