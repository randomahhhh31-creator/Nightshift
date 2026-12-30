extends Node
# All sound. Loops follow the player's jet and change smoothly. Short sounds share two fixed pools:
# one for the cockpit and one for places in the world, heard from their own direction.
const TUNE=preload("res://tuning/audio.tres")
var music=TUNE.music
var engine=TUNE.engine
var effects=TUNE.effects
var g
var gun_until=0
var firing={} # Gun loop: the player's guns of that kind run until then
var lit=false # The player's afterburner burned last frame
var fast={} # Other jets: [was above Mach 1, the listener was inside their shock cone]
var loops={}
var pool=[]
var turn=0
var world=[] # Players with a position
var world_turn=0
var last={} # key: [variant, when, where]
var cough_wait=0.
var fight=0. # 0 on patrol, 1 in a fight
var rattle=0.
var creak_wait=0.
var later=[] # Sounds on their way: [seconds left, key, gain, pitch]
var wheels=0
var hush=1. # Engine volume under a warning tone
const FX={"radar_ping":preload("res://assets/warn/radar_ping.ogg"),"radar_lock":preload("res://assets/warn/radar_lock.ogg"),"radar_hold":preload("res://assets/warn/radar_hold.ogg"),"pull_up":preload("res://assets/warn/pull_up.ogg"),
	"gun":preload("res://assets/gun.mp3"),"mg":[preload("res://assets/boom/mg_1.ogg"),preload("res://assets/boom/mg_2.ogg"),preload("res://assets/boom/mg_3.ogg")],"cannon":[preload("res://assets/boom/cannon_1.ogg"),preload("res://assets/boom/cannon_2.ogg"),preload("res://assets/boom/cannon_3.ogg")],"rotary_end":preload("res://assets/boom/rotary_end.ogg"),"shell":[preload("res://assets/boom/shell_1.ogg"),preload("res://assets/boom/shell_2.ogg"),preload("res://assets/boom/shell_3.ogg")],"launch":[preload("res://assets/boom/launch_1.ogg"),preload("res://assets/boom/launch_2.ogg")],"launch_big":preload("res://assets/boom/launch_big.ogg"),"rocket":preload("res://assets/boom/rocket.ogg"),"rotary":[preload("res://assets/boom/rotary_1.ogg"),preload("res://assets/boom/rotary_2.ogg"),preload("res://assets/boom/rotary_3.ogg"),preload("res://assets/boom/rotary_4.ogg")],"release":preload("res://assets/thud.wav"),"lock":preload("res://assets/lock.wav"),"switch":preload("res://assets/switch.wav"),"warning":preload("res://assets/warning.wav"),"tick":preload("res://assets/tick.wav"),"tick_big":preload("res://assets/tick_big.wav"),"impact":preload("res://assets/impact.wav"),"snap":preload("res://assets/snap.wav"),"thud":preload("res://assets/thud.wav"),"flare":preload("res://assets/boom/flare.ogg"),"chaff":preload("res://assets/boom/chaff.ogg"),"pop":preload("res://assets/boom/pop.ogg"),"cough":preload("res://assets/boom/cough.ogg"),"thunder":preload("res://assets/boom/thunder.ogg"),"decoyed":preload("res://assets/beep-09.wav"),"overheat":preload("res://assets/lock.wav"),
	"kill":[preload("res://assets/boom/kill_1.mp3"),preload("res://assets/boom/kill_2.wav"),preload("res://assets/boom/kill_3.wav"),preload("res://assets/blast.wav")],
	"ground":[preload("res://assets/boom/ground_1.wav"),preload("res://assets/boom/ground_2.wav")],
	"burst":[preload("res://assets/boom/burst_1.ogg"),preload("res://assets/boom/burst_2.ogg"),preload("res://assets/boom/burst_3.ogg")],
	"far":[preload("res://assets/boom/far_1.wav"),preload("res://assets/boom/far_2.wav")],
	"hit":[preload("res://assets/boom/hit_1.ogg"),preload("res://assets/boom/hit_2.ogg"),preload("res://assets/boom/hit_3.ogg"),preload("res://assets/boom/hit_4.ogg")],
	"tear":[preload("res://assets/boom/tear_1.ogg"),preload("res://assets/boom/tear_2.ogg"),preload("res://assets/boom/tear_3.ogg")],
	"gun_30_burst":preload("res://assets/boom/gun_30_burst.ogg"),"gun_23_burst":preload("res://assets/boom/gun_23_burst.ogg"),"gun_mg_burst":preload("res://assets/boom/gun_mg_burst.ogg"),"gun_light_burst":preload("res://assets/boom/gun_light_burst.ogg"),"gun_37":preload("res://assets/boom/gun_37.ogg"),
	"gun_30_end":preload("res://assets/boom/gun_30_end.ogg"),"gun_23_end":preload("res://assets/boom/gun_23_end.ogg"),"gun_mg_end":preload("res://assets/boom/gun_mg_end.ogg"),"gun_light_end":preload("res://assets/boom/gun_light_end.ogg"),
	"burner_light":preload("res://assets/boom/burner_light.ogg"),"sonic":preload("res://assets/boom/sonic_boom.ogg"),
	"creak":[preload("res://assets/creak.wav"),preload("res://assets/boom/stress_1.ogg"),preload("res://assets/boom/stress_2.ogg"),preload("res://assets/boom/stress_3.ogg")]}
