# Air 1.12.0 evidence

The owner asked for the update to be pushed for mobile and Windows, 2026-12-30. Source is bda5e9d on release/air-1.12.0. Tag air-v1.12.0, not marked Latest. Feed changed in d2a1d8c. Racing and the launcher are unchanged. Not merged into main.

- **Tests.** The Air suite passed on the same game files. comms_room.gd and copilot.gd are helpers, not tests.
- **Windows.** One Docker build from a clean worktree. The packed game started and ran 900 frames with no script or shader errors.
- **Android.** Native export with the official templates, version code 212, arm64-v8a and x86_64, WebRTC library in both, 16 KB aligned, signed with the release key, same certificate as 1.11.0.
- **Public files.** Check.ps1 -Download passed against the new air.json.
- **Not tested.** The APK has not run on any emulator or phone. No launcher update or rollback, crossplay, two-computer match, controller or sound by ear for this version.

# Air 1.11.0 and Racing 1.9.1 evidence

The owner asked for both fixes to be pushed and published, 2026-12-30. Source is 78278c1 on release/air-1.11.0-racing-1.9.1, one commit with the same files as the local editor branch. Tags air-v1.11.0, racing-v1.9.1 and the combined nightshift-2026.12.30 (Latest). Feeds changed in 1cd3cd1. Launcher 1.3.0 is the same file as before. Not merged into main.

- **Tests.** All 64 Air runs passed. Racing: 11 of 16 passed. touch_test, room_ui_test, duel_test, controls_test and p2p_race_test failed, and fail the same way on the code before the fix. p2p_race_test needs a share argument that was not given.
- **Racing notice.** On the Android 15 emulator 1.9.0 ignored Cancel, OK and the X. In 1.9.1 all three and the back button worked by touch.
- **Windows builds.** One Docker build from a clean clone, no script or shader errors. Packed Air started with 16 aircraft and flew. Packed Racing started and showed the notice.
- **Android builds.** Version codes 211 and 191, arm64-v8a and x86_64, 16 KB aligned, same certificate as before. The first Racing import crashed after its last step, so Racing was imported and exported again without a crash.
- **Crossplay.** The packed Windows Air hosted the Android APK online for 45 s: direct, about 20 ms, no loss, chat shown both ways. Same computer.
- **Public files.** All 22 match the tested files. Launcher 1.3.0 on Windows updated Air 1.10.1 and Racing 1.9.0, rolled back and forward. The Android launcher updated both.
- **Seen, not fixed.** The wide Multiplayer page and the can_process warning from 1.10.1. The Android back button leaves Air during a match.
- **Not tested.** Physical phones, controllers, two real networks, an invite between two released builds, Racing 1.9.1 in a room with 1.9.0 (its network code is unchanged), saved files compared before and after the update.

# Air 1.10.1 Android evidence

The owner asked for the APK. Uploaded to air-v1.10.1 on 2026-12-28 as a new file, and added to the Air feed in ce484fc. Built from 6be1305, which differs from the tag only in air/ui/hud.gd. The Windows EXE and the existing release files are unchanged.

- **APK.** com.randomahhhh31creator.nightshiftair.play, 1.10.1, version code 201, arm64-v8a and x86_64, all six libraries 16 KB aligned, signature v2 and v3, same certificate as 1.9.0.
- **Frame rate fix.** The first build flew at 6 FPS on the emulator against 33 to 60 for 1.9.0. The HUD's circles, arcs and polygons each made a GPU buffer every frame. Drawn as lines and four-point shapes it gave 43 to 46 FPS. Full Air suite passed on 6be1305.
- **Android 15 emulator, x86_64, 16 KB pages.** Launcher 1.3.0 offered 1.10.1 to an installed 1.9.0 and updated it with both save files unchanged. Fire, stick mode, throttle, brake, afterburner, flare, chaff, weapon, view, zoom, track and menu worked by touch. Clouds and aircraft rendered. An audio player started.
- **Crossplay.** The released Windows package hosted the Android APK and each shot the other down. Android then hosted, Windows joined and the match started. Same computer, direct connection.
- **Slower start.** About 30 s to the menu on the emulator, against 5 s for 1.9.0. 1.1 s is game code. The rest is the first draw of each shader, about 2.4 s each there, repeated on every start. Not measured on a phone.
- **Seen, not fixed.** The briefing describes mouse and keyboard on touch screens. In a room the multiplayer status line widens the menu past the screen edge. One can_process engine warning while joining.
- **Not tested.** A physical phone, sound by ear, two real networks, arm64 at run time, two fingers at once.

# Air 1.10.1 evidence

Windows only at first. The owner asked for this build in the launcher. Published 2026-12-28 from 99b2c37 on gameplay/air-simcade-overhaul as air-v1.10.1. The branch is not merged. Only release/air.json and release/air.md changed on main (61bdef6). GitHub Latest is still v1.9.0.

- **1.10.0 withdrawn.** The Docker allow list missed new shaders, sounds and models, so that EXE could not start. It was public for a few minutes, never in the feed, and is now a draft. The build now receives every Air game file and fails on script errors.
- **EXE.** One Docker build from a clean clone. The smoke test and a scripted match from the packed resources ran without script errors. The public files match the tested files.
- **Windows update.** The update code of the published launcher 1.3.0 went from 1.9.0 to 1.10.1 with the live feed, rolled back, and returned.
- **Regression.** The full Air suite passed on 78d3dc3. Later commits changed only the build files, the version and notes.
- **Android.** No APK until the upload above.
- **Not tested.** Real controllers, sound by ear, two real homes, and a second build for identical hashes.

