# Air simcade overhaul: progress and handoff

Branch `gameplay/air-simcade-overhaul`, from main at 1.9.0. Only `air/`, the Docker build files and documents change. Racing, the launcher, `p2p/` and `backend/` are untouched. Released as Air 1.10.1 for Windows (tag air-v1.10.1) and then Android (from 6be1305), feed changed on main. Android results are in release/AUDIT.md. The branch is not merged.

Read [the flight model](docs/AIR_FLIGHT_MODEL.md) first. Pictures: [before and after](docs/air/before_after.jpg), [scenes](docs/air/scenes.jpg).

## Fifth playtest and Air 1.12.0, 2026-12-30
- **Tracking** marks and follows the target without moving the camera. Holding fire for `look_hold_seconds` (0.18 s) turns the camera to it. The aim is no longer held inside the picture. The tracked target has a second, breathing frame.
- **Distance** is shown beside every marked target.
- **Settling**: the instructor steers by where the nose is about to be and damps the roll (`lead_seconds`, `roll_damping`, `bank_reach` in `tuning/controls.tres`). Over 56 turns: overshoot 4.9 to 3.1 degrees, wing reversals 190 to 28, same time to the mark.
- Version 1.12.0, Android code 212, room build 29.

## Fourth playtest, 2026-12-30 (branch `editor/studio`, not released)
Room build 29: clouds moved and a death message was added, so older builds cannot join.

- **Clouds**: less cover and farther apart in the fair presets, much higher (cumulus from about 2.6 to 3.2 km, the middle layer near 7.5 km), level except under storm and dense skies. The feathering and grain came from long skips through clear air. Distant small detail is left out.
- **Mouse aim** answers faster (`tuning/controls.tres`, `tuning/camera.tres`): a 30 degree turn takes about 1.7 s instead of 2.2 s. The AI flies with the same instructor. While tracking, the mouse follows the directions of the screen.
- **Thrust vectoring**: the roll no longer chases the last degrees on the nozzles, which rocked the aircraft about the mark.
- **Death**: killer, aircraft, weapon and range (network message 40), and a camera that follows the wreck for `death_seconds` (8 s; AI still returns after 4 s). The mouse walks the camera round.
- **Afterburner**: new loop from the same recordings (`tools/cut_burner.py`), not yet checked by ear.
- All tests run here pass. `landing.gd` needs about 155 s, more than the 75 s of the parallel runner.
- Not checked: Android or Docker builds, a real phone, an online match, how close the tracking camera feels to War Thunder.

## Third playtest, 2026-12-30 (branch `editor/studio`, not released)
Room build 28: cloud shapes changed (heat seekers, AI sight and turbulence use them), so older builds cannot join.

- **Clouds** gather into rounded masses, with a second layer near 5 km (`upper`, `upper_base` in the sky presets). About 40% more GPU time on cloud-heavy views on the development computer.
- **Tracking cursor** has a larger area. **Free look** returns the short way at a limited rate (`look_return_rate` in `tuning/camera.tres`).
- **Climbing speed**: the added supersonic push no longer works in a climb. It was stronger than gravity.
- **Water** has swell, wind waves, whitecaps and surf (`world/water.gdshaderinc`, shared by the map sea and the outer sea).
- **Ground** uses Poly Haven textures. **Trees** have three levels of detail, with bushes and rocks close by (`tools/build_plants.gd`, `world/foliage.gdshader`). Triangles per frame fell in the test views.
- **AI**: turns partly away after a radar shot, flies across incoming radar missiles early, climbs on the way in, spreads over enemy targets, uses lag pursuit and yo-yos (`Long Range` in `tuning/ai.gd`, `tests/longrange.gd`).
- **Guns** unchanged: hard aiming beyond about 900 m matches real air-to-air gunnery. Shells drop about three times as fast as real ones and have no drag, by the earlier choice (`shell_drop` in `tuning/weapons.gd`).
- `tests/dogfight.gd` "hunt: does not run away" failed before and after this work.
- Not checked: Android or Docker builds, a real phone, an online match.

