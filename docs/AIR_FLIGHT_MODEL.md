# Air flight, control and damage

How an aircraft in `air/` flies, how the mouse steers it, and what damage does. Enjoyment comes before realism. Real numbers are used where they make the aircraft behave believably.

## One physics step (`flight/jet.gd`)
1. **Air data.** Speed, angle of attack, sideslip, air density by height, Mach. Air movement inside cloud (`gust`) is subtracted first.
2. **Two half wings.** Each has its own angle of attack from the roll rate, and its own condition. Roll damping, a dropping wing near the stall and the pull toward a damaged wing follow from this. They are not scripted.
3. **Lift** rises in a straight line, rounds off, then falls to a flat plate past the stall angle.
4. **Drag** is parasite, induced (lift squared), transonic rise, separated flow, sideslip, torn skin, gear and air brake. A hard turn therefore costs speed.
5. **Propellers** turn power into pull: power divided by speed, up to a limit. Strong when slow, weak when fast. No afterburner heat for heat seekers.
6. **Thrust** of jets follows the throttle through a spool delay, falls with height, and scales with engine condition. Throttle above 100% is afterburner.
7. **Ground effect** adds lift and cuts induced drag within one wingspan of the ground.
8. **Moments.** Stability and damping come from the tail and fin. The flight computer then finds the elevator, rudder and aileron deflection that gives the wanted rate. Deflection is limited, and its power scales with dynamic pressure and tail or aileron condition. Low speed or a shot-off tail means less control.
9. **Wheels** are three sprung rays with steering, side grip and brakes.

**Thrust to weight** follows the published thrust of the real aircraft at combat weight (half fuel, air-to-air load), without / with afterburner: RAVEN .70/1.18, WARDEN .76/1.24, GNAT .54/.69, SPECTRE .95/1.26, SHRIKE .69/1.06, BOREAL .73/1.17, LONGBOW .74/1.20, ORCA .51/.88, FALCHION .74/1.20, MULE .58/.88, DART .55/.95, SABLE .44/.57 (the real one had no afterburner, the boost is ours). Propellers have the real engine power and keep it better with height. `Airframe.ram` turns that into thrust in flight: an installed engine gives less than on the test stand, the basic engine stays level with speed, the afterburner grows with it. Some of these figures, and the way thrust changes with speed, are estimates. Lift drag was then fitted so that RAVEN still holds the published F-16 turns at 4.6 km (`tests/chart.gd`). Tests: `tests/power.gd`, `tests/chart.gd`.

The energy curves come from 1.9.0, which matched published F-16 excess power at 4.6 km. JSBSim's F-16 (GPL) was read for typical values only. None of its code or data is included.

## Aircraft
`flight/airframe.gd` lists every value. Each aircraft is one file in `flight/airframes/`, edited in the Godot inspector.

| Aircraft | Kind | Settled full-power turn at 1500 m, loaded |
|---|---|---|
| RAVEN, WARDEN, ORCA, FALCHION | Fourth generation | 15.7, 14.7, 13.0, 17.7°/s |
| SPECTRE, SHRIKE, BOREAL, LONGBOW | Stealth, weapons inside | 16.7, 14.6, 16.0, 14.5°/s |
| MULE, DART | Third generation | 12.8, 12.4°/s |
| GNAT, SABLE | Early jets | 17.0, 14.4°/s |
| BRONCO, KESTREL, WASP, CICADA | Propeller, at 72 to 91 m/s | 17.2, 22.2, 18.2, 26.2°/s |

All values are for play and do not describe real aircraft. The turn is measured by `tests/aero.gd`.

## Mouse aim (`flight/pilot.gd`, `plan`, `instruct` and `command` in `jet.gd`)
The mouse turns a direction in the world. It has no limit from the screen or the nose. The camera turns onto that direction, and the aircraft follows as fast as its physics allow. The instructor plans one acceleration that swings the flight path to the aim and carries the weight. It rolls to put lift along that direction, then pulls. It only asks for body rates, so it is bound by the same surfaces, stall and damage as a person.

