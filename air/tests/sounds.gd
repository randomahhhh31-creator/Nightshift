extends SceneTree
# Explosions: one sound per event, changing takes, quieter, duller and later with distance, bounded voices.
var ok=true
var g
var r
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func fresh():
	r.later.clear()
	r.last.clear()
	for p in r.world: p.stream=null
	r.world_turn=0
func used(): return r.world.filter(func(p): return p.stream!=null)
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	r=g.audio
	# A windowless run makes no voices, so give it the same number.
	if r.world.is_empty():
		for i in 18:
			var p=AudioStreamPlayer3D.new()
			r.add_child(p)
			r.world.append(p)
	var ear=g.cam.global_position
	fresh()
	r.at("kill",ear+Vector3(100,0,0))
	r.at("kill",ear+Vector3(110,0,0))
	check(used().size()==1,"two reports of one explosion make one sound")
	check(used()[0].global_position.is_equal_approx(ear+Vector3(100,0,0)),"it comes from where it happened")
	r.at("kill",ear+Vector3(-190,0,0))
	check(used().size()==2,"another explosion elsewhere is heard too")
	for f in g.Jet.FRAMES:
		if not [f.gun,f.cannon].all(func(x): return x==null or r.FX.has(r.GUNS[x.sound])) or r.engine_of(f)!=("prop" if f.propeller else ("turbojet" if f.era in [1,2] else "fan")): check(false,f.title+" has an engine and a gun sound")
	check(r.ENGINES.size()==3 and range(3).all(func(i): return r.ENGINES.values()[i].get_length()>1.),"three engine recordings")
	fresh()
	for id in 4: r.at(["launch","launch_big","rocket","rotary"][id],ear+Vector3(0,0,-90.-id*45.))
	check(used().size()==4,"launches and rotary guns are heard from where they are")
	var takes={}
	var before=null
	var repeats=0
	for i in 60:
		var s=r.pick("kill")
		if s==before: repeats+=1
		before=s
		takes[s]=true
	check(takes.size()==4 and repeats==0,"four takes, never the same twice in a row")
	var heard={}
	for d in [300.,1200.,4000.]:
		fresh()
		r.at("kill",ear+Vector3(0,0,-d))
		heard[d]={"keys":r.later.map(func(x): return x[1]),"wait":r.later[0][0],"gain":r.later.map(func(x): return x[2]).max()}
	print("INFO ",heard)
	check(heard[300.].keys==["kill"] and heard[1200.].keys==["kill","far"] and heard[4000.].keys==["far"],"crack close by, rumble far away, both between")
	check(heard[300.].gain>heard[1200.].gain and heard[1200.].gain>heard[4000.].gain,"quieter with distance")
	check(heard[4000.].wait>heard[300.].wait+3.,"later with distance")
	fresh()
	r.at("kill",ear+Vector3(0,0,-9500))
	r.at("gun",ear+Vector3(0,0,-6500))
	check(r.later.is_empty(),"nothing from beyond hearing range")
	fresh()
	for i in 200: r.at("hit",ear+Vector3(60.*i*cos(i),0,60.*i*sin(i)))
	check(r.later.size()<=28,"waiting sounds are limited, %d"%r.later.size())
	fresh()
	r.place("kill",ear,1.,1.)
	var boom=used()[0]
	for i in 100: r.place("gun",ear,.5,1.)
	check(boom.stream in r.FX.kill,"a burst of gunfire does not cut off an explosion")
	# Every danger has its own tone, and none of them runs in the menu.
	var a=g.arena
	var j=g.player
	g.panel.visible=false
	a.weapon=0
	a.danger=false
	a.targeted=false
	check(r.tones(j).is_empty(),"quiet without a lock or a danger")
	var heard_as={}
	for c in [["heat lock",false,true,0,1],["radar lock",false,true,0,2],["heat missile",true,true,1,1],["radar missile",true,true,2,2]]:
		a.danger=c[1]
		a.targeted=c[2]
		a.missile_type=c[3]
		a.enemy_lock=c[4]
		var t=r.tones(j)
		heard_as[c[0]]=[t.keys()[0],t.values()[0][1]] if t.size()==1 else null
	print("INFO ",heard_as)
	check(not heard_as.values().has(null) and heard_as.values().all(func(x): return heard_as.values().count(x)==1),"four dangers, four different tones")
	a.danger=false
	a.targeted=false
	var foe=g.actors[1]
	for x in [j,foe]: x.freeze=true
	j.position=Vector3(0,3000,0)
	foe.position=Vector3(0,3000,-1500)
	a.selected=foe
	a.weapon=1
	var growl=[]
	for share in [0.,.5,1.]:
		a.lock=share*a.lock_time(j,1)
		growl.append(r.tones(j).growl[1])
	check(a.seeker_reason()=="" and growl[0]<growl[1] and growl[2]>growl[1]*1.4,"the seeker growl rises to a high note when it locks %s"%[growl])
	g.panel.visible=true
	check(r.tones(j).is_empty(),"silent in the menu")
	g.panel.visible=false
	# The voice speaks when the path meets the ground, level flight above it stays quiet.
	j.position=Vector3(0,g.terrain.ground(0,0)+700.,0)
	j.linear_velocity=Vector3(0,-160,-160)
	check(a.ground_ahead(j),"pull up in a dive at the ground")
	j.position.y=4500.
	j.linear_velocity=Vector3(0,0,-220)
	check(not a.ground_ahead(j),"no pull up high above it")
	check(r.FX.pull_up.get_length()>1.5 and r.TONES.values().all(func(s): return s.get_length()>.3),"recordings are there")
	# Voice only where the real aircraft has one. Propellers say nothing at all.
	var voices=g.Jet.FRAMES.filter(func(f): return f.voice).map(func(f): return f.title)
	check(voices==["RAVEN","SPECTRE","SHRIKE"] and g.Jet.FRAMES.all(func(f): return not f.voice or f.era>=3),"voice warning on %s"%[voices])
	# Loud enough where small speakers can play it: the share of each tone above about 300 Hz.
	for key in ["growl","heat_on_you"]:
		var data=r.TONES[key].duplicate()
		var pb=data.instantiate_playback()
		pb.start(0.)
		var low=0.
		var body=0.
		var all=0.
		var rate=AudioServer.get_mix_rate()
		var x=PackedFloat32Array()
		while x.size()<int(rate*.9): for v in pb.mix_audio(1.,2048): x.append((v.x+v.y)*.5)
		for v in x:
			low+=(v-low)*(1.-exp(-TAU*300./rate))
			body+=(v-low)*(v-low)
			all+=v*v
		check(sqrt(body/x.size())>.12 and body/all>.6,"%s: %.2f loud above 300 Hz, %d%% of it"%[key,sqrt(body/x.size()),100.*body/all])
	quit(0 if ok else 1)