# The engine recording for each kind of propulsion.
const ENGINES={"fan":preload("res://assets/engine.mp3"),"turbojet":preload("res://assets/engines/turbojet.ogg"),"prop":preload("res://assets/engines/prop.ogg")}
# Recording for each kind of gun, in the order of combat/gun.gd. The gun adds its own pitch.
const GUNS=["gun","mg","cannon","rotary"]
const SMALL=["gun","mg","cannon","rotary","gun_30_burst","gun_23_burst","gun_mg_burst","gun_light_burst","gun_37"]
# Tones that run for as long as something is true. See tones().
const TONES={"growl":preload("res://assets/warn/growl.wav"),"heat_on_you":preload("res://assets/warn/heat_on_you.wav"),"radar_on_you":preload("res://assets/warn/radar_on_you.ogg"),"radar_launch":preload("res://assets/warn/radar_launch.ogg"),"spin":preload("res://assets/boom/rotary_loop.ogg"),
	"gun_30":preload("res://assets/boom/gun_30_loop.ogg"),"gun_23":preload("res://assets/boom/gun_23_loop.ogg"),"gun_mg":preload("res://assets/boom/gun_mg_loop.ogg"),"gun_light":preload("res://assets/boom/gun_light_loop.ogg")}
# What each gun loop plays when the trigger is let go.
const TAILS={"spin":"rotary_end","gun_30":"gun_30_end","gun_23":"gun_23_end","gun_mg":"gun_mg_end","gun_light":"gun_light_end"}
# Volume and pitch where they differ from .66 and 1
var LEVEL=TUNE.levels
const PITCH={"snap":.62,"impact":.9,"tick":1.5,"tick_big":.9,"creak":.7,"kill":.92,"ground":.8,"burst":.8,"flare":.8,"chaff":.9,"cough":.6,"decoyed":.6,"overheat":.55}
# How far away a sound is still at full volume, and the sounds that turn into a dull thump when far.
const NEAR={"gun_30_burst":150.,"gun_23_burst":130.,"gun_mg_burst":100.,"gun_light_burst":70.,"gun_37":150.,"burner_light":90.,"kill":260.,"ground":240.,"burst":150.,"gun":80.,"mg":85.,"cannon":120.,"rotary":95.,"shell":90.,"launch":90.,"launch_big":130.,"impact":70.,"hit":70.,"tear":110.,"flare":45.,"chaff":45.}
const BOOMS=["kill","ground","burst"]
func _ready():
	if DisplayServer.get_name()=="headless": return
	for key in ["engine","burn","air","rumble","pass","fire","patrol","combat","hangar"]:
		var p=AudioStreamPlayer.new()
		p.stream={"engine":preload("res://assets/engine.mp3"),"burn":preload("res://assets/boom/burner_loop.ogg"),"air":preload("res://assets/wind.ogg"),"rumble":preload("res://assets/burn.mp3"),"pass":preload("res://assets/engine.mp3"),"fire":preload("res://assets/burn.mp3"),"patrol":preload("res://assets/music_patrol.ogg"),"combat":preload("res://assets/music_combat.ogg"),"hangar":preload("res://assets/music_hangar.ogg")}[key]
		p.stream.loop=true
		p.volume_db=-70.
		add_child(p)
		p.play()
		loops[key]=p
	for key in TONES:
		var p=AudioStreamPlayer.new()
		p.stream=TONES[key]
		if p.stream is AudioStreamWAV:
			p.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
			p.stream.loop_end=int(p.stream.get_length()*p.stream.mix_rate)
		else: p.stream.loop=true
		p.volume_db=-70.
		add_child(p)
		loops[key]=p
	for i in 14:
		var p=AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	for i in 18:
		var p=AudioStreamPlayer3D.new()
		p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.attenuation_filter_cutoff_hz=20500.
		p.panning_strength=1.4
		p.top_level=true
		add_child(p)
		world.append(p)
