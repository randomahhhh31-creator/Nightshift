extends Node3D
const LABEL=["CANNON","HEAT","RADAR","BOMB"]
# The four weapon slots. What sits in each depends on the aircraft and its kit, see stores.gd.
const TUNE=preload("res://tuning/weapons.tres")
const Arsenal=preload("res://combat/arsenal.gd")
const Shot=preload("res://combat/ballistics.gd")
const Hull=preload("res://flight/hull.gd")
const Seekers=preload("res://combat/seekers.gd")
const CREDIT=25. # Seconds an attacker keeps the kill after the last hit
var g
var fx=preload("res://combat/fx.gd").new()
var ammo: # Shells, heat, radar, bombs and rockets on the player's aircraft
	get: return g.player.stores.counts()
var decoys: # Flares and chaff
	get: return g.player.stores.decoys
var weapon=0
var selected
var lock=0.
var delay=0.
var shots=[]
var sites=[]
var props=[] # Practice targets. Offline only, never sent over the network.
var cooldown={}
var signal_time=[0.,0.] # Until the next flare and chaff may be dropped
var seekers=Seekers.new()
var danger=false
var threat=null # The missile about to hit, see seekers.gd
var judged=[0.,0,false] # Last decoy result for the HUD: [time left, message, about our own missile]
var tactics=preload("res://combat/tactics.gd").new()
var targeted=false
var enemy_lock=0
var alerts=[]
var watching=[] # Who can find the player now, see watchers()
var known=null # Whether a stealth aircraft has been found. Null for all others
var warn_after=0.
var missile_type=0
var cue_key=""
var cue_wait=0.
var smoke_wait=0.
var marks=[] # Hit confirmations for the HUD: [time left, part, went down]
const CAM=preload("res://tuning/camera.tres")
var feed=[] # Kill lines: [time left, text]
var vis=0.
var ended=false
var notice=""
var notice_left=0.
var warnings=0.
var white=Color("f8edce")
var orange=Color("ff7026")
const GLOW=preload("res://assets/flare_01.png")
var active_ai=true
var sam_interval=preload("res://tuning/ai.tres").launcher_interval
var shot_count=0
func loadout(j): return j.stores.rooms()
func hostile(x,y): return x!=y and (not x is RigidBody3D or not y is RigidBody3D or x.team<0 or y.team<0 or x.team!=y.team)
func lock_time(j,slot):
	var m=j.stores.missile(slot)
	return m.lock if m and slot in [1,2] else 0.
func pause(j,slot):
	var m=j.stores.missile(slot)
	return m.delay if m else 0. # Guns keep their own rhythm, see stores.trigger()
# Longest shot at this target. A small signature shortens it, never to nothing.
func reach(j,slot,t=null):
	if slot==0: return j.stores.main_gun().reach
	var m=j.stores.missile(slot)
	if not m: return 0.
	if not t is RigidBody3D or not m.seeks(): return m.reach
	if slot==2: return m.reach*clampf(sqrt(t.stores.echo()),.45,1.15)
	# A hot tailpipe is seen from far behind, a cold nose only from close. An afterburner shows from anywhere.
	var burning=t.spool>1.06 and not t.frame.propeller
	var behind=smoothstep(-.8,.7,(-t.basis.z).dot(j.position.direction_to(t.position)))
	return m.reach*clampf(sqrt(t.frame.heat_sign*(1.35 if burning else 1.))*lerpf(maxf(m.front,.85) if burning else m.front,1.,behind),.35,1.15)
# How far away an aircraft is noticed at all: markers, the radar map and the AI's eyes. A radar, carried
# by jets from the missile age on, sees much further than the pilot's own eyes.
func sweep(viewer): return 45000. if viewer and not viewer.frame.propeller and viewer.frame.era>=2 else 9000.
func seen(t,viewer=null):
	if not t is RigidBody3D: return 9000.
	return minf(sweep(viewer)*clampf(sqrt(t.stores.echo()),.45,1.),t.stores.veil())
# Stealth. Beyond its own distance such an aircraft has no marker, no radar dot and cannot be locked,
# by anyone, until it opens a bay. One rule for players, guests, the AI and ground launchers.
func hidden(viewer,t,slack=1.):
	return t is RigidBody3D and hostile(viewer,t) and viewer.position.distance_to(t.position)>t.stores.veil()*slack
# Everyone hostile who can find this aircraft right now, nearest first.
func watchers(j):
	var list=[]
	for t in g.actors+(sites if g.sams else []):
		if t!=j and t.visible and hostile(t,j) and not hidden(t,j) and t.position.distance_to(j.position)<=seen(j,t if t is RigidBody3D else null): list.append(t)
	list.sort_custom(func(x,y): return x.position.distance_squared_to(j.position)<y.position.distance_squared_to(j.position))
	return list
# Says it out loud when a stealth aircraft is found, and when it has slipped away again.
func watch(p):
	watching=watchers(p) if p.visible else []
	var now=not watching.is_empty() if p.visible and p.frame.stealth_range>0. else null
	if now!=null and known!=null and now!=known:
		say("DETECTED   /   "+tag(watching[0]) if now else "UNSEEN AGAIN")
		g.audio.play_fx("overheat" if now else "switch",1. if now else 1.6)
	known=now
# The player's own target. It is dropped once it can no longer be found.
func keep_target():
	if is_instance_valid(selected) and selected.visible:
		if not hidden(g.player,selected,1.08): return
		var name=tag(selected)
		selected=null
		cycle()
		say(name+"   /   LOST FROM RADAR")
	else: cycle()
