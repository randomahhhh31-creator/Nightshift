# Working in Nightshift
Read README, CONTRIBUTING, ARCHITECTURE, KNOWN_ISSUES, NETWORK_SECURITY, release/README and release/AUDIT first. Check status and recent commits. Preserve existing work, native Godot exports and previous working binaries. Work on a branch, checkpoint significant changes and record tests, limitations and next steps locally.
Keep Racing and Air separate. Use existing GDScript conventions and Godot 4.5. Test each affected game, both ends of protocol changes and the pinned Docker export. Keep matching security checks in both room transports, and p2p/ identical to air/p2p/. Use a disposable profile for tests. Keep private keys, tokens, local paths, real player data and room codes out of Git and builds. Preserve asset attribution. No public pushes, merges, deployments, purchases or releases without explicit owner approval.

## Shared handoff
If `LOCAL.md` exists (Git-ignored), read it for tool paths on this machine before installing anything. Update this section when project state changes.

State on 2026-12-28:
- Racing 1.8.0, Air 1.8.0 and launcher 1.3.0 are published with owner approval. Remote main and tag v1.8.0 are 77fe39f. No further release is approved.
- Editor tests in CONTRIBUTING passed at 77fe39f in a fresh clone. The backend test was not run (no Node 24). Docker was not rebuilt.
- Pending: physical Android install, update and rollback; physical controller; WAN tests from India. The backend request-size limit in backend/ is not deployed.
- Networking, branch network/webrtc-p2p: the owner chose direct player-to-player rooms over the public relay, with addresses visible to people in a room and one notice. Online rooms in both games now use WebRTC through p2p/ (see p2p/README.md). MQTT carries setup messages only. 1.8.0 rooms remain behind transport=legacy and old codes. Measurements are in NETWORK_SECURITY, simulated and same-computer only. Next: the owner tests with a remote friend using REMOTE_TEST.md. Do not merge, release or deploy servers before that and explicit approval.
- TURN and private signaling containers are in deploy/, not deployed. If joining fails, explain why. Never move gameplay to MQTT silently.
- air/ is the only public copy of Air. It came from a private Air repository whose history must not be imported here. Its notes about publishing do not override the approval rule above.

Owner preference for new content: use existing freely licensed assets and tested open-source code rather than generating art, audio or models. Record source and license in the asset manifest or notices.