## Second playtest of the bigger map, 2026-12-30 (branch `editor/studio`, not released)
- **Afterburner**, as in War Thunder: held past 100% it lights itself. Jets never overheat; fuel limits them (`tank` in each airframe file, minutes of full burner at sea level). A dry tank stops the engine; stopping on the runway refuels. Propeller aircraft keep overheating. For jets `jet.heat` is now the share of the tank used.
- **Speed lost turning nose down**: measured, not changed. Only near-maximum pulls below about 900 km/h lose speed (drag about 210 kN against 180 kN of thrust and gravity), as for a real fighter.
- **Coast flicker**: water inside the map is painted by the terrain shader, the separate sea only surrounds the map, terrain is never culled by distance, and the land sinks into the sea before the edge.
- **Tracking**: the aim is held inside the view while tracking. Locking a target behind now takes the aim, and so the aircraft, round with it.
- **Clouds** vary in size, base height and thickness in fair and broken weather.
- **Lighting**: stronger sun, less fill, more exposure.
- **Mach cone** is a burst of about 2.4 s when crossing Mach 1.
- **Radar** missiles reach 16 to 55 km (ground launcher 9.5 km), with their own `drag`; radar jets see 45 km.
- **Sights** and AI tags are much smaller. **Fast 30 mm** has a new sound.
- **Custom battles** start and restart at fixed points; ALL GENERATIONS is 24 km apart.
- Map size stays 96 km, already above the usual War Thunder air battle map.

## Bigger map, real speeds, sound and effects, 2026-12-30 (branch `editor/studio`, not released)
Room build 27: positions in match packets changed (64 steps a metre, shell and missile places now 24 bit), so older builds cannot join.

- **Map** 96 km (was 32), 125 m grid, farm plots on the low ground, bare ranges further out, sea in the west. Woodland is planted around the camera square by square (`forest` in `world/range.gd`).
- **Speeds**: real top Mach numbers for the ten types that have `dash`. See the flight model document.
- **Sky**: new preset SCATTERED CLOUD (`size` in the sky preset shrinks the clouds). The default is unchanged.
- **Guns**: looped automatic fire with a tail for every gun but the rotary (kept) and the 37 mm (single shots). Cut by `air/tools/cut_jet.py`.
- **Afterburner**: inner jet with shock diamonds, ragged outer flame, nozzle glow and light, ignition thump, new roar.
- **Mach**: condensation cone near Mach 1, faint shock cone past it, sonic boom for your own jet and when another jet's cone sweeps the camera.
- **Lightning** in storms draws forked bolts and lights the scene. Ground and afternoon sun a little brighter.
- Not checked: the sounds by ear, frame rate on Android or a weak computer, a match between two computers.

## Owner's playtest list, 2026-12-30 (branch `editor/studio`, Air 1.11.0)
Room build 26. Flight changed, so older builds cannot join.

- **Aim ring while tracking**: when tracking ended, the ring was held to each edge of the screen separately, which put it into a corner, and the camera whipped round. It now glides along an oval, also straight behind the camera. The view turns to a target and back at `track_turn_rate` at most, and the mouse directions no longer turn over when the aim is steep. Mouse movement is ignored for 60 ms after the menu or another window. Test: `tests/tracking.gd`.
- **Racing 1.9.1**: the IP notice ignored fingers on Android, because Racing turns mouse emulation off there and dialog buttons only listen to a mouse. Test: `notice_test.gd` in a window.
- The Docker allow list missed the gun, missile, engine and warning sound folders. Check it whenever Air gets a new folder.