# Why this pilot cannot lock this target now, or nothing. One rule for the player, guests and AI.
func why(j,slot,t):
	if not t is RigidBody3D or not t.visible or not hostile(j,t): return "NO TARGET"
	if hidden(j,t): return "STEALTH   /   GET WITHIN %.1f KM"%(t.stores.veil()*.001)
	var m=j.stores.missile(slot)
	if not m or not m.seeks() or j.stores.count(slot)<=0: return "EMPTY"
	var gap=t.position-j.position
	var far=gap.length()
	if far>=reach(j,slot,t):
		if far>=m.reach: return "OUT OF RANGE"
		return "WEAK HEAT   /   GET CLOSER OR BEHIND IT" if slot==1 else "WEAK SIGNAL   /   GET CLOSER"
	if far<m.nearest: return "TOO CLOSE"
	if (-j.basis.z).dot(gap/maxf(far,1.))<=cos(deg_to_rad(m.cone)): return "POINT NOSE AT TARGET"
	if slot==1:
		if m.rear<180. and (-t.basis.z).dot(gap/maxf(far,1.))<cos(deg_to_rad(m.rear)): return "NEEDS THE TAILPIPE   /   GET BEHIND"
		if g.weather.bank(j.position,g.scenario)>=.7 or g.weather.bank(t.position,g.scenario)>=.7: return "CLOUD BLOCKS HEAT"
		if seekers.glare(m,j.position,t.position): return "SUN BLINDS THE SEEKER"
	return ""
func seeker_reason(): return why(g.player,weapon,selected)
# Fires if the slot has something left. Bays take a moment to open first. The caller keeps the pause.
func shoot(j,slot,target,dir):
	var kit=j.stores
	if slot==0:
		# Both kinds of gun hang on one trigger and each fires when it is ready. Without a direction
		# the shells get the pilot's small aiming help, worked out for each gun.
		var fired=false
		for i in kit.picks():
			if not kit.trigger(i): continue
			launch(j,0,target,dir if dir!=null else Shot.assist(j,target,kit.gun(i)),0,i)
			fired=true
		return fired
	var i=kit.next(slot)
	if i<0 or kit.release: return false
	if j.frame.stations[i].mount==3 and kit.bay<1.: kit.release=[slot,target]
	else: let_go(j,slot,target)
	return true
func let_go(j,slot,target):
	var i=j.stores.next(slot)
	if i<0: return
	if j.frame.stations[i].mount==3: j.stores.bay_open=.55
	j.stores.take(i)
	launch(j,slot,target,-j.basis.z,j.stores.rack[i],i)
func breakup(j,pos,velocity):
	var wreck=preload("res://combat/wreck.gd").new()
	add_child(wreck)
	wreck.position=pos
	wreck.begin(self,j,j.basis,velocity)
	j.set_meta("wreck",wreck)
	fx.explode(pos,15.,velocity*.5)
	if j==g.player and g.pilot.shake: g.pilot.kick(1.4)
	g.audio.at("kill",pos)
	if pos.y-g.terrain.ground(pos.x,pos.z)<30.: g.audio.at("ground",pos)
	return wreck
# One wing or tail comes off. The skin calls this on every computer once the part is missing.
func shed(j,part):
	if not j.visible: return
	var wreck=preload("res://combat/wreck.gd").new()
	add_child(wreck)
	wreck.position=j.position
	wreck.begin(self,j,j.basis,j.linear_velocity,part)
	var at=j.to_global(j.frame.boxes[part].get_center())
	fx.explode(at,5.,j.linear_velocity*.8)
	g.audio.at("snap",at)
	g.audio.at("tear",at)
	if j==g.player: g.pilot.kick(1.)
func cues(dt):
	# Our own radar pings while it locks and chirps once it has. Heat seekers growl instead, see radio.gd.
	var key=""
	if weapon==2 and g.player.visible and seeker_reason()=="" and lock>.01: key="radar_lock" if lock>=lock_time(g.player,2)-.0001 else "radar_ping"
	cue_wait-=dt
	if key and (key!=cue_key or cue_wait<=0.):
		var held=key=="radar_lock" and key==cue_key
		g.audio.play_fx("radar_hold" if held else key)
		cue_wait=.42 if key=="radar_ping" else (1.1 if held else 1.6)
	cue_key=key
	smoke_wait-=dt
	if smoke_wait<=0.:
		smoke_wait=.05
		for j in g.actors:
			if j.visible: trails(j)
	for list in [marks,feed]:
		for item in list.duplicate():
			item[0]-=dt
			if item[0]<=0.: list.erase(item)
# Damage smoke, fire, leaking fuel and vapour. Everything here is drawn from replicated state.
func trails(j):
	var h=j.hull
	var frame=j.frame
	var v=j.linear_velocity
	if j.position.distance_squared_to(g.cam.global_position)>4.9e7: return
	if h.fire():
		var at=j.to_global(frame.boxes[6].get_center()+Vector3(randf_range(-.6,.6),.3,randf_range(-1.5,1.5)))
		fx.puff(1,at,v*.93,.3,2.6,4.2,Color(1.,.5,.16))
		fx.puff(0,j.to_global(frame.boxes[6].get_center()),v*.35,2.8,2.2,9.,Color(.05,.045,.045,.95),2.)
	elif h.part[6]<.7 or j.hp<45.:
		var shade=lerpf(.1,.42,clampf(h.part[6],0.,1.))
		fx.puff(0,j.to_global(frame.boxes[6].get_center()),v*.35,1.9,1.5,6.,Color(shade,shade,shade,.7),1.)
	if h.leaking() and h.fuel>0.:
		fx.puff(0,j.to_global(frame.boxes[7].get_center()+Vector3.DOWN*.6),v*.55,1.1,.7,3.2,Color(.82,.84,.82,.4))
	for i in [1,2]:
		var box=frame.boxes[i]
		var side=-1. if i==1 else 1.
		if h.lost(i):
			if randf()<.5: fx.puff(2,j.to_global(Vector3(side*absf(box.position.x if i==2 else box.end.x),0.,box.get_center().z)),v*.8+Vector3(randf_range(-9,9),randf_range(-9,9),0),.4,.4,.1,Color(1.,.6,.25),-9.)
			continue
		if h.part[i]<.45: fx.puff(0,j.to_global(box.get_center()),v*.4,1.2,1.,4.,Color(.3,.3,.3,.45))
		# Vapour pulls off the tips and over the wing in hard turns, more in damp air near cloud.
		var pull=absf(j.gs)-4.6+j.get_meta("damp",0.)*2.4
		if pull>0. and j.speed>95.*j.pace:
			var strength=clampf(pull*.2,0.,.62)
			fx.puff(0,j.to_global(Vector3(side*(frame.span*.5-.1),0.,box.end.z-.8)),v*.12,.95,.35,1.5,Color(.93,.94,.95,strength))
			if pull>1.7: fx.puff(0,j.to_global(Vector3(side*frame.span*.24,.5,box.get_center().z)),v*.86,.16,2.4,4.2,Color(.95,.96,.97,strength*.45))