func play_fx(key,gain=1.,pitch=1.):
	if pool.is_empty() or gain<.02: return
	# The oldest voice gives way. Guns only ever use the first six.
	var small=key in SMALL
	var span=6 if small else pool.size()-6
	turn+=1
	start(pool[turn%span+(0 if small else 6)],key,gain,pitch)
func start(p,key,gain,pitch):
	p.stream=pick(key)
	p.volume_linear=effects*gain*LEVEL.get(key,.66)
	p.pitch_scale=PITCH.get(key,1.)*pitch
	p.play()
# Recordings with several takes never repeat the same one twice in a row.
func pick(key):
	var s=FX[key]
	if not s is Array: return s
	var i=randi()%s.size()
	if i==last.get(key+"#",-1): i=(i+1)%s.size()
	last[key+"#"]=i
	return s[i]
# A sound somewhere in the world. It arrives late, quieter and duller with distance, and from the
# right side. Two reports of one event close together count as one.
func at(key,where,tune=1.):
	if world.is_empty(): return
	var d=g.cam.global_position.distance_to(where)
	if d>9000. or (d>6000. and key not in BOOMS): return
	var now=Time.get_ticks_msec()
	var before=last.get(key)
	if key not in SMALL and before and now-before[0]<70 and before[1].distance_to(where)<50.: return
	last[key]=[now,where]
	var near=NEAR.get(key,80.)
	var gain=near/maxf(near,d)
	var pitch=randf_range(.92,1.08)*tune
	if key in BOOMS:
		# Close by you hear the crack, far away only the low rumble that follows it.
		var close=1.-smoothstep(500.,2200.,d)
		if close>.03: send(key,where,d,maxf(gain,.1)*close,pitch)
		if close<.97: send("far",where,d,clampf(gain*2.6,.10,.85)*(1.-close),pitch*(.9 if key=="burst" else .75))
	else: send(key,where,d,gain,pitch*lerpf(1.,.72,clampf(d/3500.,0.,1.)))
func send(key,where,d,gain,pitch):
	if gain<.02: return
	if d<240.: place(key,where,gain,pitch)
	elif later.size()<28: later.append([d/900.,key,gain,pitch,where])
# Guns and hits share a few voices, so a burst cannot cut off an explosion.
func place(key,where,gain,pitch):
	world_turn+=1
	var small=key in SMALL or key in ["hit","impact","shell"]
	var p=world[world_turn%6 if small else 6+world_turn%(world.size()-6)]
	p.global_position=where
	start(p,key,gain,pitch)
# The continuous sound of one kind of gun. A very slow one, the 37 mm, stays single shots.
func loop_of(what):
	if what.sound==3: return "spin"
	if what.sound==0: return "gun_light"
	if what.sound==1: return "gun_mg"
	if what.delay>=.3: return ""
	return "gun_30" if what.delay<=.1 else "gun_23"
func gun(j,what):
	var key=loop_of(what)
	var tone=lerpf(1.,what.pitch,1. if key in ["spin",""] else .4) # Recorded at their own size, so only nudged
	var now=Time.get_ticks_msec()
	if j==g.player:
		if key=="": play_fx("gun_37",1.,randf_range(.96,1.04))
		else:
			firing[key]=now+int(what.delay*1000.)+70
			if loops: loops[key].pitch_scale=tone
	elif now>gun_until:
		gun_until=now+(90 if key in ["spin",""] else 160)
		at("rotary" if key=="spin" else ("gun_37" if key=="" else key+"_burst"),j.position,tone)
