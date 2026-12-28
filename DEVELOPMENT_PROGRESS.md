# Air simcade overhaul: progress and handoff

Branch `gameplay/air-simcade-overhaul`, from main at 1.9.0. Only `air/` and documents change. Racing, the launcher, `p2p/`, update feeds and `backend/` are untouched. Nothing here is released.

Read [the flight model](docs/AIR_FLIGHT_MODEL.md) first. Pictures: [before and after](docs/air/before_after.jpg), [scenes](docs/air/scenes.jpg).

## Done
- **Flight**: component flight model, three aircraft as data files, stall and recovery, energy loss in turns, ground effect, gear, takeoff and landing, optional limiter and automatic gear.
- **Damage and combat**: eight parts with real effects, breaking wings and tail, fire, leaks, repair on the runway, falling rounds, lead marker, hit marks, missiles that can be outflown, AI that manages energy and recovers.
- **Online**: damage, aircraft choice, gear, hit marks and weather are sent. Mixed versions are refused with a message.
- **World**: airbase, power plant, radar array, forests, five skies from broken cloud to storm, cloud shadows, lightning, four graphics levels.
- **Sound**: spool, afterburner, wind, buffet, flyby, creaks, delayed blasts and thunder, calm and combat music.
- **Interface**: avionics HUD, hangar, test range with damage tools, touch layout.
- **Fixed on the way**: at low frame rates the chase camera fell far behind the jet (also in 1.9.0). A ground launcher finishing a crippled jet took the kill from the pilot. Direct-play tests printed FAILED but exited 0 on Windows (also in 1.9.0).

## Test results, 2026-12-28
All 27 scripts in `air/tests` that run without a window pass, and so do `p2p_rooms.gd` and `duel_ui.gd`. They check behaviour and numbers. They do not show that the game is fun: that needs people.

Network lab, one guest, guest's own position error and target error at the 95th percentile:

| Case | Round trip shown | Own error | Target error | 1.9.0 own / target |
|---|---|---|---|---|
| 30 ms each way | 83 ms | .002 m | .11 m | .001 / .13 m |
| 60 ms, 3% loss | 133 ms | .004 m | .21 m | .003 / .24 m |
| 110 ms, 1% loss | 233 ms | .007 m | .53 m | .162 / .51 m |
| Both routers strict, TURN | 100 ms | .003 m | .13 m | not run |
| 3 s outage | 100 ms | recovers | recovers | not run |

These are simulated networks. With a damaged jet the own error on one computer is up to .34 m, and .27 m in cloud.

GPU time in ms, RTX 5060 laptop, 1280×720 at full 3D scale. Lower levels also reduce the 3D scale, so their real cost is lower than shown.

| View | 1.9.0 | Low | Medium | High | Ultra |
|---|---|---|---|---|---|
| High altitude | .85 | .44 | .60 | .82 | 1.00 |
| Airfield | 1.01 | .95 | 1.00 | 1.96 | 2.04 |
| Inside cloud | 1.11 | .63 | .69 | 1.60 | 1.87 |
| Low over the base | 1.02 | .97 | 1.04 | 2.02 | 2.09 |

So Medium costs about the same as 1.9.0, and High up to twice as much near the ground. Video memory 58 to 72 MB (1.9.0: 54 to 61). A four-jet dogfight on High held 60 fps, GPU 1.1 ms. No slower GPU and no phone was measured.

## Known issues
- **Android start time.** On the emulator the menu takes 26 to 33 s to appear, against 5 to 6 s for 1.9.0. Stack samples show the time goes to shader variable queries, each a round trip from the emulated phone to the PC. A real phone does not have that round trip, so it may be fine there, but this is untested. Why this version makes more queries than 1.9.0 was not found. Shader globals, global buffer size, shader caches and shader length were ruled out.
- No test on a physical phone, a controller, two real homes or a browser.
- Low still draws about 285,000 triangles near the base (1.9.0: 201,000). Weak phones may need simpler terrain.
- Touch has no gear or brake button. Automatic gear covers gear.
- Practice trucks and boards exist in solo only.
- The HUD says DIRECT even when TURN carries the traffic, as in 1.9.0.
- Old Air flight tuning and cloud settings are not carried over, because their scales changed. Bindings and pilot data are kept.

## Next
1. Owner and friends fly it. Tune feel in `air/flight/airframes/*.tres`.
2. Start time and frame rate on a real Android phone.
3. A real online match between two homes.
4. Touch gear and brake buttons, lighter terrain for Low, browser export trial.
5. Release only after owner approval: set the version, raise the Android versionCode, clean Docker build.

## Continue in a new session
1. Read `AGENTS.md`, this file and, if present, `LOCAL.md` for tool paths.
2. Check out the branch, run `./p2p/Fetch.ps1` once, then `godot --headless --import` in `air/`.
3. Use a throwaway APPDATA. Run tests from `air/` with `godot --headless --script tests/NAME.gd`. Offline tests may run in parallel with `--fixed-fps 60`. Run `rooms threat social modes security capacity damage_net versions` one at a time without it, because they share a port.
4. `godot --script tests/shots.gd -- --flight level=2 sky=0 out=name` takes fixed pictures with GPU times. `tests/play.gd` films a fight flown by the AI.
5. Network lab: see `netlab/README.md`, with `project=air script=tests/p2p_flight.gd fps=60 secs=22`.
6. `tools/build_base.gd` rebuilds the airbase. `tools/jets.py` rebuilds aircraft in Blender.
7. Do not stage `.import` files that only changed line endings.
8. Do not run two Android exports at once. They share a temporary file.