- Before the first playtest the aim was held within 90° of the nose, and the camera turned only part of the way toward it. The cursor therefore drifted to the side of the screen and stopped there.
- With the aim far behind, the instructor keeps turning the way it was asked (`plan`), so it does not reverse halfway.
- The horizon levels itself, except near straight up or down, and while upside down with the mouse moving. Otherwise a loop would turn into a push.
- Keys, stick or touch take over one axis at a time. While pitch is held, the instructor stops rolling. On release the axis returns over 0.45 s without a kick.
- Pitch or yaw by hand takes the aim along (`carry` in `pilot.gd`), so the nose stays where it was left instead of going back to the mouse. An aim still ahead of the pull is left alone. In free look and while vectoring, any hand input puts the aim on the nose and the view goes with the aircraft. `carry_rate` in `tuning/controls.gd`. Test: `tests/hands.gd`.
- Steep or upside down the instructor pulls to the limiter and counts gravity, so going over the top with the mouse is as quick as with the stick.
- The limiter holds angle of attack below 89% of the stall angle and g below the aircraft's limit. It can be turned off in Settings. Stalls are only possible with it off.
- Gear lowers and raises itself unless the pilot uses the gear key or turns this off.
- The view keeps the horizon level. It stays upside down only during one continuing pull over the top or under the bottom, so a loop has no flip. Once that pull stops, turns back or goes sideways the view rolls upright in under a second.
- The camera is placed every drawn frame from the smoothed aircraft. It must keep `physics_interpolation_mode` off, or Godot smooths it twice and it trails far behind at low frame rates.

## Bindings (`flight/controls.gd`)
| | Keyboard and mouse | Controller |
|---|---|---|
| Pitch up, down | W, S | Right stick up, down |
| Roll | A, D | Right stick left, right |
| Yaw | Q, E | LB, RB |
| Throttle | Shift, Ctrl | Triggers |
| Afterburner | Shift again at 100% | Right trigger again at 100%, or B |
| Flare, chaff | F, C | D-pad left, right |
| Fire | Left mouse | A |
| Guns: both, first, second | 1 | Hold X |
| Point the nozzles with pitch and roll (hold) | Space or mouse 4 | LB and RB together |
| Vectoring on, off | Y | Not set |
| Full screen or window | F11 | Not set |
| Target nearest to where you point, again for the next | T | Y |
| Write to the room in flight | Enter | Not set |
| Accept, dismiss an invite | J, N | D-pad up, down while it shows |
| Direction | Mouse | Left stick looks around, or moves the aim with PAD / ASSISTED |

Everything can be changed in the menu, including pitch inversion for keys and stick. Saved layouts from earlier versions are moved to the new defaults only where the pilot had not changed them. A stick axis has a dead zone, which grows a little while the other axis is pushed, then a curve, sensitivity and smoothing. All are in Settings.

## Thrust vectoring (`steer_nozzles`, `loose` in `jet.gd`)
SPECTRE moves its nozzles up and down, BOREAL in every direction. The nozzles turn the thrust, so their moment is thrust × sine of the angle × distance to the nozzles. It depends on the engine and not on airspeed, and thrust pointed sideways no longer pushes forward. Two nozzles moving opposite ways also roll the aircraft.