# Release 1.9.0 evidence

Racing and Air 1.9.0, launcher 1.3.0 unchanged. The owner approved merging PR 1, pushing main, tagging and publishing. Game source is 14d474f. Published 2026-12-28 from 51ff7de. A fresh GitHub checkout of it built the same EXEs.

After publishing, all 22 public files matched the tested files. Against the live feeds, Windows launcher 1.3.0 and the launcher from v1.7.2 both updated Racing and Air from 1.8.0 to 1.9.0 and rolled back. On the emulator, Android launcher 1.3.0 updated both games through the system installer with settings and keys unchanged. Launchers before 1.3 on Android were checked against source only.

- **Tags.** v1.9.0 is the combined release and GitHub Latest, for launchers before 1.3 and the README links. Launcher 1.3.0 rejects the tag v1.9.0 in a feed, so racing-v1.9.0 and air-v1.9.0 hold the same files for the feeds.
- **Windows builds.** Two sequential uncached Docker builds from fresh clones gave identical hashes for all three EXEs. The launcher matches the published 1.3.0. Packaged host and guest games connected over live signaling in Racing and Air. Saves from 1.8.0 were unchanged after starting 1.9.0.
- **Windows update.** The offline fixture passed with the real 1.8.0 files installed and the real 1.9.0 files served: fresh install, upgrade, invalid URL, truncated, corrupted and cancelled downloads, rollback and isolation.
- **Android builds.** Same package names, version code 190, arm64-v8a and x86_64, WebRTC library in both, 16 KB alignment, APK signature v2 and v3. The signing certificate matches 1.8.0.
- **Android 15 emulator, x86_64, 16 KB pages.** Installing 1.9.0 over 1.8.0 kept every settings and key file unchanged. Both games started, and `--net-check` reported the library, signaling and UDP as OK. An Android guest played a Windows host in both games. When the emulator froze for about 300 ms, Racing corrected the guest's car by up to 9.6 m. Outside those moments corrections were mostly under 0.15 m.
- **Old rooms.** 1.9.0 joined real 1.8.0 hosts in a Racing grid, a Racing duel and an Air duel.
- **Regression.** All suites matched 1.8.0. room_ui_test.gd and touch_test.gd fail at the same lines in both versions. The backend test was not run (no Node 24).
- **Not tested.** Two real homes, mobile networks, physical phones, arm64 at run time and browsers.

# Release 1.8.0 evidence

Published with owner approval on 2026-12-28 as v1.8.0 at 77fe39f. The public assets match the feed digests. The Windows launcher detected all three feeds. The notes below were written before publication.

Branch integration/independent-releases descends from public bd73e33. The contributor command was repeated on a fresh clone from GitHub with the unpublished branch fetched locally. Cached outputs matched all three Windows candidate hashes. Game and launcher build source c2b28e1 includes Racing ed11b55 and a curated Air source snapshot from 1b7841d. The separate Air history stays intact locally. No repository history was rewritten. Preserve the previous combined 1.7.2 release.

- Clean local clone, uncached Docker BuildKit export with Godot 4.5 passed for three Windows binaries. Nested-project skip warnings during Racing import are expected. Air is imported separately. Windows GPU smoke passed garage, both direct consent gates, grid, race, motor audio, return and Air tracking with visible AIM cursor. WPF launched, both game cards, launcher update and offline mode appeared.
- Godot editor tests passed for controls, views, two ground impacts, both room security suites including LAN ticket rejection and a 12-seat in-memory grid deadline. Packaged Air recovered at 100 HP after both impacts and passed a local host/guest room test (guest joined on frame 4). Packaged Racing host and guest recorded 90.000000 and 89.999997 simulation seconds with DNF and successful rematch. Matching candidates only. No remote performance claim.
- Windows offline fixture passed fresh installs, legacy file replacement, per-game isolation, invalid URLs, truncated or corrupted files, cancellation, retry, rollback and side-by-side launcher recovery using staged EXEs and previous release files. WPF self-update handoff was simulated.
- Android export, alignment, APK signature validation and comparison to the three previous signing certificates passed. Game versions 1.8.0 (180), launcher 1.3.0 (130). No installed emulator or attached device. Live package replacement, rollback, phone input, Android crossplay and Android delivery from the public feed remain pending. Prior launcher compatibility checked against source.
- Reviewed tracked file types, configuration, asset credits, history and screenshot previews. Gitleaks 8.30.1 redacted history scans found no matches across 29 Nightshift commits and 49 Air commits at bd939e0. The clean checkout also scanned without matches. No signing material belongs in Git. The app contains public service URLs. The sample grid image contains a synthetic invite. Scans cannot exclude every possible secret or establish ownership.
- See ../THIRD_PARTY_NOTICES.md, ../music/CREDITS.txt, ../air/ASSET_MANIFEST.md and ../air/THIRD_PARTY_NOTICES.md. Third-party redistribution requires attribution and applicable share-alike terms. Retain the stricter airport archive terms. Project-origin material relies on owner provenance. Project-wide licensing remains an owner decision.

Before promotion test on Android hardware, repeat WAN measurements separately and get owner approval for any public action. After authorized staging verify a fresh GitHub checkout, hosted manifests, checksums and legacy client delivery before wider rollout.
