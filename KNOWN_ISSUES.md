# Known issues
- Direct online rooms are new in 1.9.0. Two real homes, mobile networks, physical Android devices and browsers are untested. Two routers that both use a new port per destination cannot connect until a [TURN server](deploy/README.md) exists. The HUD says DIRECT even if a configured TURN server carries the traffic. People in a room can see addresses, see [details](NETWORK_SECURITY.md).
- Direct rooms and 1.8.0 cannot join each other. 1.8.0 shows a timeout for a new code. 1.9.0 can still join a 1.8.0 room. The 1.8.0 relay loses about 40% of host updates to the public broker's message cap. LAN is unencrypted.
- The public signaling server has no service guarantee. Rooms cannot open while it is down.
- room_ui_test.gd and touch_test.gd fail on an assertion here, and failed the same way before the direct room work.
- Use matched game builds. Android was tested only on an x86_64 emulator, not on a phone. If a device freezes for a moment in an online race, its car can jump a few metres when it catches up.
- Launchers before 1.3 track the GitHub Latest release, which is the combined v1.9.0. Upgrade the launcher once and stop using older launchers to avoid an older Windows game download. Windows self-updates require opening the new copy. Android recovery after a successful install needs a newer signed build.
- Unreleased Air overhaul and combat sandbox: see [progress and known issues](DEVELOPMENT_PROGRESS.md).
- No project-wide license has been selected. Keep the separate third-party notices with distributions. APK signing and private build configuration stay outside Git.