# True when the way it is going meets the ground within a few seconds, also at a mountainside.
func ground_ahead(p):
	for t in [.8,1.6,2.4,3.2,4.]:
		var at=p.position+p.linear_velocity*t
		if at.y-g.terrain.ground(at.x,at.z)<12.+t*4.: return true
	return false
func key(what): return g.pilot.controls.pad_hint(what) if g.pilot.using_pad else g.pilot.controls.hint(what)
func update_alerts(dt):
	cues(dt)
	for i in 2: signal_time[i]=maxf(0.,signal_time[i]-dt)
	judged[0]-=dt
	var p=g.player
	watch(p)
	var list=[]
	if p.visible:
		var ground=p.position.y-g.terrain.ground(p.position.x,p.position.z)
		if danger: list.append("RADAR MISSILE   /   %s  CHAFF"%key("chaff") if missile_type==2 else "HEAT MISSILE   /   %s  FLARE%s"%[key("flare"),"   /   AB OFF" if p.boost else ""])
		if p.hull.fire(): list.append("FIRE   /   DIVE TO PUT IT OUT")
		if targeted: list.append("RADAR TRACK" if enemy_lock==2 else "HEAT TRACK")
		var landing=p.gear and p.speed<125.*p.pace
		if not landing and not p.grounded:
			if ground_ahead(p): list.push_front("PULL UP")
			elif ground<130.: list.append("LOW ALTITUDE")
		if p.hull.crippled(): list.append("AIRFRAME LOST")
		elif p.hull.part[6]<.4 or p.hull.fuel<.2: list.append("ENGINE FAILING")
		elif p.hp<45. or p.hull.part[1]<.4 or p.hull.part[2]<.4: list.append("HEAVY DAMAGE   /   LAND TO REPAIR")
		if weapon==0 and p.stores.count(0)<=p.stores.room(0)/8: list.append("LOW AMMO" if p.stores.count(0) else "RELOADING GUNS")
		if not p.grounded:
			if p.loose()>.2 or (p.vectored() and p.hold and p.aoa>0.): pass
			elif p.stalled: list.push_front("STALL    /    UNLOAD")
			elif p.buffet and not p.limiter: list.append("HIGH AOA    /    EASE OFF")
			elif p.speed>1. and p.speed<85.*p.pace and not landing: list.append("LOW ENERGY")
			elif absf(p.gs)>p.tune.max_g*1.04: list.append("G LIMIT")
			# Asked to point the nozzles by hand, but turned broadside at this speed it would break up.
			if p.hand_locked():
				var word="TVC LOCKED   /   %d G, LIMIT %d   /   SLOW TO %d KM/H"%[ceili(p.broadside*p.tune.max_g),roundi(p.tune.max_g),int(p.hand_speed()*.36)*10]
				if list and list[0]=="PULL UP": list.insert(1,word)
				else: list.push_front(word)
	warn_after-=dt
	# The words before the first stroke name the warning. Numbers after it may change without a new sound.
	if list and (not alerts or list[0].get_slice("   /",0)!=alerts[0].get_slice("   /",0) or warn_after<=0.):
		# Locks and missiles have tones of their own that run as long as the danger does.
		# Only aircraft with a voice warning say PULL UP. Older jets have a plain horn, propellers nothing.
		if list[0]=="PULL UP":
			if p.frame.voice: g.audio.play_fx("pull_up")
			elif p.frame.era>0: g.audio.play_fx("warning")
		elif p.stalled or not (danger or targeted): g.audio.play_fx("warning")
		warnings+=1
		warn_after=2.1 if list[0]=="PULL UP" else (.8 if p.stalled else (1.3 if danger else 4.))
	alerts=list
func contacts():
	var items=[]
	var p=g.player
	var f=-p.basis.z
	var flat=Vector2(f.x,f.z).normalized()
	if flat.length_squared()<.1: flat=Vector2.UP
	for t in targets():
		var offset=t.position-p.position
		var planar=Vector2(offset.x,offset.z)
		if hostile(p,t) and offset.length()>seen(t,p) and t!=selected or hidden(p,t,1.08 if t==selected else 1.): continue
		var delta=Vector2(planar.dot(Vector2(-flat.y,flat.x)),-planar.dot(flat))
		var lit=t==selected and weapon in [1,2] and lock>=lock_time(p,weapon)
		items.append({"node":t,"dir":delta.limit_length(sweep(p))/sweep(p),"distance":offset.length(),"air":t is RigidBody3D,"friend":not hostile(p,t),"locked":lit})
	return items
func attach(game):
	g=game
	seekers.a=self
	add_child(fx)
	g.player.set_meta("home",g.player.position)
	tactics.reset(g.player)
	bot()
	for pos in [Vector2(-920,1540),Vector2(2800,-3500),Vector2(-3120,-8600)]:
		var site=Node3D.new()
		add_child(site)
		site.position=Vector3(pos.x,g.terrain.ground(pos.x,pos.y)+6,pos.y)
		site.set_meta("hp",100.)
		site.set_meta("callsign","SITE "+str(sites.size()+1))
		site.set_meta("next",9.+sites.size()*5.)
		sites.append(site)
		var model=preload("res://assets/sam.glb").instantiate()
		model.position.y=-6.
		site.add_child(model)
	range_targets()
	for j in g.actors: decorate(j)
	cycle()
# Trucks and boards beside the runway. Solo only: they never appear in a match with others.
func range_targets():
	for i in 8:
		var node=Node3D.new()
		add_child(node)
		var x=g.terrain.field.x+(430. if i<5 else 520.)+(i%2)*26.
		var z=g.terrain.field.y-560.+i*(58. if i<5 else 95.)
		node.position=Vector3(x,g.terrain.ground(x,z)+2.,z)
		node.rotation.y=.3*i if i<5 else 0.
		var m=MeshInstance3D.new()
		m.mesh=preload("res://assets/world/truck.res") if i<5 else preload("res://assets/world/board.res")
		m.material_override=g.terrain.concrete
		m.position.y=-2.
		m.visibility_range_end=7000.
		node.add_child(m)
		node.set_meta("full",40. if i<5 else 70.)
		node.set_meta("hp",node.get_meta("full"))
		node.set_meta("radius",8.)
		node.set_meta("callsign",("TRUCK " if i<5 else "BOARD ")+str(i+1 if i<5 else i-4))
		props.append(node)