- **Hands off**: the flight computer shares each wanted moment between the nozzles and the tail. Below about 330 km/h, where the tail has little left, it also opens the angle of attack limit by itself, so the nose keeps following the mouse.
- **Held** (Space, or LB and RB together): the pitch and roll controls point the nozzles directly. Full stick is full travel. They ease back only near the fastest safe rate (`post_stall_rate`). The angle of attack limit rises to 65° (SPECTRE) or 75° (BOREAL). While pitch is held there is no such limit, so a flip goes all the way round without a stop. It opens only when a broadside aircraft would stay inside its g limit, below roughly 650 km/h low down. Faster, it is locked: the stick flies normally and the HUD says TVC LOCKED, the g it would pull and the speed to slow down to (`hand_locked`, `hand_speed`). With pitch and roll left alone the mouse keeps pointing the nose.
- **Off**: Y. The nozzles stay straight.
- The box beside the throttle has one dot for each engine. Dots going up lift the nose.
- AI: Regular and Ace pilots use it now and then for a quick shot at a close enemy well off the nose.

At 200 km/h, by hand, SPECTRE pitches at 62°/s and rolls at 60°/s. With fixed nozzles it is 18 and 36. Values: *Thrust vectoring* group in the airframe file. The numbers are made up for this game. Test: `tests/vectoring.gd`.

## Top speed (`dash` in `jet.gd`)
Nothing changes below Mach 0.88. Past the speed of sound the engine makes up for the drag of the bare aircraft and adds a steady push (`surge`) that fades out at the top speed of the type and in hard turns. `dash` is the top Mach number with afterburner above 9 km, `dash_low` near the sea, `cruise` without afterburner. All are about 85 percent of the real aircraft's at height, so the order and the ratios between types stay right and the 32 km map is still big enough. The range warning comes ten seconds before the edge.

Rushing air cools the afterburner, so it lasts about three times as long when supersonic. Highest level speed reached at 9 km, starting at 830 km/h, with real afterburner heat:

| km/h | | km/h | |
|---|---|---|---|
| WARDEN 2239 | ORCA 2083 | SPECTRE 2060 (1565 without afterburner) | MULE 2030 |
| LONGBOW 2004 | FALCHION 1978 | BOREAL 1862 | DART 1837 |
| RAVEN 1814 | SHRIKE 1492 | GNAT 980 | SABLE 980 |

That table was made with relighting. With one single afterburner run the real thrust of build 26 reaches within 6 percent of the engines before. FALCHION and DART need a second run to pass 1400. Near the sea the fast jets reach 1220 to 1550 km/h. Without afterburner most types stay near the speed of sound. Only SPECTRE, BOREAL and LONGBOW cruise clearly above it. The help past the speed of sound needs the throttle up (`spool`), so pulling it back slows the aircraft.

## Afterburner (`light` in `pilot.gd`, `warm` in `jet.gd`)
Throttle up stops at 100%. A second press lights the afterburner (130%) until throttle down. Heat rises while it burns. At full heat it cuts out and cannot be lit until heat is back to 45%. Heat never resets on a press, so tapping gains nothing. `burner_time` and `burner_cool` in each airframe file set seconds to full heat and to cool completely: Raven 16 and 24, Warden 22 and 34, Gnat 12 and 17. The AI flies under the same rule.

## Guns and marks (`combat/guns/`, `combat/ballistics.gd`, `ui/hud.gd`)
Each kind of gun is a file in `combat/guns/`: muzzle speed, useful range, life, damage, spread, rate, size, sound. An aircraft carries one or two kinds, each with its own barrels and ammunition. The trigger fires both together or the chosen one, and each keeps its own rhythm. Machine gun bullets lose force on the way and spark. Cannon shells keep it and burst.

Each kind goes round its own barrels, in the places given by the airframe file (`gun_at`, `cannon_at`). KESTREL has four machine guns outboard of its two cannon. Tracers differ too (`tracer`, `tracer_every`): machine guns draw long thin needles and only every second or third round glows, cannon shells are short, thick and all bright. Pale yellow is 7.7 mm, red 12.7 mm, amber western 20 mm, green 23, 30 and 37 mm eastern cannon, orange and red the rotary guns. The colours are chosen for play. Other people's fire leans to orange.