- **Target key** takes the enemy nearest to the pointer. Again within 2.2 s: the next nearest (`next_target_seconds`).
- **Thrust to weight** from the real aircraft, lift drag refitted to the published F-16 turns. Details and which numbers are estimates: flight model document.
- **Fixed**: past Mach 0.98 the throttle did nothing. SPECTRE sped up at idle.
- **Vertical**: over the top with the mouse as quick as with the stick. DART from straight up at 360 km/h: 12.1 s before, 5.6 s now.
- **Hand flying** takes the aim along, also in free look and while vectoring.
- **Vectoring**: a flip goes round in about 5 s without a stop (before 7 to 11 s, 3 s of it standing still). Locked with a message where it would break the g limit.
- **Chat and invites** over the flight picture (`ui/comms.gd`): Enter writes, J and N answer an invite.
- Propeller aircraft lift their nose properly on takeoff, and the gear comes up on a positive climb.
- Tests added: `pointing`, `hands`, `power`, `comms`. Changed because the wanted behaviour changed: `cursor_flight` (nose stays), `energy` and `aero` (thrust), `landing` (steadier test pilot).
- Not tested: a real online match, a physical phone, a physical controller, Docker and Android builds.

## Combat sandbox, 2026-12-29 (branch `editor/studio`, not released)
Sixteen aircraft, weapons that hang on the aircraft, custom battles and new countermeasure rules. How to reuse the parts: [REUSABLE_SYSTEMS.md](REUSABLE_SYSTEMS.md). Rooms use build 25 and cannot be joined by any earlier version.

- **Aircraft**: 13 new, from propeller fighters to stealth, each with its own flight file. Propellers have their own thrust model. Clean Raven, Warden and Gnat fly exactly as before (same test, same numbers). Weapons outside add a little drag.
- **Weapons**: ten carried types in `combat/missiles/`. They hang on real stations, leave from there by rail or drop, come out of bays on stealth aircraft, and are lost with the wing. Stations reload slowly in flight.
- **Countermeasures**: no chance any more. Timing windows, engine heat, crossing the path and a last-moment turn fill a meter. The HUD shows seconds, window and meter, and says why a defence worked or failed.
- **Custom battle** page: 12 ready-made fights and every setting. In flight: Backspace starts again, `[` `]` change aircraft, K changes weapons.
- **Hangar**: by generation, turning model with its weapons, ratings, weapon choice.
- **AI**: handles every type, picks weapons, uses the same countermeasure rules, knows teams.
- **Sound**: separate propeller, turbojet and turbofan recordings, rotary gun, launches, metal stress, hangar music. All new recordings are CC0.

| Same-skill fight, 3 against 3, 60 s | Kills | Attacking | Leaving |
|---|---|---|---|
| BRONCO v WASP | 4 / 7 | 70% | 4% |
| SABLE v DART, cannon | 4 / 5 | 67% | 0% |
| MULE v DART, early missiles | 4 / 5 | 68% | 3% |
| RAVEN v FALCHION | 11 / 5 | 73% | 5% |
| SPECTRE v BOREAL | 5 / 3 | 63% | 9% |
| Ace v Cadet, BRONCO, cannon | 15 / 0 | 97% | 1% |
| Ace v Cadet, RAVEN, missiles | 5 / 3 | 76% | 0% |

One run each (`tests/eras.gd`). Another starting distance moves these by several kills: RAVEN v FALCHION also ended 6 / 8.

### Screen sizes and thrust vectoring, 2026-12-29 (room build 23)
- **Any window from 640 × 360 to 2560 × 1440, any shape.** Settings > Screen has window, full screen and a resolution list; F11 switches. The choice is saved at once. The 3D view now has the window's own shape and pixels times *3D sharpness*. Before, it was always 1280 × 720 or less. HUD groups, menu and touch buttons keep to their edges (`ui/layout.gd`). Screens above 2K are filled, with the 3D view held at 2K pixels. Phones keep the old pixel count.
- **Thrust vectoring** on SPECTRE and BOREAL, with post-stall, manual nozzles and off. See [the flight model](docs/AIR_FLIGHT_MODEL.md). Other aircraft are unchanged.
- At 125 m/s SPECTRE and BOREAL point at a target overhead in 1.2 s with post-stall. Without it BOREAL needs 3.1 s, and SPECTRE did not get there in 3.3 s.
- GPU time on the development PC: 1920 × 1080 HIGH 1.0 ms, 2560 × 1440 HIGH 1.4 ms, 2560 × 1440 ULTRA 3.0 ms.
- Tested: `vectoring`, `look_screens` (seven window sizes, with pictures), full screen on a 1920 × 1200 display, the windowless flight, input, menu and AI tests, `combat_net`, `damage_net`, `versions`, `capacity`, `p2p_rooms`. Not tested: Android (including camera notches), a physical controller, a real 2K monitor (the 2K window was larger than the display).

