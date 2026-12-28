extends Node
# All sound. Loops follow the player's jet and change smoothly. Short sounds share two fixed pools:
# one for the cockpit and one for places in the world, heard from their own direction.
var music=.28
var engine=.6
var effects=.75
var g
var gun_until=0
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
const FX={"incoming_heat":preload("res://assets/beep-06.wav"),"incoming_radar":preload("res://assets/beep-12.wav"),"heat_seek":preload("res://assets/beep-02.wav"),"heat_ready":preload("res://assets/beep-04.wav"),"radar_seek":preload("res://assets/beep-09.wav"),"radar_ready":preload("res://assets/beep-13.wav"),"gun":preload("res://assets/gun.mp3"),"launch":preload("res://assets/launch.wav"),"lock":preload("res://assets/lock.wav"),"switch":preload("res://assets/switch.wav"),"warning":preload("res://assets/warning.wav"),"pull_up":preload("res://assets/warning.wav"),"tick":preload("res://assets/tick.wav"),"tick_big":preload("res://assets/tick_big.wav"),"impact":preload("res://assets/impact.wav"),"snap":preload("res://assets/snap.wav"),"thud":preload("res://assets/thud.wav"),"flare":preload("res://assets/boom/flare.ogg"),"chaff":preload("res://assets/boom/chaff.ogg"),"pop":preload("res://assets/boom/pop.ogg"),"cough":preload("res://assets/boom/cough.ogg"),"thunder":preload("res://assets/boom/thunder.ogg"),"decoyed":preload("res://assets/beep-09.wav"),"overheat":preload("res://assets/lock.wav"),
	"kill":[preload("res://assets/boom/kill_1.mp3"),preload("res://assets/boom/kill_2.wav"),preload("res://assets/boom/kill_3.wav"),preload("res://assets/blast.wav")],
	"ground":[preload("res://assets/boom/ground_1.wav"),preload("res://assets/boom/ground_2.wav")],
	"burst":[preload("res://assets/boom/burst_1.ogg"),preload("res://assets/boom/burst_2.ogg"),preload("res://assets/boom/burst_3.ogg")],
	"far":[preload("res://assets/boom/far_1.wav"),preload("res://assets/boom/far_2.wav")],
	"hit":[preload("res://assets/boom/hit_1.ogg"),preload("res://assets/boom/hit_2.ogg"),preload("res://assets/boom/hit_3.ogg"),preload("res://assets/boom/hit_4.ogg")],
	"tear":[preload("res://assets/boom/tear_1.ogg"),preload("res://assets/boom/tear_2.ogg"),preload("res://assets/boom/tear_3.ogg")],
	"creak":preload("res://assets/creak.wav")}
# Volume and pitch where they differ from .66 and 1
const LEVEL={"warning":.6,"pull_up":.85,"switch":.17,"lock":.17,"gun":.17,"heat_seek":.17,"radar_seek":.17,"heat_ready":.17,"radar_ready":.17,"tick":.5,"tick_big":.75,"impact":.8,"snap":1.,"creak":.12,"kill":1.25,"ground":1.1,"burst":1.,"far":1.1,"hit":.7,"tear":1.,"flare":.6,"chaff":.55,"pop":.5,"cough":.5,"decoyed":.3,"overheat":.4}
const PITCH={"pull_up":1.5,"snap":.62,"impact":.9,"tick":1.5,"tick_big":.9,"creak":.42,"kill":.92,"ground":.8,"burst":.8,"flare":.8,"chaff":.9,"cough":.6,"decoyed":.6,"overheat":.55}
# How far away a sound is still at full volume, and the sounds that turn into a dull thump when far.
const NEAR={"kill":260.,"ground":240.,"burst":150.,"gun":80.,"impact":70.,"hit":70.,"tear":110.,"flare":45.,"chaff":45.}
const BOOMS=["kill","ground","burst"]
func _ready():
	if DisplayServer.get_name()=="headless": return
	for key in ["engine","burn","air","rumble","pass","fire","patrol","combat"]:
		var p=AudioStreamPlayer.new()
		p.stream={"engine":preload("res://assets/engine.mp3"),"burn":preload("res://assets/burn.mp3"),"air":preload("res://assets/wind.ogg"),"rumble":preload("res://assets/burn.mp3"),"pass":preload("res://assets/engine.mp3"),"fire":preload("res://assets/burn.mp3"),"patrol":preload("res://assets/music_patrol.ogg"),"combat":preload("res://assets/music_combat.ogg")}[key]
		p.stream.loop=true
		p.volume_db=-70.
		add_child(p)
		p.play()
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
	# The oldest voice gives way. Guns only ever use the first four.
	var span=4 if key=="gun" else pool.size()-4
	turn+=1
	start(pool[turn%span+(0 if key=="gun" else 4)],key,gain,pitch)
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
func at(key,where):
	if world.is_empty(): return
	var d=g.cam.global_position.distance_to(where)
	if d>9000. or (d>6000. and key not in BOOMS): return
	var now=Time.get_ticks_msec()
	var before=last.get(key)
	if key!="gun" and before and now-before[0]<70 and before[1].distance_to(where)<50.: return
	last[key]=[now,where]
	var near=NEAR.get(key,80.)
	var gain=near/maxf(near,d)
	var pitch=randf_range(.92,1.08)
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
	var small=key in ["gun","hit","impact"]
	var p=world[world_turn%6 if small else 6+world_turn%(world.size()-6)]
	p.global_position=where
	start(p,key,gain,pitch)
func gun(j):
	if j==g.player: play_fx("gun",1.,randf_range(.95,1.05)*(.72 if j.frame.gun_damage>1.5 else 1.))
	elif Time.get_ticks_msec()>gun_until:
		gun_until=Time.get_ticks_msec()+90
		at("gun",j.position)
func thunder(where):
	if later.size()<24: later.append([1.2+where*3.,"thunder",.9-.4*where,.8,null])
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
	var alive=float(j.visible)
	var spool=clampf(j.spool,0.,1.6)
	var ram=clampf(j.speed/320.,0.,1.2)
	var sick=.06*sin(Time.get_ticks_msec()*.021)*(1.-j.hull.level(6))
	loops.engine.pitch_scale=clampf(.62+.42*minf(spool,1.)+.10*ram+sick,.3,2.)
	fade("engine",engine*alive*(.16+.52*minf(spool,1.))*float(spool>.02),1.6,dt)
	loops.burn.pitch_scale=.92+.12*ram
	fade("burn",engine*alive*.95*smoothstep(1.,1.3,spool),1.9,dt)
	loops.air.pitch_scale=.75+.6*ram
	fade("air",engine*alive*(.05+.62*ram*ram+.16*absf(j.slip)*8.),1.2,dt)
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
		loops.pass.pitch_scale=clampf(1.+toward/520.,.45,1.8)
		fade("pass",engine*pow(1.-close/1400.,2.)*1.3,4.,dt)
	else: fade("pass",0.,2.,dt)
	# Music leans toward the fight and drifts back a while after it.
	var a=g.arena
	var heat=a.danger or a.targeted or (is_instance_valid(j.hull.by) and g.scenario-j.hull.by_at<12.) or (a.selected is RigidBody3D and a.selected.visible and j.position.distance_to(a.selected.position)<1900.)
	fight=move_toward(fight,1. if heat and alive and not g.panel.visible else 0.,dt*(.5 if heat else .07))
	fade("patrol",music*1.25*(1.-fight),.3,dt)
	fade("combat",music*1.5*fight,.4,dt)
func _exit_tree():
	for p in get_children(): p.stop()
