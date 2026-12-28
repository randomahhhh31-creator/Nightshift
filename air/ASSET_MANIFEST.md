# Asset provenance
Acquired files. Runtime wiring verified separately in TEST_RESULTS. All paths relative to assets/. Retain credits, original URLs, license links and change notes when distributing. CC0 credit optional. CC BY attribution required. CC BY-SA adaptations remain under the same license.
- f16.glb, f16_lod.glb and hull.json · [General Dynamics F-16 – Falcon](https://skfb.ly/oJwTs) by karelkiers, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). [FBX and albedo mirror](https://github.com/Feeflak/Flight-sim/tree/4e9689011c9fb1d306183dc5376faae705a4c0f6/ProjectFiles/Player/Plane%20examples/f16/model) includes License.txt. tools/process.py converts coordinates to Godot -Z, recentres to 15 m, removes outliers, combines parts, reduces atlas to 512 px, derives convex hull and 32% LOD.
- sam.glb · [Missile Launcher Tank](https://opengameart.org/content/missile-launcher-tank) by mutantleg, CC0. [OBJ archive](https://opengameart.org/sites/default/files/launcher_tank.zip). Combined launcher and hull, rotated and scaled to 38 m, textures repacked.
- airport.glb · [Abstract RTS Model Pack](https://opengameart.org/content/abstract-rts-model-pack), Nikke / [Nickotopia](http://www.nickotopia.com), [OBJ archive](https://opengameart.org/sites/default/files/AbstractRTSModels.zip). Listing says CC0 but archive README requests CC BY-SA 3.0. Apply [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) to the converted airport model. Combined, textured and scaled Airport.obj. Preserve Nickotopia link.
- rock.jpg · Rocky Terrain 02 by Amal Kumar, [Poly Haven](https://polyhaven.com/a/rocky_terrain_02) [1K JPEG](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/rocky_terrain_02/rocky_terrain_02_diff_1k.jpg), CC0, unchanged.
## Audio
Files unchanged except renaming and engine import. Playback levels and pitch adjusted in game.
- otherworld.mp3 · [Menacing Otherworld](https://opengameart.org/content/menacing-otherworld), Ruskerdax, [public domain CC0](https://creativecommons.org/publicdomain/zero/1.0/), [MP3](https://opengameart.org/sites/default/files/ruskerdax_-_menacing_otherworld.mp3).
- engine.mp3 · [Jet Engine](https://freesound.org/people/m_cel/sounds/534856/) by m_cel, [MP3](https://cdn.freesound.org/previews/534/534856_7108357-hq.mp3), CC0.
- burn.mp3 · [Jet fighter flyby over Bardenas Reales Spain](https://freesound.org/people/JoanCalsina/sounds/851222/) by JoanCalsina, [MP3](https://cdn.freesound.org/previews/851/851222_15370528-hq.mp3), CC0.
- wind.ogg · [Wind Loop](https://opengameart.org/content/wind-loop) by [Jonathan Shaw (InspectorJ)](https://freesound.org/people/InspectorJ/sounds/376415/), loop edit by AntumDeluge, [OGG](https://opengameart.org/sites/default/files/wind-01_0.ogg), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
- launch.wav · [Jet Engine Takeoff](https://opengameart.org/content/jet-engine-takeoff) by dklon, [WAV](https://opengameart.org/sites/default/files/engine_takeoff.wav), CC BY 3.0.
- gun.mp3 · [Light Machine Gun](https://opengameart.org/content/light-machine-gun) by KuraiWolf, [MP3](https://opengameart.org/sites/default/files/lmg_fire01.mp3), CC BY 4.0.
- warning.wav · [Warning Noise](https://opengameart.org/content/warning-noise) by Jerimee, [WAV](https://opengameart.org/sites/default/files/warning.wav), CC BY 3.0.
- blast.wav · [9 Explosion Sounds](https://opengameart.org/content/9-explosion-sounds) by Unnamed (Viktor.Hahn@web.de), [explosion05.wav](https://opengameart.org/sites/default/files/explosions_1.zip), CC BY-SA 3.0. Keep this individual recording under that license.
- lock.wav and switch.wav · [Interface Beeps](https://opengameart.org/content/interface-beeps) by Bart, [beep-15 and beep-07](https://opengameart.org/sites/default/files/beeps.zip), CC0.
## Effects
- fire_01.png, flare_01.png, smoke_02.png, trace_01.png · [Particle Pack](https://opengameart.org/content/particle-pack-80-sprites) by Kenney Vleugels (Kenney.nl), [archive](https://opengameart.org/sites/default/files/kenney_particlePack.zip), CC0. Source PNGs unchanged. Attribution optional. Filter credits in vendor/Kenney-LICENSE.txt.


Phase 2 reused the existing licensed warning.wav for priority alerts and the existing HUD renderer. No new third-party artistic assets or license changes.
- assets/beep-02.wav, beep-04.wav, beep-09.wav, beep-13.wav · Bart, Interface Beeps CC0, unchanged extracted recordings from https://opengameart.org/sites/default/files/beeps.zip (https://opengameart.org/content/interface-beeps).
- vendor/bubble.gdshader · TTien63, Fresnel Bubble Smoke, CC0 https://godotshaders.com/shader/bubble-smoke-explosion/ . GLSL extracted without page markup. No screenshots or example textures reused.
- assets/beep-06.wav and beep-12.wav from the same Bart CC0 Interface Beeps archive, unchanged for incoming threat cues.