func bot():
	if g.actors.size()>=12: return
	var i=g.actors.size()
	var j=g.spawn("VIPER "+str(i),Vector3(48+(i-1)*320,1490,5840-i*230))
	j.set_meta("home",j.position)
	j.set_meta("ai",true)
	tactics.reset(j)
	if g.actors.size()>2: decorate(j)
var sprite_materials={}
func sprite(parent,p,diameter,col,tex):
	var b=Sprite3D.new()
	b.texture=tex
	b.pixel_size=diameter/tex.get_width()
	b.position=p
	b.modulate=col
	b.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	# Kenney masks have opaque black backgrounds and require additive blending.
	if not sprite_materials.has(tex):
		var mat=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo=true
		mat.albedo_texture=tex
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale=true
		mat.render_priority=100
		sprite_materials[tex]=mat
	b.material_override=sprite_materials[tex]
	parent.add_child(b)
	return b
static var streaks={}
static var streak_mats={}
# Two crossed ribbons, bright at the head. A bullet is a long thin needle. A cannon shell is short and
# broad with a second, hotter pair of ribbons at the front.
static func streak_mesh(gun):
	var key=[gun.size,gun.kind]
	if streaks.has(key): return streaks[key]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts=[[.13*gun.size,9.+11.*gun.size]] if gun.kind==0 else [[.2*gun.size,5.+5.*gun.size],[.38*gun.size,2.2*gun.size]]
	for part in parts:
		for side in [Vector3.RIGHT,Vector3.UP]:
			for v in [[-1,0],[1,0],[1,1],[-1,0],[1,1],[-1,1]]:
				st.set_color(Color(1,1,1,1.-v[1]))
				st.add_vertex(side*v[0]*part[0]+Vector3.BACK*v[1]*part[1])
			# A pointed nose
			for v in [[-1,0],[0,-1],[1,0]]:
				st.set_color(Color.WHITE)
				st.add_vertex(side*v[0]*part[0]+Vector3.BACK*v[1]*part[0]*4.)
	streaks[key]=st.commit()
	return streaks[key]
# Every gun has its own colour. Other people's fire leans to orange, so you can tell it from your own.
static func streak_mat(gun,ours,lit):
	var key=[gun.tracer,ours,lit]
	if streak_mats.has(key): return streak_mats[key]
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.albedo_color=(gun.tracer if ours else gun.tracer.lerp(Color("ff7a3a"),.3))*(1.25 if lit else .8)
	if not lit: mat.albedo_color.a=.22
	else: mat.albedo_color.a=1.
	mat.disable_fog=true
	mat.render_priority=100
	streak_mats[key]=mat
	return mat
# The visible shell, missile or bomb. Used for real shots and for a guest's copies of them.
func bolt(at,v,id,friendly=false,turn=null,gun=null,lit=true):
	var b=MeshInstance3D.new()
	b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if id==0:
		if not gun: gun=Arsenal.SPARE_GUN
		b.mesh=streak_mesh(gun)
		b.material_override=streak_mat(gun,friendly,lit)
	else: b.mesh=store_mesh(id)
	b.position=at
	add_child(b)
	if turn!=null: b.basis=turn
	else: point(b,v)
	return b
# Motor flame. Added the moment the motor lights.
func ignite(b,m):
	if m.burn<=0. or b.has_meta("lit"): return
	b.set_meta("lit",true)
	sprite(b,Vector3.BACK*(b.mesh.get_aabb().size.z*.5+.3),5.,orange,GLOW)
	fx.puff(3,b.position,Vector3.ZERO,.12,7.,4.,Color(1.,.8,.5))
static var meshes={}
static func store_mesh(id):
	if not meshes.has(id):
		var scene=Arsenal.LIST[id].model.instantiate()
		meshes[id]=scene.find_children("*","MeshInstance3D")[0].mesh
		scene.free()
	return meshes[id]
func point(b,v):
	if v.length_squared()>1.: b.basis=Basis.looking_at(v,Vector3.UP if absf(v.normalized().y)<.99 else Vector3.RIGHT)
func decorate(j):
	if j.has_meta("burn"):
		for b in j.get_meta("burn"): b.free()
		j.remove_meta("burn")
	if j.frame.propeller: return
	j.set_meta("burn",Array(j.frame.nozzles).map(func(at): return sprite(j,at+Vector3.BACK*.3,2.3,orange,GLOW)))
func targets():
	var all=[]
	for t in g.actors+sites+(props if not g.net.started else []):
		if t!=g.player and t.visible: all.append(t)
	return all
func tag(t):
	return t.callsign if t is RigidBody3D else t.get_meta("callsign")
# Where the pilot points: the aim ring, or the middle of the picture while looking around.
func pointer():
	var p=g.pilot
	if p.initialized and (p.free or (p.manual_mode and p.orbit.length()>.05)): return -g.cam.global_basis.z
	return -g.player.basis.z if p.manual_mode else p.aim
# How far a target is from there, in radians as seen on the screen. Aircraft go before things on the ground,
# and what has a marker goes before what is too far away to have one.
func off_pointer(t,way):
	var p=g.player
	var eye=g.cam.global_position if g.pilot.initialized and g.cam.global_position.distance_to(p.position)<90. else p.position
	var off=way.angle_to(eye.direction_to(t.position))
	if not t is RigidBody3D and weapon!=3: off=off*1.6+.03
	return off+p.position.distance_to(t.position)*4.e-6+(4. if t.position.distance_to(p.position)>seen(t,p) else 0.)