func engine_of(f): return "prop" if f.propeller else ("turbojet" if f.era in [1,2] else "fan")
# Changes a loop's recording when another kind of aircraft needs it.
func voice(key,f):
	var want=ENGINES[engine_of(f)]
	if loops[key].stream==want: return
	want.loop=true
	loops[key].stream=want
	loops[key].play(randf()*3.)
func thunder(where):
	if later.size()<24: later.append([1.2+where*3.,"thunder",.9-.4*where,.8,null])
# Which tones should sound now: key to [volume, pitch]. Four that cannot be mistaken for each other:
#   growl         our heat seeker. A low rasp while it looks, rising as it finds heat, a high steady
#                 note once it is locked.
#   heat_on_you   the same growl in short bites: a heat seeker is locked on us. Fast and high: its
#                 missile is coming.
#   radar_on_you  quick two-note warble: a radar has locked us.
#   radar_launch  hammering high beep: a radar missile is on its way.
func tones(j):
	var out={}
	var a=g.arena
	if not j.visible or g.panel.visible or g.pilot.edit or a.ended: return out
	if a.weapon==1 and j.stores.count(1)>0:
		var share=clampf(a.lock/maxf(.01,a.lock_time(j,1)),0.,1.) if a.seeker_reason()=="" else 0.
		if share>=.999: out.growl=[1.,1.72]
		else: out.growl=[.34+.4*share,.82+.42*share]
	if a.danger and a.missile_type==2: out.radar_launch=[1.,1.]
	elif a.danger: out.heat_on_you=[1.,1.7]
	elif a.targeted: out["radar_on_you" if a.enemy_lock==2 else "heat_on_you"]=[.85,1.]
	for key in firing:
		if Time.get_ticks_msec()<firing[key]: out[key]=[1.,-1.]
	return out
func play_tones(j,dt):
	var want=tones(j)
	# The engine steps back a little while a tone has something to say.
	var loud=0.
	for key in want:
		if key not in TAILS: loud=maxf(loud,want[key][0])
	hush=move_toward(hush,1.-TUNE.engine_under_tones*loud,dt*2.5)
	for key in TONES:
		var p=loops[key]
		var on=want.has(key)
		if on and not p.playing: p.play()
		if on and want[key][1]>0.: p.pitch_scale=lerpf(p.pitch_scale,want[key][1],1.-exp(-dt*22.))
		if key in TAILS and not on and p.volume_linear>.02 and p.playing:
			p.volume_linear=0.
			play_fx(TAILS[key])
		fade(key,effects*LEVEL.get(key,.3)*want[key][0] if on else 0.,14.,dt)
		if not on and p.playing and p.volume_linear<=.001: p.stop()