### Stealth, guns, nozzles by stick, warnings and speed, 2026-12-29 (room build 24)
From the owner's list after trying the build. Details: [the flight model](docs/AIR_FLIGHT_MODEL.md).
- **Camera** no longer stays upside down after pointing down past vertical and back up. It waited until the mouse was completely still.
- **Stealth aircraft** cannot be marked, locked or seen on radar beyond 3 to 4 km until a bay opens or a missile leaves.
- **Thrust vectoring**: hold Space (LB and RB) and pitch and roll point the engines. This replaces U, J, I and MANUAL. Space no longer fires; the left mouse button does. Saved bindings move only where they still had the old default.
- **Guns**: nine kinds in `combat/guns/`, two kinds on GNAT, KESTREL, WASP and CICADA. Key 1 chooses both, first or second. Shells burst.
- **Sound**: growl, radar tones, four warning tones, PULL UP voice, new machine gun, cannon, rotary and shell recordings, all CC0.
- **Speed**: up to 2240 km/h, about 85 percent of the real aircraft. Map size unchanged.
- **LAN**: a single press of flare, chaff or missile was sometimes lost with its packet. It is now sent four times.
- Flight tests with new limits because of the speed: `energy` (terminal dive 440 m/s), `envelope` (top Mach follows `dash`), `burner` (endurance measured below 210 m/s, plus a supersonic check).
- Tested: every windowless and LAN test, `p2p_rooms` with four pilots, pictures of the HUD. Not tested: by ear or by a player, a physical controller, Android, the network lab, the Docker build.

### Second playtest list, 2026-12-29 (room build 25)
- **Tracking**: the aim ring no longer sticks to the screen edge. It slides on an oval around the middle.
- **Heat tones**: four fifths of the growl lay below 150 Hz, where small speakers play nothing. Both heat tones are remade higher and louder (`tools/growl.gd`).
- **Airstrip**: the black streaks were paving layers 3 cm apart fighting in the depth buffer. Fixed in `world/structure.gdshader`, the mesh is unchanged.
- **Stealth plate** with who sees you, and a ring on the radar.
- **PULL UP voice** only on RAVEN, SPECTRE and SHRIKE. No source was found that confirms the exact words for each type, so this is a judgement.
- **Guns**: own tracers per gun, own barrels per kind. Before, both kinds shared one counter and fired from the wrong side. KESTREL has four machine guns, so twice the machine gun rate.
- **Heat missiles**: shorter range at a cold nose, blinded by the sun, lost in cloud.
- AI fights over five seeds stay even. SPECTRE v BOREAL has fewer kills, 52 against 69, RAVEN v FALCHION more, 59 against 48.
- Tested: the windowless tests, the LAN tests, `p2p_rooms`, `traverse` in a window, pictures. `duel_ui` fails, and did before these changes. `invites` and `profile` were not run because they use the public relay. Not tested: by ear, by a player, Android, the network lab, the Docker build.

**Tested**: all windowless tests in `air/tests`, the LAN tests, `p2p_rooms` with four pilots and `combat_net`. Nine aircraft in one fight: 1.2 ms GPU, 3.5 ms physics on the development PC. Video memory at the menu 73 MB (54 before).

**Not tested**: Android, a physical controller or phone, two homes, the Docker build, the network lab. Sounds were checked by numbers, not by ear. Nobody has played this yet, so balance is a first guess.

**Known limits**
- `.dockerignore` does not yet list the folders added in this sandbox, so a Docker build would leave files out, as in 1.10.0. Complete it before any release build.
- Restart and the aircraft and weapon shortcuts have no touch button. Touch uses the menu.
- The new models keep their authors' markings, including national ones and `U.S. AIR FORCE` on the SABLE. Decide before a release.
- Custom battles are solo only. A room uses each pilot's own aircraft and weapons.
- `assets/launch.wav` is no longer used.