| Gun | Useful range | Speed | Damage | On |
|---|---|---|---|---|
| 7.7 mm | 600 m | 760 m/s | 4 | KESTREL, CICADA |
| 12.7 mm | 1000 m | 880 m/s | 11 | BRONCO, SABLE, WASP |
| 20 mm | 900 m | 840 m/s | 24 | KESTREL, CICADA |
| 30 mm short | 550 m | 540 m/s | 62 | WASP |
| 23 mm | 1100 m | 710 m/s | 25 | GNAT, DART |
| 37 mm | 1000 m | 690 m/s | 80 | GNAT |
| 20 mm rotary | 1500 m | 1030 m/s | 17 | RAVEN, WARDEN, SPECTRE, MULE, LONGBOW |
| 25 mm rotary | 1600 m | 1040 m/s | 25 | SHRIKE |
| 30 mm | 1500 m | 860 m/s | 34 | FALCHION, ORCA, BOREAL |

Ranges and speeds are rounded from public figures. Damage is made up. LONGBOW keeps a gun so that it can defend itself up close. Shells add the aircraft's own speed and fall at 32 m/s², about three times real gravity, so the drop can be seen. Players, guests, the AI, tracers and all marks use the same numbers. Test: `tests/guns.gd`.

## Stealth (`hidden` in `combat/arena.gd`, `veil` in `combat/stores.gd`)
Beyond `stealth_range` (SPECTRE 3.0 km, SHRIKE 3.2, LONGBOW 3.5, BOREAL 4.0) nobody hostile gets a marker, a radar dot or a lock, and a lock that was held is lost. Opening a bay or firing a missile shows the aircraft to everyone for five seconds (`stealth_exposed`). The aircraft itself can still be seen with the eye. The AI and ground launchers obey the same rule: an AI that has lost everyone searches a rough 4 km area. A plate at the top of the screen tells the pilot of a stealth aircraft: green UNSEEN, amber when someone is almost close enough, red DETECTED with who and how far to go, or how long until it is hidden again. A sound and a message mark each change, and a ring on the radar shows the distance. Other aircraft show UNSEEN or SEEN BY and a number at the left (`watchers` in `combat/arena.gd`). A guest's computer still receives the position, only the display hides it. Test: `tests/stealth.gd`.

| Mark | Meaning |
|---|---|
| White ring, AIM | Where you asked to go. The mouse moves it. While the camera tracks a target it stays on an oval around the middle, with an arrow and the angle to it |
| Green cross, GUNS | Where the nose and gun point now. The two ticks below show the drop at 450 and 900 m |
| Blue winged circle, PATH | Where the aircraft is really moving |
| Amber circle, SHOOT HERE | Put the green cross on it to hit the selected target. Allows for flight time, drop and the target's turn |

Within 1.3° of the amber mark the shells are pulled 70% of the remaining way. The pull fades out by 2.6°.

## Missiles and decoys (`combat/seekers.gd`)
All numbers are invented for play. Nothing is random: the same situation always ends the same way, and the AI plays by the same rules. Each missile has a meter. A decoy of the right kind dropped inside the missile's window fills most or all of it. Too early or late is worth about a third. A lit afterburner cuts a flare to 30%, a throttled engine helps it. Chaff works best while crossing the missile's path. A hard turn in the last 1.4 s adds the rest. The meter drains slowly, so waiting costs.

Heat seekers follow their real counterparts in outline. EMBER (early Sidewinder) needs the tail and is drawn to flares and the sun. ADDER (AIM-9L/M) locks from any side. SCORPION (R-73, AIM-9X) looks far off the nose and ignores the sun. DRAGONFLY (R-27T) reaches furthest. A cold nose is seen from only 50 to 75% of the distance of a hot tailpipe (`front`), and a lit afterburner shows from every side. Fly in front of the sun (`sun`, in degrees) or stay .8 s in thick cloud and the missile loses you. One thing is not real: a heat seeker gives no warning in reality, here you hear it.