var offered=[] # Targets this row of presses has gone through
var offered_at=-99.
var offered_way=Vector3.ZERO
# Selects the enemy nearest to the pointer. Pressed again soon after, without pointing elsewhere, it goes on to
# the next nearest, so one hidden behind another can be reached.
func cycle(pressed=false):
	var list=targets()
	list=list.filter(func(t): return not hidden(g.player,t) and (t is RigidBody3D or weapon not in [1,2]))
	var foes=list.filter(func(t):return hostile(g.player,t))
	if foes: list=foes
	var way=pointer()
	var wait=g.scenario-offered_at
	if not pressed or wait<0. or wait>g.pilot.CTL.next_target_seconds or way.angle_to(offered_way)>.12: offered.clear()
	offered=offered.filter(func(t): return is_instance_valid(t))
	var fresh=list.filter(func(t): return not t in offered)
	if not fresh:
		offered.clear()
		fresh=list
	var best=null
	for t in fresh:
		if not best or off_pointer(t,way)<off_pointer(best,way): best=t
	if pressed and best:
		offered.append(best)
		offered_at=g.scenario
		offered_way=way
	if best!=selected: lock=0.
	selected=best
func refill():
	g.player.stores.refill()
func say(s):
	notice=s
	notice_left=2.
func handle(what):
	if ended or not g.player.visible: return
	match what:
		"weapon":
			for i in 4:
				weapon=(weapon+1)%4
				if loadout(g.player)[weapon]>0: break
			if weapon in [1,2] and not selected is RigidBody3D: cycle()
			lock=0.
			g.audio.play_fx("switch")
		"guns":
			var kit=g.player.stores
			if kit.frame.gun and kit.frame.cannon: kit.gun_mode=(kit.gun_mode+1)%3
			if weapon!=0: lock=0.
			weapon=0
			g.audio.play_fx("switch")
			say(("GUNS   /   " if kit.picks().size()>1 else "")+kit.gun_name())
		"target":
			cycle(true)
			g.audio.play_fx("switch")
			if selected: say("TARGET   /   "+tag(selected))
		"flare","chaff":
			var i=0 if what=="flare" else 1
			if decoys[i]<=0 or signal_time[i]>0.: return
			decoys[i]-=1
			signal_time[i]=Seekers.WAIT
			seekers.pop(g.player,i)
		"fire":
			if weapon in [1,2] and seeker_reason()!="": return
			var p=g.player
			if delay>0. or lock<lock_time(p,weapon): return
			if not shoot(p,weapon,selected,null if weapon==0 else -p.basis.z): return
			delay=pause(p,weapon)
			if weapon in [1,2]: say(p.stores.missile(weapon).title+"   /   LAUNCHED")
			if weapon!=0: lock=0.
func lead_point(): return Shot.aim_point(g.player,selected)
# Flares burn for a few seconds and trail smoke. Chaff is a spreading, glittering cloud.
func spill(j,kind):
	if j.position.distance_squared_to(g.cam.global_position)<4.e7:
		if kind==0:
			for i in 6:
				var side=-1. if i%2 else 1.
				var v=j.linear_velocity*1.1+j.basis*Vector3(side*randf_range(12,34),randf_range(-30,-6),randf_range(2,16))
				var tail=j.to_global(Vector3(side*.8,-.6,3.))
				fx.puff(3,tail,v,2.6,7.,3.,Color(1.,.86,.62),-15.)
				fx.puff(1,tail,v,1.5,2.2,.8,Color(1.,.62,.28),-15.)
				for k in fx.many(4): fx.puff(0,tail,v*(1.-k*.2),2.4+k*.4,.7,4.5,Color(.86,.85,.82,.5),-9.+k*2.)
			fx.puff(3,j.to_global(Vector3(0,-.6,3.)),j.linear_velocity*.9,.18,13.,9.,Color(1.,.9,.7))
		else:
			for i in fx.many(8):
				var v=j.linear_velocity*.85+j.basis*Vector3(randf_range(-16,16),randf_range(-10,8),randf_range(0,14))
				fx.puff(0,j.to_global(Vector3(0,-.4,4.)),v,3.4,1.2,11.,Color(.78,.82,.86,.34),-2.)
			for i in fx.many(16):
				var v=j.linear_velocity*.93+j.basis*Vector3(randf_range(-24,24),randf_range(-18,6),randf_range(-4,20))
				fx.puff(2,j.to_global(Vector3(0,-.4,4.)),v,randf_range(.8,2.2),.16,.1,Color(.6,.68,.75),-3.)
	if j==g.player:
		g.audio.play_fx(["flare","chaff"][kind])
		g.audio.play_fx("pop",.8 if kind==0 else .5,1. if kind==0 else 1.4)
	else: g.audio.at(["flare","chaff"][kind],j.position)
func muzzle(j,i): return j.position+j.basis*j.stores.barrel(i)
# Puts one shot in the air. Weapon number and station default to what this aircraft would fire next.
func launch(owner,kind,target,dir,id=-1,station=-1):
	var at=owner.position+dir*10.
	var v
	var turn=null
	var m=null
	var drop=0.
	var gun=null
	if kind==0:
		# For a gun the station says which of the two it was.
		id=0
		if station<0: station=owner.stores.picks()[-1]
		gun=owner.stores.gun(station)
		at=muzzle(owner,station)
		v=owner.linear_velocity+Shot.scatter(dir,shot_count,gun.spread)*gun.muzzle_speed
		flash(owner,at,gun)
	elif owner is RigidBody3D:
		if id<0: id=owner.stores.kind(kind)
		if id<=0: id=[0,Arsenal.ADDER,Arsenal.PIKE,Arsenal.ANVIL][kind]
		if station<0: station=owner.stores.next(kind)
		m=Arsenal.LIST[id]
		turn=owner.basis.orthonormalized()
		at=owner.position+turn*(owner.frame.stations[station].at if station>=0 else Vector3.DOWN*1.6)
		drop=drop_time(m,owner,station)
		v=owner.linear_velocity-turn.y*TUNE.drop_speed if drop>0. else dir*(owner.linear_velocity.length()+24.)
	else:
		id=Arsenal.MANTIS
		m=Arsenal.LIST[id]
		at=owner.position+Vector3.UP*35.
		v=owner.position.direction_to(target.position)*385.
	var s={"id":shot_count,"node":bolt(at,v,id,owner==g.player,turn,gun,kind!=0 or owner.stores.glows(station)),"gun":gun,"owner":owner,"target":target if m and m.seeks() or not m else null,"v":v,"kind":kind,"w":id,"m":m,"station":station,"drop":drop,"life":0.,"end":m.life if m else gun.life,"trail":0.,"lure":null,"press":0.,"dark":0.}
	shots.append(s)
	shot_count+=1
	if m:
		if owner is RigidBody3D and m.seeks(): owner.stores.reveal()
		if drop<=0.: ignite(s.node,m)
		launch_sound(owner,at,drop>0.,m)
