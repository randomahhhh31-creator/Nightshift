# Testing direct multiplayer with a friend

You need two computers on different internet connections and the same test build on both. Do not test with both computers on one router. That skips the part that matters.

## Before you start

1. Send your friend `Nightshift.exe` and `NightshiftAir.exe` from the test build, or its zip. Both players compare the SHA-256: `Get-FileHash .\Nightshift.exe`.
2. Keep these files in their own folder. Run them directly, not through the launcher, which would offer the published version. Saves are shared with the installed game.
3. Windows may warn about an unknown publisher, because the games are not signed. If Windows Firewall asks, allow private and public networks for the test.
4. In PowerShell, in that folder, each player runs `.\Nightshift.exe -- --net-check` and notes the last line. It contains no address.

## Racing

1. Host: **Duel → Host Online**, accept the note about IP addresses, then copy the room code and send it privately.
2. Guest: **Join Code**, paste, **Join**. Note how long it takes.
3. Race at least three minutes with the AI off, then once with AI. Drive side by side and make contact.
4. Swap who hosts and repeat. If one direction fails, the other may work.

## Air

1. Host: menu (F2) → **Multiplayer → Host Online**, copy the code, wait for the friend, then **Start Match**.
2. Guest: paste the code and choose **Join Code**.
3. Fly close formation, then try cannon, heat and radar shots, flares and chaff from both sides.

## Interruptions

During a race, the guest turns Wi-Fi off for about three seconds, then in a later race for ten. Play should resume without rejoining.

## What to send back

- Whether each join worked, how long it took and both `--net-check` last lines
- The HUD line during play: delay, loss and update rate
- From `%APPDATA%\Godot\app_userdata\Nightshift` and `Nightshift Air`: the newest `p2p-host-*.csv` and `p2p-guest-*.csv` from both computers. They hold timing only, with no names, addresses or codes
- Anything that looked wrong and roughly when

## Reading the result

| HUD or CSV | Good | Look closer |
|---|---|---|
| Delay p50 | 20–100 ms within a country | over 200 ms |
| Loss | under 2% | over 5%, often Wi-Fi |
| Updates | 60 Hz up to 3 guests, 30 Hz above | much lower than that |
| max_state_gap_ms | under 100 | repeated values over 300 |
| max_correction_m, Racing | under 0.5 | repeated values over 2 |

"The networks blocked a direct connection" after about 20 seconds means neither router allowed a path. Try a phone hotspot on one side. If both `--net-check` results say the router uses a new port for every destination, only a TURN server helps.

To compare with 1.8.0 relay rooms in the same build, the host starts `Nightshift.exe -- --net-transport=legacy` and uses **Host 12**. The guest joins normally.
