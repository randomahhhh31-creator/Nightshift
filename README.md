# Nightshift

A Godot 4.5 arcade racer with four cars, seven circuits, up to twelve AI opponents and two-player online races.

[Windows launcher](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/NightshiftLauncher.exe) · [Windows game](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/Nightshift.exe) · [Android APK](https://github.com/randomahhhh31-creator/Nightshift/releases/latest/download/Nightshift.apk) · [Releases and checksums](https://github.com/randomahhhh31-creator/Nightshift/releases/latest)

![Driving in Halcyon with the touch controls visible](docs/touch.jpg)

## Windows

Run NightshiftLauncher.exe on 64-bit Windows with .NET Framework 4.8. Click **Install** and then **Play**. Godot is embedded in the game. The launcher uses the latest stable release on this repository. It compares SHA-256 digests and replaces the game only after verifying the download. Use **Roll back** to restore the previous build. Play is available offline once installed.

The launcher manages %LOCALAPPDATA%\Nightshift\Game. A standalone copy elsewhere stays separate. Both use the same Windows profile for saves. Put personal music in a Radio folder beside the game executable. [Driving and radio instructions](PLAY.txt)

## Android

Install the signed APK on a 64-bit ARM or x86-64 Android device with Android 7.0 or newer and OpenGL ES 3.0. Download new APK releases over the existing installation for updates. The APK has been checked for signature and alignment. Physical phone performance has yet to be measured.

Tap either side of the garage rows to choose a circuit, car, grid size or lap count. Tap **Race**. Use the arrows with your left thumb and the pedals with your right. Slide to **65% Gas** to feather the throttle. Tap **Slide** while turning to start a drift. Release the throttle or countersteer to recover. Manual gears can be enabled from the garage.

## Two players

Use the same release. Choose your cars first. The host chooses the circuit and laps. Open **Two player** (U on PC), select **Host online** (H), copy the private code (C), then send it to the other driver. They choose **Join code** (J), paste the code and confirm. The race starts automatically. LAN hosting is also available.

Online rooms connect to the shared EMQX MQTT broker over secure WebSockets on port 8084. Messages are encrypted and authenticated using the private invite. Keep the code private. The shared service can be unavailable or slow. LAN and single-player modes run without it.

## Build from source

Open project.godot in Godot 4.5, import assets, then run with F5. Use the matching export templates. For desktop touch testing pass `-- --touch` and inject Godot screen-touch events or use a touch display.

- **Windows** — export the Windows preset. It embeds the pack in one executable.
- **Launcher** — run `./launcher/Build.ps1` in PowerShell on Windows. This compiles the WPF launcher and embeds the UI and cover.
- **Android** — configure the JDK and Android SDK in the Godot editor. Export the Android preset, then run zipalign and apksigner on the unsigned file. Use your own private signing key for a fork. Increment the Android version code on every release.
- **Releases** — publish Nightshift.exe, NightshiftLauncher.exe and Nightshift.apk as assets of a stable GitHub release. Keep the Windows game filename unchanged. Forks should change the repository constant in launcher/Launcher.cs.

The main scene is built at runtime. race.gd handles presentation, touch.gd handles the mobile interface, drive.gd and chassis.gd simulate the cars, and course.gd and world.gd construct tracks. duel.gd and room_relay.gd handle multiplayer.

### Tests

```
godot --headless --fixed-fps 60 --script controls_test.gd
godot --script touch_test.gd --fixed-fps 60 -- --touch
godot --headless --script circuit_test.gd
```

See [audio and music credits](music/CREDITS.txt) for individual asset licenses. Godot and third-party notices are available through Credits in the garage.