func flash(owner,at,gun):
	fx.puff(3,at,owner.linear_velocity,.05,2.6*gun.size,1.6*gun.size,Color(1.,.8,.45))
	if gun.size>1.4: fx.puff(0,at,owner.linear_velocity*.9,.35,1.,3.2,Color(.7,.68,.64,.35))
	g.audio.gun(owner,gun)
func drop_time(m,owner,station):
	if m.burn<=0.: return INF
	var mount=owner.frame.stations[station].mount if station>=0 else 0
	return TUNE.drop_seconds if mount==3 or (m.launch==1 and mount!=1) else 0.
func launch_sound(owner,at,dropped,m):
	var key="release" if dropped else ["launch","launch","launch_big","rocket"][m.slot]
	if owner==g.player: g.audio.play_fx(key)
	else: g.audio.at(key,at)
func burst(p,r,_col): fx.explode(p,r*.5)
# Host only. Part picks one component. Without a part the whole structure takes the damage.
func damage(t,amount,source,part=-1):
	if not t.visible or (t==g.player and g.safe) or (source is RigidBody3D and source!=t and not hostile(source,t)): return
	if t is RigidBody3D:
		var failed=[]
		if source is RigidBody3D and source!=t:
			t.hull.by=source
			t.hull.by_at=g.scenario
		if part>=0:
			var real=amount/t.frame.armor
			failed=t.hull.hit(part,real)
			t.hp-=real*Hull.SHARE[part]
		else: t.hp-=amount
		if source is RigidBody3D and source!=t and part>=0: report(source,t,part,failed.size()>0 or t.hp<=0.)
		if t==g.player: g.pilot.kick(clampf(amount*.012,.1,.9))
		if t.hp>0.: return
		# A crash or a ground launcher that finishes a jet leaves the kill with the pilot who broke it.
		if not source is RigidBody3D and is_instance_valid(t.hull.by) and g.scenario-t.hull.by_at<CREDIT: source=t.hull.by
		breakup(t,t.position,t.linear_velocity)
		note_death(t,source)
		t.deaths+=1
		t.freeze=true
		t.collision_layer=0
		t.collision_mask=0
	else:
		t.set_meta("hp",t.get_meta("hp")-amount)
		if source==g.player: marks.append([.35,0,t.get_meta("hp")<=0.])
		if t.get_meta("hp")>0.: return
	if source is RigidBody3D and source!=t: source.kills+=1
	say(tag(t)+"   /   DOWN")
	feed.append([6.,(tag(source)+"   ›   " if source is RigidBody3D and source!=t else "")+tag(t)])
	if t==g.player and g.pilot.shake and not Input.get_connected_joypads().is_empty(): Input.start_joy_vibration(Input.get_connected_joypads()[0],.6,.9,.3)
	if not t is RigidBody3D:
		burst(t.position,36,orange)
		g.audio.at("ground",t.position)
	t.hide()
	# A player watches the wreck for a while before the next aircraft.
	cooldown[t]=((4. if t is RigidBody3D and t.get_meta("ai",false) else CAM.death_seconds) if g.respawns or not t is RigidBody3D else INF) if t is RigidBody3D else 14.
# Who killed this aircraft, with what and from how far, for the screen of whoever flew it.
func note_death(t,source):
	var by=-1
	var far=0.
	var what=str(t.get_meta("struck",""))
	if source is RigidBody3D and source!=t:
		by=g.actors.find(source)
		far=source.position.distance_to(t.position)
	elif source in sites: by=-2
	t.set_meta("death",{"by":by,"range":far,"weapon":what})
	if g.net.started: g.net.tell_death(t)
func report(shooter,victim,part,big):
	if shooter==g.player: confirm(part,big)
	elif g.net.started: g.net.tell_hit(shooter,victim,part,big)
func confirm(part,big):
	marks.append([.4 if big else .22,part,big])
	if marks.size()>8: marks.pop_front()
	g.audio.play_fx("tick_big" if big else "tick")
	if big and part>0: say(Hull.NAMES[part]+"   /   GONE" if part<6 else Hull.NAMES[part]+"   /   HIT")
# An AI pilot enters the fight ahead of a player and facing them, never right in front of their guns.
func cruise(j): return 205. if not j.frame.propeller else clampf(205.*j.pace,115.,150.)
func arrive(j):
	if g.battle: return
	if not j is RigidBody3D or not j.get_meta("ai",false) or not j.visible: return
	var foe=null
	for x in g.actors:
		if x!=j and x.visible and not x.get_meta("ai",false) and (not foe or x.position.distance_squared_to(j.position)<foe.position.distance_squared_to(j.position)): foe=x
	if not foe: return
	var way=(-foe.basis.z*Vector3(1,0,1)).normalized() if absf(foe.basis.z.y)<.95 else Vector3.FORWARD
	way=way.rotated(Vector3.UP,randf_range(-.6,.6))
	var at=foe.position+way*randf_range(3300.,3900.)
	# Near the edge of the area it comes from the middle instead.
	if maxf(absf(at.x),absf(at.z))>10500.: at=foe.position+(-foe.position*Vector3(1,0,1)).normalized()*3600.
	at.y=clampf(foe.position.y+randf_range(100.,500.),g.terrain.ground(at.x,at.z)+800.,5000.)
	j.position=at
	j.basis=Basis.looking_at(at.direction_to(foe.position))
	j.linear_velocity=-j.basis.z*cruise(j)*1.05
	j.aim=-j.basis.z
	j.speed=j.linear_velocity.length()
	j.reset_physics_interpolation()
