# Air simcade overhaul: progress and handoff

Branch `gameplay/air-simcade-overhaul`, from main at 1.9.0. Only `air/`, the Docker build files and documents change. Racing, the launcher, `p2p/` and `backend/` are untouched. Released as Air 1.10.1 for Windows (tag air-v1.10.1) and then Android (from 6be1305), feed changed on main. Android results are in release/AUDIT.md. The branch is not merged.

Read [the flight model](docs/AIR_FLIGHT_MODEL.md) first. Pictures: [before and after](docs/air/before_after.jpg), [scenes](docs/air/scenes.jpg).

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
