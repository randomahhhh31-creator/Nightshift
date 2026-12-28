# Working in Nightshift
Read README, CONTRIBUTING, ARCHITECTURE, KNOWN_ISSUES, NETWORK_SECURITY, release/README and release/AUDIT first. Check status and recent commits. Preserve existing work, native Godot exports and previous working binaries. Work on a branch, checkpoint significant changes and record tests, limitations and next steps locally.
Keep Racing and Air separate. Use existing GDScript conventions and Godot 4.5. Test each affected game, both ends of protocol changes and the pinned Docker export. Keep matching security checks in both room transports, and p2p/ identical to air/p2p/. Use a disposable profile for tests. Keep private keys, tokens, local paths, real player data and room codes out of Git and builds. Preserve asset attribution. No public pushes, merges, deployments, purchases or releases without explicit owner approval.

## Shared handoff
If `LOCAL.md` exists (Git-ignored), read it for tool paths on this machine before installing anything. Update this section when project state changes.

State on 2026-12-28, after 1.9.0:
- Racing 1.9.0, Air 1.9.0 and launcher 1.3.0 are published with owner approval as v1.9.0 (GitHub Latest), racing-v1.9.0 and air-v1.9.0. Evidence is in release/AUDIT. No further release is approved.
- Editor tests, two clean Docker builds and Android emulator checks passed for 1.9.0. The backend test was not run (no Node 24).
- Pending: physical Android install, update and rollback; physical controller; WAN tests from India. The backend request-size limit in backend/ is not deployed.
- Networking: the owner chose direct player-to-player rooms over the public relay, with addresses visible to people in a room and one notice. Online rooms in both games now use WebRTC through p2p/ (see p2p/README.md). MQTT carries setup messages only. 1.8.0 rooms remain behind transport=legacy and old codes. Measurements are in NETWORK_SECURITY, simulated and same-computer only. Next: the owner tests with a remote friend using REMOTE_TEST.md. Do not deploy servers without explicit approval.
- TURN and private signaling containers are in deploy/, not deployed. If joining fails, explain why. Never move gameplay to MQTT silently.
- air/ is the only public copy of Air. It came from a private Air repository whose history must not be imported here. Its notes about publishing do not override the approval rule above.

Air overhaul on branch gameplay/air-simcade-overhaul, 2026-12-28: new flight model, part damage, world, sound and HUD. Read DEVELOPMENT_PROGRESS.md and docs/AIR_FLIGHT_MODEL.md. Air 1.9.0 cannot join its rooms. The owner's two playtests are worked in: free mouse aim, new bindings, afterburner endurance, new AI, shell drop, decoy chances, combat sound (room build 21). On 2026-12-28 the owner asked for this build in the launcher, so Air 1.10.1 is released for Windows from this branch as air-v1.10.1. The 1.10.0 build could not start because the Docker build left files out. It was withdrawn before the feed changed and stays a draft: do not publish it. The branch is not merged. The 1.10.1 APK was added the same day, built from 6be1305 (HUD drawing only), also on request. Never push a feed that release/Check.ps1 rejects. Open on Android: start takes about 30 s on the emulator, and no physical phone has run it. No further release is approved. Next: third playtest, then a real phone, controller and online match.

Owner preference for new content: use existing freely licensed assets and tested open-source code rather than generating art, audio or models. Record source and license in the asset manifest or notices.
