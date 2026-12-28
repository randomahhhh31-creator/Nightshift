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

## Mouse aim (`flight/pilot.gd`, `instruct` and `command` in `jet.gd`)
The mouse moves a point in the world, not the stick. The instructor plans one acceleration that swings the flight path to that point and carries the weight. It rolls to put lift along that direction, then pulls. It only asks for body rates, so it is bound by the same surfaces, stall and damage as a person.

- Keys, stick or touch take over one axis at a time. On release the axis returns over 0.45 s without a kick.
- The limiter holds angle of attack below 89% of the stall angle and g below the aircraft's limit. It can be turned off in Settings. Stalls are only possible with it off.
- Gear lowers and raises itself unless the pilot uses the gear key or turns this off.
- The camera is placed every drawn frame from the smoothed aircraft. It must keep `physics_interpolation_mode` off, or Godot smooths it twice and it trails far behind at low frame rates.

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
The host decides all damage. Part levels are sent in 4-bit steps, and the host flies with the same rounded steps, so a guest predicts a damaged jet with the same numbers. Turbulence in cloud depends on position and match time, and the guest replays it with the host's clock. Weather is one number sent reliably. No cloud data is sent.

A room carries a build number (`BUILD` in `network/air_room.gd`). 1.9.0 and this version cannot fly together. Both sides get a message that the versions differ.

## Clouds (`world/air.gdshader`, `world/sky.gdshaderinc`, `world/weather.gd`)
One full-screen pass marches through a cloud field built from a repeating noise texture, with a 3D noise texture for near detail. `sky_bank()` in the shader and `bank()` in `weather.gd` describe the same field and must be changed together. The game uses `bank()` for reduced visibility, seekers and turbulence.

Graphics levels change step count, light samples and near detail. Cloud positions, haze and mist are the same at every level, so no setting shows a pilot more.