The HUD shows the missile, seconds, window and meter. The full table is in [REUSABLE_SYSTEMS.md](../REUSABLE_SYSTEMS.md).

## AI pilots (`combat/tactics.gd`)
Every 0.12 to 0.5 s the pilot scores 13 states (searching, approaching, pursuing, gun attack, missile attack, defensive, repositioning, energy recovery, disengaging, returning, stall recovery, damaged recovery, terrain avoidance). The highest score wins. The current state gets a small bonus against flicker. Aircraft, weapons, lock times, afterburner and decoys are the same as a player's. Skill changes decision rate, reaction time, aiming error, burst length, sight range and courage. AI jets arrive 3.3 to 3.9 km ahead of a player, facing them. They turn hard at the enemy the whole time and only match its speed close behind it. When someone stays behind them they dive away once and pull back up into the pursuer.

The box above the target shows the real state. F3 or Settings opens the reasons and scores. Guests receive the state, not the reasons.

## Combat sound (`combat/radio.gd`)
Propellers, turbojets and turbofans have their own engine recording, and each aircraft its own pitch. Guns sound by type, and the player's own rotary gun is one continuous roar with a tail. World sounds play from their place in 3D and arrive late by distance. Explosions blend from a sharp recording nearby to a low rumble far away, and never repeat the same recording twice in a row. One event reported twice within 70 ms and 50 m plays once. Voices are fixed: 14 in the cockpit, 18 in the world.

Warning tones run as long as the danger does (`tones` in `combat/radio.gd`): a growl in short bites for a heat lock on you, the same fast and high for its missile, a two-note warble for a radar lock, a hammering high beep for a radar missile. Your own heat seeker growls, low while it looks and high once locked. Your own radar pings, then chirps. The engine gets a little quieter under these tones (`engine_under_tones`). PULL UP shows when the flight path meets the ground, also at a mountainside, within about four seconds. RAVEN, SPECTRE and SHRIKE also say it (`voice` in the airframe file), other jets sound a plain horn, propeller aircraft stay silent.

## Damage (`flight/hull.gd`)
Eight parts: fuselage, two wings, two stabilizers, fin, engine, fuel. A shot is tested against boxes for each part.

| Part | Damaged | Destroyed |
|---|---|---|
| Wing | Less lift and aileron on that side | Breaks off. The jet rolls and goes down within 7 s |
| Stabilizer, fin | Less pitch, roll or yaw power and damping | Breaks off. One stabilizer can be survived |
| Engine | Less thrust, then fire | No thrust |
| Fuel | Leak, then fire | Tank runs dry, engine stops |
| Gear | | Breaks in a hard landing |

A fast dive puts a fire out. Stopping on the runway repairs and rearms. The pilot who last hit a jet keeps the kill for 25 s, also if a crash or a ground launcher finishes it.

Broken-off parts are local effects. Only part levels and flags cross the network.

## Online
The host decides all damage. Part levels are sent in 4-bit steps, and the host flies with the same rounded steps, so a guest predicts a damaged jet with the same numbers. Turbulence in cloud depends on position and match time, and the guest replays it with the host's clock. Weather is one number sent reliably. Afterburner heat, the AI state and decoy counters are part of the state packet. Missile messages are reliable and go only to the shooter and the target. No cloud data is sent.

A room carries a build number (`BUILD` in `network/air_room.gd`). 1.9.0, the first overhaul build and this version cannot fly together. Both sides get a message that the versions differ.

## Clouds (`world/air.gdshader`, `world/sky.gdshaderinc`, `world/weather.gd`)
One full-screen pass marches through a cloud field built from a repeating noise texture, with a 3D noise texture for near detail. `sky_bank()` in the shader and `bank()` in `weather.gd` describe the same field and must be changed together. The game uses `bank()` for reduced visibility, seekers and turbulence.

Graphics levels change step count, light samples and near detail. Cloud positions, haze and mist are the same at every level, so no setting shows a pilot more.
