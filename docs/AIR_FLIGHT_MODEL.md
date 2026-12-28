# Air flight, control and damage

How an aircraft in `air/` flies, how the mouse steers it, and what damage does. Enjoyment comes before realism. Real numbers are used where they make the aircraft behave believably.

## One physics step (`flight/jet.gd`)
1. **Air data.** Speed, angle of attack, sideslip, air density by height, Mach. Air movement inside cloud (`gust`) is subtracted first.
2. **Two half wings.** Each has its own angle of attack from the roll rate, and its own condition. Roll damping, a dropping wing near the stall and the pull toward a damaged wing follow from this. They are not scripted.
3. **Lift** rises in a straight line, rounds off, then falls to a flat plate past the stall angle.
4. **Drag** is parasite, induced (lift squared), transonic rise, separated flow, sideslip, torn skin, gear and air brake. A hard turn therefore costs speed.
5. **Thrust** follows the throttle through a spool delay, falls with height, and scales with engine condition. Throttle above 100% is afterburner.
6. **Ground effect** adds lift and cuts induced drag within one wingspan of the ground.
7. **Moments.** Stability and damping come from the tail and fin. The flight computer then finds the elevator, rudder and aileron deflection that gives the wanted rate. Deflection is limited, and its power scales with dynamic pressure and tail or aileron condition. Low speed or a shot-off tail means less control.
8. **Wheels** are three sprung rays with steering, side grip and brakes.

The energy curves come from 1.9.0, which matched published F-16 excess power at 4.6 km. JSBSim's F-16 (GPL) was read for typical values only. None of its code or data is included.

## Aircraft
`flight/airframe.gd` lists every value. Each aircraft is one file in `flight/airframes/`, edited in the Godot inspector.

| | Raven | Warden | Gnat |
|---|---|---|---|
| Role | Multirole | Heavy, fast, tough | Light, slow, hard-hitting guns |
| Settled full-power turn at 1500 m | 19.3°/s at 147 m/s | 17.2°/s at 152 m/s | 25.6°/s at 143 m/s |

The turn is measured by `tests/aero.gd`.

## Mouse aim (`flight/pilot.gd`, `plan`, `instruct` and `command` in `jet.gd`)
The mouse turns a direction in the world. It has no limit from the screen or the nose. The camera turns onto that direction, and the aircraft follows as fast as its physics allow. The instructor plans one acceleration that swings the flight path to the aim and carries the weight. It rolls to put lift along that direction, then pulls. It only asks for body rates, so it is bound by the same surfaces, stall and damage as a person.

- Before the first playtest the aim was held within 90° of the nose, and the camera turned only part of the way toward it. The cursor therefore drifted to the side of the screen and stopped there.
- With the aim far behind, the instructor keeps turning the way it was asked (`plan`), so it does not reverse halfway.
- The horizon levels itself, except near straight up or down, and while upside down with the mouse moving. Otherwise a loop would turn into a push.
- Keys, stick or touch take over one axis at a time. While pitch is held, the instructor stops rolling. On release the axis returns over 0.45 s without a kick.
- The limiter holds angle of attack below 89% of the stall angle and g below the aircraft's limit. It can be turned off in Settings. Stalls are only possible with it off.
- Gear lowers and raises itself unless the pilot uses the gear key or turns this off.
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
| Direction | Mouse | Left stick looks around, or moves the aim with PAD / ASSISTED |

Everything can be changed in the menu, including pitch inversion for keys and stick. Saved layouts from earlier versions are moved to the new defaults only where the pilot had not changed them. A stick axis has a dead zone, which grows a little while the other axis is pushed, then a curve, sensitivity and smoothing. All are in Settings.

## Afterburner (`light` in `pilot.gd`, `warm` in `jet.gd`)
Throttle up stops at 100%. A second press lights the afterburner (130%) until throttle down. Heat rises while it burns. At full heat it cuts out and cannot be lit until heat is back to 45%. Heat never resets on a press, so tapping gains nothing. `burner_time` and `burner_cool` in each airframe file set seconds to full heat and to cool completely: Raven 16 and 24, Warden 22 and 34, Gnat 12 and 17. The AI flies under the same rule.

## Cannon and marks (`combat/ballistics.gd`, `ui/hud.gd`)
Shells leave at 900 m/s plus the aircraft's own speed and fall at 32 m/s², about three times real gravity, so the drop can be seen: 4 m at 450 m, 16 m at 900 m. Players, guests, the AI, tracers and all marks use these constants.

| Mark | Meaning |
|---|---|
| White ring, AIM | Where you asked to go. The mouse moves it |
| Green cross, GUNS | Where the nose and gun point now. The two ticks below show the drop at 450 and 900 m |
| Blue winged circle, PATH | Where the aircraft is really moving |
| Amber circle, SHOOT HERE | Put the green cross on it to hit the selected target. Allows for flight time, drop and the target's turn |

Within 1.3° of the amber mark the shells are pulled 70% of the remaining way. The pull fades out by 2.6°.

## Missiles and decoys (`combat/seekers.gd`)
All numbers are invented for play. A decoy gives a chance, never a certainty. The chance depends on missile type, distance, direction and the target's engine. Flares work on heat missiles and chaff on radar missiles. A lit afterburner cuts a flare's chance to about a quarter. Chaff works best when the missile comes from the side. A fooled missile flies at the decoy for one to two seconds and may then find the aircraft again. Pilots at both ends get a message. Decoys are limited to ten each and one drop per 0.6 s, also for the AI.

## AI pilots (`combat/tactics.gd`)
Every 0.12 to 0.5 s the pilot scores 13 states (searching, approaching, pursuing, gun attack, missile attack, defensive, repositioning, energy recovery, disengaging, returning, stall recovery, damaged recovery, terrain avoidance). The highest score wins. The current state gets a small bonus against flicker. Aircraft, weapons, lock times, afterburner and decoys are the same as a player's. Skill changes decision rate, reaction time, aiming error, burst length, sight range and courage. AI jets arrive 3.3 to 3.9 km ahead of a player, facing them. They turn hard at the enemy the whole time and only match its speed close behind it. When someone stays behind them they dive away once and pull back up into the pursuer.

The box above the target shows the real state. F3 or Settings opens the reasons and scores. Guests receive the state, not the reasons.

## Combat sound (`combat/radio.gd`)
World sounds play from their place in 3D and arrive late by distance. Explosions blend from a sharp recording nearby to a low rumble far away, and never repeat the same recording twice in a row. One event reported twice within 70 ms and 50 m plays once. Voices are fixed: 14 in the cockpit, 18 in the world.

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