func revive(t):
	t.show()
	tactics.reset(t)
	if t is RigidBody3D:
		t.remove_meta("struck")
		if t.get_meta("frame",t.frame_id)!=t.frame_id: g.refit(t,t.get_meta("frame"))
		var kit=t.stores.clean(t.frame,t.get_meta("kit",t.stores.kit))
		if kit!=t.stores.kit:
			t.stores.fit(t.frame,t.hull,kit)
			t.skin.hang()
		var rolling=t==g.player and g.from_runway and not g.net.started
		t.position=g.terrain.runway_start()+Vector3.UP*-t.frame.wheels[1].y if rolling else t.get_meta("home")
		t.rotation=Vector3.ZERO
		t.linear_velocity=Vector3.ZERO if rolling else Vector3.FORWARD*cruise(t)
		t.angular_velocity=Vector3.ZERO
		t.speed=t.linear_velocity.length()
		t.hull.reset()
		t.stores.refill()
		t.gear=rolling
		t.gear_out=1. if rolling else 0.
		t.brake=false
		t.heat=0.
		t.cooked=false
		t.clear_impact()
		t.freeze=false
		t.collision_layer=1
		t.collision_mask=1
		t.hp=100.
		t.aim=Vector3.FORWARD
		t.assist=Vector3.ONE
		t.manual=Vector3.ZERO
		t.spool=0. if rolling else -1.
		t.set_meta("next",g.scenario+5.)
		t.set_meta("fresh",g.scenario+4.)
		t.reset_physics_interpolation()
		if t==g.player:
			g.pilot.spawn_reset(t)
			if rolling: g.pilot.dry=0.
			elif g.pilot.dry<.3: g.pilot.dry=.73
		if g.battle: g.battle.place(g,t)
	else: t.set_meta("hp",t.get_meta("full",100.))
	cooldown.erase(t)
func step_shot(s,dt):
	var b=s.node
	var a=b.position
	s.life+=dt
	var k=s.kind
	var m=s.m
	if k==0: s.v.y-=dt*Shot.FALL
	elif s.life<s.drop: s.v.y-=dt*(TUNE.bomb_gravity if m.burn<=0. else 9.81)
	else:
		if not b.has_meta("lit"):
			ignite(b,m)
			launch_sound(s.owner,a,false,m)
			s.v=s.v.lerp(-b.basis.z*s.v.length(),.8) # Motor lit: from here it goes where it points
		var age=s.life-s.drop
		var v=s.v.length()
		# Motor, then coast and slow down.
		v=minf(v+m.acceleration*dt,m.top_speed) if age<m.burn else maxf(v-v*m.drag*dt,230.)
		var goal=seekers.guide(s,dt) if m.seeks() else null
		if goal!=null:
			var want=a.direction_to(goal)
			var dir=s.v.normalized()
			var angle=dir.angle_to(want)
			# Fins need speed. A late hard turn across the missile's path can beat it.
			var turn=m.turn*smoothstep(180.,480.,v)*dt
			s.v=dir.slerp(want,minf(1.,turn/maxf(angle,.0001)))*v if angle<3. else s.v.normalized()*v
		else:
			s.v=s.v.normalized()*v
			if not m.seeks(): s.v.y-=dt*6.
	b.position+=s.v*dt
	if k==0: point(b,s.v)
	else: swing(b,s.v,dt,s.life<s.drop and m.burn>0.)
	if k!=0 and s.life>s.trail and s.life>=s.drop:
		s.trail=s.life+.03
		smoke_line(a,s.v,m,s.life-s.drop)
	var hit=b.position.y<=g.terrain.ground(b.position.x,b.position.z)
	var ground=hit
	var victim=null
	var part=-1
	for t in g.actors+sites+props:
		if t==s.owner or not t.visible or not hostile(s.owner,t): continue
		if a.distance_squared_to(t.position)>360000.: continue
		if t is RigidBody3D:
			var inv=t.transform.affine_inverse()
			var from=inv*(a+t.linear_velocity*dt)
			var to=inv*b.position
			if Geometry3D.get_closest_point_to_segment(Vector3.ZERO,from,to).length()>(26. if k==0 else 34.): continue
			part=Shot.strike(t.frame.boxes,from,to,2.6 if k==0 else (12. if m.seeks() else 4.5))
			if part<0: continue
			b.position=t.to_global(Geometry3D.get_closest_point_to_segment(t.frame.boxes[part].get_center(),from,to))
		elif Geometry3D.get_closest_point_to_segment(t.position,a,b.position).distance_to(t.position)>=t.get_meta("radius",33.): continue
		hit=true
		victim=t
		break
	if hit:
		var u=victim.linear_velocity if victim is RigidBody3D else Vector3.ZERO
		if k==0: strike_mark(b.position,u,s.gun,victim!=null)
		else:
			var big=s.m.blast>100.
			fx.explode(b.position,20. if big else 9.,u*.7)
			g.audio.at("ground" if ground or big else "burst",b.position)
		var name=s.m.title if s.m else s.gun.title
		if victim is RigidBody3D: victim.set_meta("struck",name)
		if k!=0 and s.m.blast>0.:
			for t in g.actors:
				if t!=victim and t.position.distance_to(b.position)<s.m.blast: t.set_meta("struck",name)
			for t in sites+g.actors+props:
				var far=t.position.distance_to(b.position)
				if far<s.m.blast and t!=victim and t!=s.owner: damage(t,s.m.damage*(1. if s.m.blast>100. else 1.-far/s.m.blast),s.owner)
		if victim:
			var force=s.m.damage if s.m else s.gun.damage*TUNE.gun_damage*lerpf(1.,s.gun.far_damage,clampf(s.life/s.gun.life,0.,1.))
			damage(victim,force*(1.25 if k!=0 and part==Hull.FUSELAGE else 1.),s.owner,part if victim is RigidBody3D else -1)
			# A warhead also peppers the fuselage.
			if k in [1,2] and victim is RigidBody3D and part!=Hull.FUSELAGE: damage(victim,force*.9,s.owner,Hull.FUSELAGE)
	if hit or s.life>s.end:
		b.queue_free()
		shots.erase(s)