**Next**: the owner's playtest (countermeasure windows, propeller feel, balance), then Android, then the rest of the list under Next below.

## After the first playtest
The owner liked the flight feel, clouds and visuals, so those are unchanged. Changed: mouse aim and camera, bindings, afterburner endurance, AI, shell drop and HUD marks, decoys and missiles, combat sound. [The flight model document](docs/AIR_FLIGHT_MODEL.md) explains each.

### Second playtest: the AI only defended
The owner reported that the AI never chased and was no threat. Causes:
1. AI jets started and came back about 860 m in front of the player, flying away. Every fight began with the player behind them. The test scenarios used other openings, so they missed it.
2. The AI held back in turns to save speed and lost every even turning fight. The tests counted kills, not who was behind whom.

3. Ground launchers also fired at AI jets, so in a normal match they kept dodging. The test scenarios had the launchers switched off.

Launchers now fire at players only. AI jets arrive 3.3 to 3.9 km ahead, facing the player. They turn hard the whole time. DEFENSIVE is only for a missile, or for one 5.5 s dive when someone has stayed behind for 3 s (Ace), at most every 14 s.

Scripted opponent that stays behind the AI and manages its speed, from the real match start (`dogfight.gd -- part=hunt sams=1`; the first playtest build was measured without launchers):

| | Kills / losses | Missiles per min | Gun passes per min | AI chased | AI defensive |
|---|---|---|---|---|---|
| Ace, first playtest build | 0 / 1 | 0 | 0 | 67% | 34% |
| Regular, first playtest build | 0 / 2 | .2 | .2 | 63% | 31% |
| Ace, now | 7 / 2 | 1.6 | 1.6 | 42% | 13% |
| Regular, now | 6 / 1 | 1.3 | 1.3 | 46% | 12% |
| Cadet, now | 9 / 8 | 3.3 | 2.8 | 29% | 2% |

If the pursuer already starts 1 km behind (`part=tail`), Ace goes 5 / 9. Against one that dodges it goes 12 / 0, and against one that flies straight 14 / 0, without defending. Small changes move these counts by a few kills, so treat them as rough. The scripted opponent is not a person.

## Done before the playtest
- **Flight**: component flight model, three aircraft as data files, stall and recovery, energy loss in turns, ground effect, gear, takeoff and landing, optional limiter and automatic gear.
- **Damage and combat**: eight parts with real effects, breaking wings and tail, fire, leaks, repair on the runway, falling rounds, lead marker, hit marks, missiles that can be outflown, AI that manages energy and recovers.
- **Online**: damage, aircraft choice, gear, hit marks and weather are sent. Mixed versions are refused with a message.
- **World**: airbase, power plant, radar array, forests, five skies from broken cloud to storm, cloud shadows, lightning, four graphics levels.
- **Sound**: spool, afterburner, wind, buffet, flyby, creaks, delayed blasts and thunder, calm and combat music.
- **Interface**: avionics HUD, hangar, test range with damage tools, touch layout.
- **Fixed on the way**: at low frame rates the chase camera fell far behind the jet (also in 1.9.0). A ground launcher finishing a crippled jet took the kill from the pilot. Direct-play tests printed FAILED but exited 0 on Windows (also in 1.9.0).

## Test results, 2026-12-28
All scripts in `air/tests` that run without a window pass, and so does `p2p_rooms.gd`. New since the playtest: `burner`, `ballistics`, `seekers`, `sounds`, `gamepad` (simulated events, not a real controller) and `combat_net`. They check behaviour and numbers. They do not show that the game is fun: that needs people.

Network lab, one guest, guest's own position error and target error at the 95th percentile:

| Case | Round trip shown | Own error | Target error | 1.9.0 own / target |
|---|---|---|---|---|
| 20 ms each way | 50 ms | .002 m | .08 m | not run |
| 60 ms, 3% loss | 133 ms | .004 m | .22 m | .003 / .24 m |
| 110 ms, 1% loss | 233 ms | .007 m | .53 m | .162 / .51 m |
| Both routers strict, TURN | 67 ms | .002 m | .10 m | not run |
| 3 s outage | 100 ms | recovers | recovers | not run |