func fade(key,volume,rate,dt): loops[key].volume_linear=move_toward(loops[key].volume_linear,clampf(volume,0.,1.),rate*dt)
func tick(j):
	if loops.is_empty(): return
	var dt=get_process_delta_time()
	for item in later.duplicate():
		item[0]-=dt
		if item[0]<=0.:
			if item[4]==null: play_fx(item[1],item[2],item[3])
			else: place(item[1],item[4],item[2],item[3])
			later.erase(item)
	play_tones(j,dt)
	var alive=float(j.visible)
	var spool=clampf(j.spool,0.,1.6)
	var ram=clampf(j.speed/320.,0.,1.2)
	var sick=.06*sin(Time.get_ticks_msec()*.021)*(1.-j.hull.level(6))
	voice("engine",j.frame)
	# A propeller runs at a nearly constant speed. A jet winds up from idle.
	var tone=(.72+.3*minf(spool,1.1)+.06*ram) if j.frame.propeller else (.62+.42*minf(spool,1.)+.10*ram)
	loops.engine.pitch_scale=clampf(tone*j.frame.engine_pitch+sick,.3,2.)
	fade("engine",engine*hush*alive*(.16+.52*minf(spool,1.))*(1. if j.frame.propeller else 1.-.45*smoothstep(1.,1.3,spool))*float(spool>.02),1.6,dt) # Steps back under the afterburner
	loops.burn.pitch_scale=.92+.12*ram
	fade("burn",engine*hush*alive*1.*(0. if j.frame.propeller else smoothstep(1.,1.3,spool)),1.9,dt)
	shocks(j,alive)
	loops.air.pitch_scale=.75+.6*ram
	fade("air",engine*hush*alive*(.05+.62*ram*ram+.16*absf(j.slip)*8.),1.2,dt)
	# Shaking airflow, cloud and wheels share one low rumble.
	var strain=smoothstep(.72,1.,absf(j.aoa)/deg_to_rad(j.tune.stall)) if j.speed>40. and not j.grounded else 0.
	rattle=maxf(strain*.75,maxf(j.gust.length()*.16,minf(.5,j.speed*.007) if j.grounded else 0.))
	loops.rumble.pitch_scale=.34+.1*strain
	fade("rumble",effects*alive*rattle,2.6,dt)
	loops.fire.pitch_scale=.55
	fade("fire",effects*alive*(.5 if j.hull.fire() else 0.),1.,dt)
	creak_wait-=dt
	if alive and creak_wait<=0. and absf(j.gs)>j.tune.max_g*.86:
		creak_wait=randf_range(.5,1.4)
		play_fx("creak",.5+.5*(1.-j.hp*.01),randf_range(.7,1.15))
	# A hit engine misfires until it is repaired.
	cough_wait-=dt
	var ill=1.-j.hull.level(6)
	if alive and ill>.35 and cough_wait<=0. and j.spool>.3:
		cough_wait=randf_range(.25,1.5)*(1.4-ill)
		play_fx("cough",randf_range(.3,.8)*ill,randf_range(.8,1.2))
	if j.grounded and not wheels: play_fx("thud",.8,.8)
	wheels=j.grounded
	# The nearest other jet, louder and higher as it comes at you.
	var near=null
	var close=1400.
	for other in g.actors:
		if other==j or not other.visible: continue
		var d=other.position.distance_to(g.cam.global_position)
		if d<close:
			near=other
			close=d
	if near:
		var toward=(near.linear_velocity-j.linear_velocity).dot(near.position.direction_to(j.position))
		voice("pass",near.frame)
		loops.pass.pitch_scale=clampf((1.+toward/520.)*near.frame.engine_pitch,.45,1.8)
		fade("pass",engine*pow(1.-close/1400.,2.)*1.3,4.,dt)
	else: fade("pass",0.,2.,dt)
	# Music leans toward the fight and drifts back a while after it.
	var a=g.arena
	var heat=a.danger or a.targeted or (is_instance_valid(j.hull.by) and g.scenario-j.hull.by_at<12.) or (a.selected is RigidBody3D and a.selected.visible and j.position.distance_to(a.selected.position)<1900.)
	fight=move_toward(fight,1. if heat and alive and not g.panel.visible else 0.,dt*(.5 if heat else .07))
	# The hangar and menu have their own, darker piece.
	var parked=g.panel.visible and not g.net.started
	fade("hangar",music*1.3*float(parked),.25,dt)
	fade("patrol",music*1.25*(1.-fight)*float(not parked),.3,dt)
	fade("combat",music*1.5*fight*float(not parked),.4,dt)
# Lighting an afterburner thumps once. Going through Mach 1 booms, and another jet's boom arrives when
# its shock cone sweeps over the camera: a half angle of asin(1/Mach) behind it.
func shocks(j,alive):
	var burning=alive>0. and not j.frame.propeller and j.boost
	if burning and not lit: play_fx("burner_light",1.,randf_range(.95,1.05))
	lit=burning
	for other in g.actors:
		var was=fast.get(other,[false,false])
		if not other.visible:
			fast.erase(other)
			continue
		var m=other.linear_velocity.length()/speed_of_sound(other.position.y)
		var over=m>(.98 if was[0] else 1.01)
		var inside=false
		var away=g.cam.global_position-other.position
		var d=away.length()
		if over and other!=j and d<4000.: inside=(-other.linear_velocity).angle_to(away)<asin(minf(1.,1./m))
		if other==j:
			if over and not was[0] and alive>0. and fast.has(other):
				play_fx("sonic",.6)
				g.pilot.kick(.5)
		elif inside and not was[1] and fast.has(other):
			play_fx("sonic",clampf(500./maxf(d,500.),.15,1.))
		fast[other]=[over,inside]
func speed_of_sound(height): return sqrt(401.87*(288.15-clampf(height,0.,11000.)*.0065))
func _exit_tree():
	for p in get_children(): p.stop()