# What a bullet or shell leaves behind. Bullets spark, cannon shells burst.
func strike_mark(at,u,gun,struck):
	var wet=at.y<=1.
	if gun.kind==1:
		if wet and not struck: return
		fx.shell(at,u,gun.size)
		g.audio.at("shell",at)
		if struck: g.audio.at("hit",at)
		else: fx.dust(at,1.6*gun.size)
	elif struck:
		fx.hit(at,u)
		g.audio.at("hit",at)
	elif not wet: fx.dust(at,1.6)
# A weapon turns smoothly from the way it hung to the way it flies.
func swing(b,v,dt,falling=false):
	if falling or v.length_squared()<1.: return
	var want=Basis.looking_at(v,Vector3.UP if absf(v.normalized().y)<.99 else Vector3.RIGHT)
	b.basis=b.basis.orthonormalized().slerp(want,1.-exp(-dt*12.))
func smoke_line(at,v,m,age):
	if m.burn<=0. or (m.smoke<1. and age>m.burn*1.2): return
	fx.puff(0,at,v*.03,2.6*m.smoke,1.1*m.smoke,5.5*m.smoke,Color(.82,.81,.78,.62))
	if age<m.burn: fx.puff(1,at,v*.6,.14,2.4,1.2,Color(1.,.72,.4))
# Fire, leaks, ground contact and slow repairs. Host only, once per tick.
func condition(j,dt):
	var h=j.hull
	if h.fire():
		h.burn+=dt*(-2.6 if j.speed>262.*minf(1.,j.pace) else 1.)
		j.hp-=dt*3.4/j.frame.armor
		h.part[Hull.ENGINE]=maxf(.07,h.part[Hull.ENGINE]-dt*.028)
		if h.burn<-1. or h.burn>16.:
			h.flags&=~Hull.FIRE
			h.burn=0.
	if h.leaking(): h.fuel=maxf(0.,h.fuel-dt/80.)
	if h.crippled():
		h.doomed+=dt
		if h.doomed>7.: j.hp=0.
	var slow=j.speed<4. and j.grounded>=2
	if slow and g.terrain.on_runway(j.position):
		# Ground crew: repair and rearm while parked on the runway.
		j.hp=minf(100.,j.hp+dt*22.)
		for i in 8: h.part[i]=minf(1.,h.part[i]+dt*.24)
		h.fuel=minf(1.,h.fuel+dt*.3)
		if not j.frame.propeller: j.heat=maxf(0.,j.heat-dt*.12) # Refuelling
		if j.hp>=99. and h.flags&~1:
			h.flags=0
			h.burn=0.
			h.doomed=0.
		if j.hp>=100. and not j.stores.full():
			j.stores.refill()
			if j==g.player: say("REARMED   /   REPAIRED")
		j.set_meta("serviced",true)
	else: j.set_meta("serviced",false)
	if j.touchdown>7.5:
		h.flags|=Hull.GEAR
		j.hp-=(j.touchdown-6.)*7.
		fx.dust(j.position+Vector3.DOWN*2.,6.)
		if j==g.player: g.pilot.kick(.8)
	elif j.touchdown>1.2 and j.grounded: fx.dust(j.position+Vector3.DOWN*2.,2.5)
	j.touchdown=0.
	var ready=Engine.get_physics_frames()>=j.contact_resume_frame
	if ready and j.get_contact_count()>0:
		if j.scrape>10. or j.basis.y.y<-.2: j.hp=0.
		else:
			j.hp-=dt*(3.+j.speed*.09)+j.scrape*.8
			if j.speed>15.: fx.sparks(j.position+Vector3.DOWN*1.4,j.linear_velocity,2,14.)
	j.scrape=0.
	var ground=g.terrain.ground(j.position.x,j.position.z)
	if j.position.y<ground-1. or maxf(absf(j.position.x),absf(j.position.z))>g.terrain.EDGE: j.hp=0.
	if j.hp<=0.: damage(j,1.,null)
func tick(dt):
	if ended: return
	var p=g.player
	delay=maxf(0.,delay-dt)
	notice_left-=dt
	for t in cooldown.keys():
		cooldown[t]-=dt
		if cooldown[t]<=0.:
			revive(t)
			arrive(t)
	keep_target()
	vis=g.weather.bank(p.position,g.scenario)
	if weapon in [1,2] and p.visible and seeker_reason()=="":
		lock=minf(lock+dt,lock_time(p,weapon))
	else: lock=0.
	tactics.locks.clear()
	if p.visible and selected and lock>.15: tactics.locks[selected]=weapon
	for d in g.net.slots.values():
		if d.jet.visible and d.lock>.15 and d.target>=0 and d.target<g.actors.size(): tactics.locks[g.actors[d.target]]=d.weapon
	for j in g.actors:
		if not j.visible: continue
		glow(j)
		munitions(j,dt)
		g.weather.shove(j,g.scenario)
		condition(j,dt)
		if j.visible and j.get_meta("ai",false) and active_ai: tactics.step(self,j,dt)
	tactics.ground(self,dt)
	targeted=tactics.locks.has(p)
	enemy_lock=tactics.locks.get(p,0)
	for s in shots.duplicate(): step_shot(s,dt)
	alarm(seekers.threat(p,shots) if p.visible else null)
	update_alerts(dt)
	if g.battle: g.battle.judge(g)
	if not g.free_flight and g.scenario>=g.duration: ended=true
func glow(j):
	if not j.has_meta("burn"): return
	var size=randf_range(1.5,1.8) if j.boost else .8
	for b in j.get_meta("burn"):
		b.visible=j.hull.power()>0.
		b.scale=Vector3.ONE*size
# What the missile warning says, from the most urgent missile. Guests call it with their copies.
func alarm(t):
	threat=t
	danger=t!=null
	missile_type=t.kind if t else 0
# Doors, reloads and weapons waiting for the doors. Host only.
func munitions(j,dt):
	var kit=j.stores
	kit.doors(dt)
	kit.tick(dt,g.rearm)
	if kit.release and kit.bay>=1.:
		let_go(j,kit.release[0],kit.release[1] if is_instance_valid(kit.release[1]) else null)
		kit.release=null