These are simulated networks. With a damaged jet the own error on one computer is up to .34 m, and .27 m in cloud.

GPU time in ms before the playtest changes, RTX 5060 laptop, 1280×720 at full 3D scale. Lower levels also reduce the 3D scale, so their real cost is lower than shown.

| View | 1.9.0 | Low | Medium | High | Ultra |
|---|---|---|---|---|---|
| High altitude | .85 | .44 | .60 | .82 | 1.00 |
| Airfield | 1.01 | .95 | 1.00 | 1.96 | 2.04 |
| Inside cloud | 1.11 | .63 | .69 | 1.60 | 1.87 |
| Low over the base | 1.02 | .97 | 1.04 | 2.02 | 2.09 |

So Medium costs about the same as 1.9.0, and High up to twice as much near the ground. Video memory 58 to 72 MB (1.9.0: 54 to 61). A dogfight on High held 60 fps, GPU 1.1 ms, before and after the playtest changes. No slower GPU and no phone was measured.

## Known issues
- **Android start time.** On the emulator the menu takes 26 to 33 s to appear, against 5 to 6 s for 1.9.0. Stack samples show the time goes to shader variable queries, each a round trip from the emulated phone to the PC. A real phone does not have that round trip, so it may be fine there, but this is untested. Why this version makes more queries than 1.9.0 was not found. Shader globals, global buffer size, shader caches and shader length were ruled out.
- No test on a physical phone, a real controller, two real homes or a browser. Sounds were checked by numbers, not by ear.
- Pressing Shift five times quickly can open the Windows Sticky Keys question. Turn that shortcut off in Windows, or bind the throttle elsewhere.
- AI reasons (F3) are visible to the host only.
- The Android build in `air/builds` is older than the playtest changes.
- Low still draws about 285,000 triangles near the base (1.9.0: 201,000). Weak phones may need simpler terrain.
- Touch has no gear or brake button. Automatic gear covers gear.
- Practice trucks and boards exist in solo only.
- The HUD says DIRECT even when TURN carries the traffic, as in 1.9.0.
- Old Air flight tuning and cloud settings are not carried over, because their scales changed. Bindings and pilot data are kept.

## Next
1. Third playtest: mouse aim, controller, AI at each skill, decoys, sound levels. Tune feel in `air/flight/airframes/*.tres`, AI in the tables at the top of `air/combat/tactics.gd`, decoys in `air/combat/seekers.gd`.
2. Start time and frame rate on a real Android phone.
3. A real online match between two homes.
4. Touch gear and brake buttons, lighter terrain for Low, browser export trial.
5. Release only after owner approval: set the version, raise the Android versionCode, clean Docker build.

## Continue in a new session
1. Read `AGENTS.md`, this file and, if present, `LOCAL.md` for tool paths.
2. Check out the branch, run `./p2p/Fetch.ps1` once, then `godot --headless --import` in `air/`.
3. Use a throwaway APPDATA. Run tests from `air/` with `godot --headless --script tests/NAME.gd`. Offline tests may run in parallel with `--fixed-fps 60`. Run `rooms threat social modes security capacity damage_net combat_net versions` one at a time without it, because they share a port.
4. `tests/dogfight.gd -- part=fight skill=3 runs=8 secs=50` measures the AI. Parts are `ai`, `fight`, `weave`, `cruise` and `flee`. Add `trace=1` for its decisions once a second.
5. `godot --script tests/shots.gd -- --flight level=2 sky=0 out=name` takes fixed pictures with GPU times. `tests/play.gd` films a fight flown by the AI.
6. Network lab: see `netlab/README.md`, with `project=air script=tests/p2p_flight.gd fps=60 secs=22`.
7. `tools/build_base.gd` rebuilds the airbase. `tools/jets.py` rebuilds aircraft in Blender.
8. Do not stage `.import` files that only changed line endings.
9. Do not run two Android exports at once. They share a temporary file.
