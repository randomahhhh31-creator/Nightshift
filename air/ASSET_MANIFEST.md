# Asset provenance
Acquired files. Runtime wiring verified separately in TEST_RESULTS. All paths relative to assets/. Retain credits, original URLs, license links and change notes when distributing. CC0 credit optional. CC BY attribution required. CC BY-SA adaptations remain under the same license.
- raven.glb and raven_far.glb · [General Dynamics F-16 – Falcon](https://skfb.ly/oJwTs) by karelkiers, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). [FBX and albedo mirror](https://github.com/Feeflak/Flight-sim/tree/4e9689011c9fb1d306183dc5376faae705a4c0f6/ProjectFiles/Player/Plane%20examples/f16/model) includes License.txt. Changed: turned to Godot -Z, scaled to 15 m, outliers removed, atlas reduced to 512 px (tools/process.py), then cut into wings, tail and body so parts can break off, decimated and given vertex colours (tools/jets.py).
- warden.glb, warden_far.glb and missile.glb · F-15 and missile from [FlightSim](https://github.com/vazgriz/FlightSim/tree/05fe85b8511e74b339a2b92df13b0dc5ba366a10) by Ryan Vazquez (vazgriz), MIT. License in vendor/vazgriz-FlightSim-LICENSE.txt. Changed: cut into parts, decimated, scaled and recoloured.
- gnat.glb and gnat_far.glb · [Mig](https://opengameart.org/content/mig) by Sketlux with yd, CC0. Changed: cut into parts, decimated, scaled and recoloured.
- world/airbase.res, plant.res, array.res, dish.res, truck.res, board.res · built by tools/build_base.gd. Pieces come from Kenney [City Kit Industrial](https://kenney.nl/assets/city-kit-industrial) and [Retro Urban Kit](https://kenney.nl/assets/retro-urban-kit), CC0, retextured. The rest is simple boxes and tubes from the script.
- world/grove*.res, copse*.res, bush.res, rock.res · built by tools/build_plants.gd. The close trees, bushes and rocks are models from Kenney [Nature Kit](https://kenney.nl/assets/nature-kit) 2.1, CC0 ([archive](https://opengameart.org/sites/default/files/Nature%20Kit%20%282.1%29.zip)), recoloured and scaled. License in tools/kit/nature. The distant levels are simple shapes from the script.
- world/ground.jpg · [Poly Haven](https://polyhaven.com) textures aerial_grass_rock, forrest_ground_01, dirt_aerial_02, aerial_beach_01 and snow_02 (1K diffuse), CC0. Reduced to 512 px, evened in brightness and joined into one strip by tools/build_plants.gd.
- world/surfaces.jpg · [Poly Haven](https://polyhaven.com) textures asphalt_02, concrete_floor_worn_001, corrugated_iron_02, rusty_metal_02, metal_plate and factory_wall, CC0. Reduced and joined into one strip.
- hud.ttf · [Share Tech Mono](https://fonts.google.com/specimen/Share+Tech+Mono) by Carrois Type Design, SIL OFL 1.1, unchanged. License in vendor/ShareTechMono-OFL.txt.
- sam.glb · [Missile Launcher Tank](https://opengameart.org/content/missile-launcher-tank) by mutantleg, CC0. [OBJ archive](https://opengameart.org/sites/default/files/launcher_tank.zip). Combined launcher and hull, rotated and scaled to 38 m, textures repacked.
- rock.jpg · Rocky Terrain 02 by Amal Kumar, [Poly Haven](https://polyhaven.com/a/rocky_terrain_02) [1K JPEG](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rocky_terrain_02/rocky_terrain_02_diff_1k.jpg), CC0, unchanged.
## Aircraft and weapons added for the combat sandbox
All [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), from Sketchfab. Attribution required. The in-game names are fictional and no endorsement is implied. Built by tools/roster.py and tools/roster.json. Changed: cut into parts that can break off, control surfaces and propellers separated, decimated, scaled, repainted into one reduced atlas, and a far model made. The .jpg files beside the models come from them and follow the same license.
- spectre.glb and spectre_far.glb · [F22 Raptor](https://sketchfab.com/3d-models/f22-raptor-746d5c554785437cbf5b63e3552856ef) by PedroRB.
- shrike.glb and shrike_far.glb · [Low poly 1:1 USAF F35A](https://sketchfab.com/3d-models/low-poly-11-usaf-f35a-dc727cb5c1404f26b3a29a7e2d50bb2b) by Yi Tsung Lee.
- boreal.glb and boreal_far.glb · [SUKHOI Su-57 PAK FA Low poly](https://sketchfab.com/3d-models/sukhoi-su-57-pak-fa-low-poly-f2364eca8001435b92a9e2e463e17aba) by Med_Mercenary.
- longbow.glb and longbow_far.glb · [J20 V1](https://sketchfab.com/3d-models/j20-v1-860942b0faaa4ec693f7bda7fb4fb2da) by user 56665793.
- orca.glb and orca_far.glb · [Su34](https://sketchfab.com/3d-models/su34-1c94f436be51453fa598e9eab50eb0a7) by manilov.ap.
- falchion.glb and falchion_far.glb · [Mig29](https://sketchfab.com/3d-models/mig29-824b341826474fa483dcbc0fa3b15fb0) by manilov.ap.
- mule.glb and mule_far.glb · [F4](https://sketchfab.com/3d-models/f4-f7d8189af9fb40db9b4968830aabe29e) by manilov.ap.
- dart.glb and dart_far.glb · [MIG-21 Fishbed - cold war era fighter - free](https://sketchfab.com/3d-models/mig-21-fishbed-cold-war-era-fighter-free-18927e007c3b47ed9e676f88b4adb578) by NETRUNNER_pl.
- sable.glb and sable_far.glb · [F86](https://sketchfab.com/3d-models/f86-e1cd8975123a47599423e4da19a8910b) by manilov.ap.
- bronco.glb and bronco_far.glb · [P-51 Mustang](https://sketchfab.com/3d-models/p-51-mustang-36f0f3e71d2a4c18b479db1ae8f9e7a7) by UlissesVinicios.
- kestrel.glb and kestrel_far.glb · [Low Poly Spitfire](https://sketchfab.com/3d-models/low-poly-spitfire-a0d1630c64fc4b808347d7058d85aede) by Daniel Campos.
- wasp.glb and wasp_far.glb · [Bf109](https://sketchfab.com/3d-models/bf109-109ef10964dc404089507fc33aad2982) by manilov.ap.
- cicada.glb and cicada_far.glb · [A6m3](https://sketchfab.com/3d-models/a6m3-5db42f9a1fda4c5492561b61f87a9058) by manilov.ap.

Weapon models are in assets/weapons, built by tools/stores.py. Changed: single weapons taken from the packs, decimated where needed, scaled and repainted.
- weapons: ember, scorpion, dragonfly, anvil and heron · [Simple GameReady Weapons for Fighter Jet Games](https://sketchfab.com/3d-models/simple-gameready-weapons-for-fighter-jet-games-4c231dda5e8a4db39c2f53c3e16f57e9) by ekmekarasikodlamaytb.
- weapons: adder · [AIM-9 missile](https://sketchfab.com/3d-models/aim-9-missile-caaf15b49bac4144b6c6be577c2b872a) by rickslash.
- weapons: beagle · [Game Ready Low Poly R-33](https://sketchfab.com/3d-models/game-ready-low-poly-r-33-1f9108d505b245bfa225a44af41e554e) by Mustafa Garip.
- weapons: lance and hornet · [AIM-120 AMRAAM missile](https://sketchfab.com/3d-models/aim-120-amraam-missile-e52d37a110004e1480465bc6b0943ebc) by rickslash.
- weapons: pike · [AIM-120C AMRAAM](https://sketchfab.com/3d-models/aim-120c-amraam-62b79b0f76e44684ad43adcc2ae3cdb9) by Pippa.
## Audio
Files unchanged except renaming and engine import. Playback levels and pitch adjusted in game.
- music_patrol.ogg · [Morbid Technology](https://opengameart.org/content/morbid-technology) by Tsorthan Grove, CC0.
- music_combat.ogg · [Searching](https://opengameart.org/content/searching) by yd, CC0.
- tick.wav, tick_big.wav, impact.wav, snap.wav, thud.wav and creak.wav · [Metal Impact Sounds](https://opengameart.org/content/metal-impact-sounds) by BMacZero, CC0. Originals clink2, clink1, thud2, bong1, thud3 and bing1.
- engine.mp3 · [Jet Engine](https://freesound.org/people/m_cel/sounds/534856/) by m_cel, [MP3](https://cdn.freesound.org/previews/534/534856_7108357-hq.mp3), CC0.
- burn.mp3 · [Jet fighter flyby over Bardenas Reales Spain](https://freesound.org/people/JoanCalsina/sounds/851222/) by JoanCalsina, [MP3](https://cdn.freesound.org/previews/851/851222_15370528-hq.mp3), CC0.
- wind.ogg · [Wind Loop](https://opengameart.org/content/wind-loop) by [Jonathan Shaw (InspectorJ)](https://freesound.org/people/InspectorJ/sounds/376415/), loop edit by AntumDeluge, [OGG](https://opengameart.org/sites/default/files/wind-01_0.ogg), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
- launch.wav · [Jet Engine Takeoff](https://opengameart.org/content/jet-engine-takeoff) by dklon, [WAV](https://opengameart.org/sites/default/files/engine_takeoff.wav), CC BY 3.0.
- gun.mp3 · [Light Machine Gun](https://opengameart.org/content/light-machine-gun) by KuraiWolf, [MP3](https://opengameart.org/sites/default/files/lmg_fire01.mp3), CC BY 4.0.
- warning.wav · [Warning Noise](https://opengameart.org/content/warning-noise) by Jerimee, [WAV](https://opengameart.org/sites/default/files/warning.wav), CC BY 3.0.
- blast.wav · [9 Explosion Sounds](https://opengameart.org/content/9-explosion-sounds) by Unnamed (Viktor.Hahn@web.de), [explosion05.wav](https://opengameart.org/sites/default/files/explosions_1.zip), CC BY-SA 3.0. Keep this individual recording under that license.
- boom/burst_1.ogg, burst_2.ogg, burst_3.ogg, pop.ogg and cough.ogg · [25 CC0 bang / firework SFX](https://opengameart.org/content/25-cc0-bang-firework-sfx) by rubberduck, CC0. Originals bang_09, bang_03, cannon_01, bang_02 and bang_04.
- boom/hit_1.ogg to hit_4.ogg and tear_1.ogg to tear_3.ogg · [100 CC0 metal and wood SFX](https://opengameart.org/content/100-cc0-metal-and-wood-sfx) by rubberduck, CC0. Originals metal_sheet_02, 04, 05 and metal_slam_01, then metal_falling_01, metal_sheet_03 and 06.
- boom/flare.ogg, chaff.ogg and thunder.ogg · [100 CC0 SFX #2](https://opengameart.org/content/100-cc0-sfx-2) by rubberduck, CC0. Originals sfx100v2_air_01, air_02 and thunder_01.
- boom/far_1.wav · [Muffled Distant Explosion](https://opengameart.org/content/muffled-distant-explosion) by NenadSimic, CC0.
- boom/kill_1.mp3 · [Chunky Explosion](https://opengameart.org/content/chunky-explosion) by Joth, CC0.
- boom/kill_2.wav, kill_3.wav, ground_1.wav, ground_2.wav and far_2.wav · [9 Explosion Sounds](https://opengameart.org/content/9-explosion-sounds) by Unnamed (Viktor.Hahn@web.de), CC BY-SA 3.0. Originals explosion08, 02, 07, 03 and 06. Keep these recordings under that license, like blast.wav.
- lock.wav and switch.wav · [Interface Beeps](https://opengameart.org/content/interface-beeps) by Bart, [beep-15 and beep-07](https://opengameart.org/sites/default/files/beeps.zip), CC0.
### Recordings added for the combat sandbox
All CC0 from Freesound, taken from the MP3 previews. Cut, looped and levelled by tools/cut_sounds.py.
- engines/prop.ogg · [merlin engine](https://freesound.org/s/276597/) by squashy555.
- engines/turbojet.ogg · [Afterburner sound](https://freesound.org/s/104883/) by StoneyJ.
- music_hangar.ogg · [Eerie Sci-Fi Industrial Ambience](https://freesound.org/s/401588/) by DeVern.
- boom/rotary_1.ogg to rotary_4.ogg, rotary_loop.ogg and rotary_end.ogg · [M61A2 Minigun](https://freesound.org/s/611449/) by Seidhepriest.
- boom/mg_1.ogg to mg_3.ogg · [50 Cal Machine Gun](https://freesound.org/s/239138/) by qubodup, who asks for a link to the page.
- boom/cannon_1.ogg to cannon_3.ogg · [Autocannon Three Shot Burst](https://freesound.org/s/854186/) by qubodup.
- boom/shell_1.ogg to shell_3.ogg · [explosion_near](https://freesound.org/s/587180/) by derplayer.
- warn/growl.wav · [SideWinderGrowl](https://freesound.org/s/569666/) by FrazierWing. Raised and sharpened by `tools/growl.gd` so that small speakers can play it. Recording: tools/kit/growl.ogg.
- warn/pull_up.ogg · [Pull Up Warn](https://freesound.org/s/203541/) by KIZILSUNGUR.
- warn/radar_on_you.ogg · [missile lock on sound](https://freesound.org/s/189327/) by Alxy.
- warn/radar_launch.ogg · [Missile Lock Warning](https://freesound.org/s/882940/) by Qvantor.
- warn/heat_on_you.wav · made by `tools/growl.gd` from the same growl and [lock on](https://freesound.org/s/467881/) by SamsterBirdies. Recordings: tools/kit/growl.ogg and heat_on_you.ogg.
- warn/radar_ping.ogg · [Radar Contact Alert](https://freesound.org/s/883518/) and warn/radar_lock.ogg, radar_hold.ogg · [Target Acquired Lock Beeps](https://freesound.org/s/883522/) by Qvantor.
- boom/launch_1.ogg · [Rocket Launch](https://freesound.org/s/521377/) by Jarusca.
- boom/launch_2.ogg · [Rocket Launch](https://freesound.org/s/840511/) and boom/launch_big.ogg · [M142 HIMARS Rocket Launch 8](https://freesound.org/s/854476/) by qubodup.
- boom/rocket.ogg · [missile-launch](https://freesound.org/s/458669/) by jorgerosa.
- boom/stress_1.ogg to stress_3.ogg · [Long Metal creaking](https://freesound.org/s/878048/) by AyaDrevis.
## Effects
- fire_01.png, flare_01.png, smoke_02.png, trace_01.png · [Particle Pack](https://opengameart.org/content/particle-pack-80-sprites) by Kenney Vleugels (Kenney.nl), [archive](https://opengameart.org/sites/default/files/kenney_particlePack.zip), CC0. Source PNGs unchanged. Attribution optional. Filter credits in vendor/Kenney-LICENSE.txt.


Phase 2 reused the existing licensed warning.wav for priority alerts and the existing HUD renderer. No new third-party artistic assets or license changes.
- assets/beep-02.wav, beep-04.wav, beep-09.wav, beep-13.wav · Bart, Interface Beeps CC0, unchanged extracted recordings from https://opengameart.org/sites/default/files/beeps.zip (https://opengameart.org/content/interface-beeps).
- vendor/bubble.gdshader · TTien63, Fresnel Bubble Smoke, CC0 https://godotshaders.com/shader/bubble-smoke-explosion/ . GLSL extracted without page markup. No screenshots or example textures reused.
- assets/beep-06.wav and beep-12.wav from the same Bart CC0 Interface Beeps archive, unchanged for incoming threat cues.

## Gun, afterburner and sonic boom sounds (2026-12-30)
All CC0 from freesound.org. Cut, pitched and looped by `tools/cut_jet.py`.
- boom/gun_30_*, gun_23_*, gun_37.ogg · [Mk 46 30mm gun - single shot](https://freesound.org/s/162258/) by qubodup.
- boom/gun_mg_*, gun_light_* · [Heavy Machine Gun](https://freesound.org/s/165394/) by ShawnyBoy.
- boom/burner_loop.ogg · [Afterburner](https://freesound.org/s/413312/) by TiesWijnen and [Afterburner (Close, Screamer, Quick Onset)](https://freesound.org/s/829068/) by JSK_Productions, mixed by tools/cut_burner.py.
- boom/burner_light.ogg · [Eurofighter afterburner woomph](https://freesound.org/s/162242/) by surrey_film.
- boom/sonic_boom.ogg · [G08-18-Aircraft-Sonic Boom](https://freesound.org/s/437881/) by craigsmith.
- boom/gun_30_loop, _burst and _end.ogg were remade on 2026-12-30 from [Navy MK 15 Phalanx CIWS Anti-Air Fast Burst](https://freesound.org/s/163119/) by qubodup, CC0, played at half speed. gun_23 and gun_37 still come from the Mk 46 shot.
