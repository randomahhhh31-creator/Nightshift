extends Node3D
const LABEL=["CANNON","HEAT","RADAR","BOMB"]
# Arcade values indexed by weapon. All distances in game metres. Ammunition is per airframe.
const DELAY=[.062,.68,1.,.4]
const HIT=[17.,92.,90.,180.]
const REACH=[2300.,4500.,8200.,3600.]
const LOCK=[0.,.66,1.25,0.]
const Shot=preload("res://combat/ballistics.gd")
const Hull=preload("res://flight/hull.gd")
const Seekers=preload("res://combat/seekers.gd")
const CREDIT=25. # Seconds an attacker keeps the kill after the last hit
var g
var fx=preload("res://combat/fx.gd").new()
var ammo=[640,8,6,8]
var weapon=0
var selected
var lock=0.
var delay=0.
var shots=[]
var sites=[]
var props=[] # Practice targets. Offline only, never sent over the network.
var cooldown={}
var decoys=[10,10]
var signal_time=[0.,0.] # Until the next flare and chaff may be dropped
var seekers=Seekers.new()
var danger=false
var tactics=preload("res://combat/tactics.gd").new()
var targeted=false
var enemy_lock=0
var alerts=[]
var warn_after=0.
var missile_type=0
var cue_key=""
var cue_wait=0.
var smoke_wait=0.
var marks=[] # Hit confirmations for the HUD: [time left, part, went down]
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
var sam_interval=13.
var shot_count=0
func loadout(j): return [j.frame.rounds,j.frame.heat,j.frame.radar,j.frame.bombs]
func seeker_reason():
	if not selected is RigidBody3D or not selected.visible: return "SELECT AIRCRAFT"
	var p=g.player
	if ammo[weapon]<=0: return "EMPTY"
	if p.position.distance_to(selected.position)>=REACH[weapon]: return "OUT OF RANGE"
	if (-p.basis.z).dot(p.position.direction_to(selected.position))<=.87: return "POINT NOSE AT TARGET"
	if weapon==1 and vis>=.7: return "CLOUD BLOCKS HEAT"
	return ""
func breakup(j,pos,velocity):
	var wreck=preload("res://combat/wreck.gd").new()
	add_child(wreck)
	wreck.position=pos
	wreck.begin(self,j,j.basis,velocity)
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
	var key=""
	if weapon in [1,2] and g.player.visible and seeker_reason()=="" and lock>.01:
		key=("heat" if weapon==1 else "radar")+("_ready" if lock>=LOCK[weapon]-.0001 else "_seek")
	cue_wait-=dt
	if key and (key!=cue_key or cue_wait<=0.):
		g.audio.play_fx(key)
		cue_wait=2.6 if key.ends_with("ready") else (.36 if weapon==1 else .55)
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
		fx.puff(0,j.to_global(frame.nozzles[0]),v*.35,2.8,2.2,9.,Color(.05,.045,.045,.95),2.)
	elif h.part[6]<.7 or j.hp<45.:
		var shade=lerpf(.1,.42,clampf(h.part[6],0.,1.))
		fx.puff(0,j.to_global(frame.nozzles[0]),v*.35,1.9,1.5,6.,Color(shade,shade,shade,.7),1.)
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
		if pull>0. and j.speed>95.:
			var strength=clampf(pull*.2,0.,.62)
			fx.puff(0,j.to_global(Vector3(side*(frame.span*.5-.1),0.,box.end.z-.8)),v*.12,.95,.35,1.5,Color(.93,.94,.95,strength))
			if pull>1.7: fx.puff(0,j.to_global(Vector3(side*frame.span*.24,.5,box.get_center().z)),v*.86,.16,2.4,4.2,Color(.95,.96,.97,strength*.45))
func key(what): return g.pilot.controls.pad_hint(what) if g.pilot.using_pad else g.pilot.controls.hint(what)
func update_alerts(dt):
	cues(dt)
	for i in 2: signal_time[i]=maxf(0.,signal_time[i]-dt)
	var p=g.player
	var list=[]
	if p.visible:
		var ground=p.position.y-g.terrain.ground(p.position.x,p.position.z)
		if danger: list.append("RADAR MISSILE   /   %s  CHAFF"%key("chaff") if missile_type==2 else "HEAT MISSILE   /   %s  FLARE%s"%[key("flare"),"   /   AB OFF" if p.boost else ""])
		if p.hull.fire(): list.append("FIRE   /   DIVE TO PUT IT OUT")
		if targeted: list.append("RADAR TRACK" if enemy_lock==2 else "HEAT TRACK")
		var landing=p.gear and p.speed<125.
		if not landing and not p.grounded:
			if p.linear_velocity.y<-12. and ground<-p.linear_velocity.y*4.2: list.push_front("PULL UP")
			elif ground<130.: list.append("LOW ALTITUDE")
		if p.hull.crippled(): list.append("AIRFRAME LOST")
		elif p.hull.part[6]<.4 or p.hull.fuel<.2: list.append("ENGINE FAILING")
		elif p.hp<45. or p.hull.part[1]<.4 or p.hull.part[2]<.4: list.append("HEAVY DAMAGE   /   LAND TO REPAIR")
		if ammo[weapon]<=maxi(1,loadout(p)[weapon]/8): list.append("LOW AMMO")
		if not p.grounded:
			if p.stalled: list.push_front("STALL    /    UNLOAD")
			elif p.buffet and not p.limiter: list.append("HIGH AOA    /    EASE OFF")
			elif p.speed>1. and p.speed<85. and not landing: list.append("LOW ENERGY")
			elif absf(p.gs)>p.tune.max_g*1.04: list.append("G LIMIT")
	warn_after-=dt
	if list and (not alerts or list[0]!=alerts[0] or warn_after<=0.):
		var urgent=danger or targeted
		var key="warning"
		if list[0]=="PULL UP": key="pull_up"
		elif urgent and not p.stalled: key="incoming_radar" if (missile_type if danger else enemy_lock)==2 else "incoming_heat"
		g.audio.play_fx(key)
		warnings+=1
		warn_after=(.8 if p.stalled or key=="pull_up" else (1.3 if danger else 4.))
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
		if offset.length()>9000. and t!=selected: continue
		var delta=Vector2(planar.dot(Vector2(-flat.y,flat.x)),-planar.dot(flat))
		var lit=t==selected and weapon in [1,2] and lock>=LOCK[weapon]
		items.append({"node":t,"dir":delta.limit_length(9000.)/9000.,"distance":offset.length(),"air":t is RigidBody3D,"locked":lit})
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
static var streak
static var streak_mat=[]
static func streak_mesh():
	if streak: return streak
	# Two crossed ribbons, bright at the head.
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [Vector3.RIGHT,Vector3.UP]:
		for v in [[-1,-1],[1,-1],[1,1],[-1,-1],[1,1],[-1,1]]:
			st.set_color(Color(1,1,1,1.) if v[1]<0 else Color(1,1,1,0.))
			st.add_vertex(side*v[0]*.17+Vector3.BACK*(v[1]+1.)*7.)
	streak=st.commit()
	for tint in [Color("fff0b8"),Color("ff8a4a")]:
		var mat=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo=true
		mat.albedo_color=tint*1.6
		mat.disable_fog=true
		mat.render_priority=100
		streak_mat.append(mat)
	return streak
# The visible round, missile or bomb. Used for real shots and for a guest's copies of them.
func bolt(at,v,kind,friendly=false):
	var b
	if kind==0:
		b=MeshInstance3D.new()
		b.mesh=streak_mesh()
		b.material_override=streak_mat[0 if friendly else 1]
		b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		b=Node3D.new()
		b.add_child(preload("res://assets/missile.glb").instantiate())
		if kind!=3: sprite(b,Vector3.BACK*2.,5.,orange,GLOW)
	b.position=at
	add_child(b)
	point(b,v)
	return b
func point(b,v):
	if v.length_squared()>1.: b.basis=Basis.looking_at(v,Vector3.UP if absf(v.normalized().y)<.99 else Vector3.RIGHT)
func decorate(j):
	j.set_meta("burn",sprite(j,j.frame.nozzles[0]+Vector3.BACK*.3,2.3,orange,GLOW))
func targets():
	var all=[]
	for t in g.actors+sites+(props if not g.net.started else []):
		if t!=g.player and t.visible: all.append(t)
	return all
func tag(t):
	return t.callsign if t is RigidBody3D else t.get_meta("callsign")
func cycle():
	var list=targets()
	if weapon in [1,2]: list=list.filter(func(t):return t is RigidBody3D)
	selected=list[(list.find(selected)+1)%list.size()] if list else null
	lock=0.
func refill():
	ammo=loadout(g.player)
	decoys=[10,10]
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
		"target":
			cycle()
			g.audio.play_fx("switch")
		"flare","chaff":
			var i=0 if what=="flare" else 1
			if decoys[i]<=0 or signal_time[i]>0.: return
			decoys[i]-=1
			signal_time[i]=Seekers.WAIT
			seekers.pop(g.player,i)
		"fire":
			if weapon in [1,2] and seeker_reason()!="": return
			if delay>0. or ammo[weapon]<=0 or lock<LOCK[weapon]: return
			var p=g.player
			launch(p,weapon,selected,Shot.assist(p,selected) if weapon==0 else -p.basis.z)
			delay=DELAY[weapon]
			ammo[weapon]-=1
			if weapon in [1,2]: say(LABEL[weapon]+"   /   LAUNCHED")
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
func muzzle(j,index): return j.position+j.basis*j.frame.guns[index%j.frame.guns.size()]
func launch(owner,kind,target,dir):
	var at=owner.position+dir*10.
	var v
	if kind==0:
		at=muzzle(owner,shot_count)
		v=owner.linear_velocity+Shot.scatter(dir,shot_count)*Shot.MUZZLE
		fx.puff(3,at,owner.linear_velocity,.05,2.6,1.6,Color(1.,.8,.45))
		g.audio.gun(owner)
	elif kind==3: v=owner.linear_velocity+Vector3.DOWN*15.
	else: v=dir*maxf(260.,(owner.linear_velocity.length() if owner is RigidBody3D else 0.)+70.)
	if owner in sites:
		at.y+=35.
		v=owner.position.direction_to(target.position)*385.
	shots.append({"id":shot_count,"node":bolt(at,v,kind,owner==g.player),"owner":owner,"target":target,"v":v,"kind":kind,"life":0.,"trail":0.,"lure":null,"mark":null,"fooled":0})
	shot_count+=1
	if kind!=0:
		if owner==g.player: g.audio.play_fx("launch")
		else: g.audio.at("launch",at)
func burst(p,r,_col): fx.explode(p,r*.5)
# Host only. Part picks one component. Without a part the whole structure takes the damage.
func damage(t,amount,source,part=-1):
	if not t.visible or (t==g.player and g.safe): return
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
	cooldown[t]=4. if t is RigidBody3D else 14.
func report(shooter,victim,part,big):
	if shooter==g.player: confirm(part,big)
	elif g.net.started: g.net.tell_hit(shooter,victim,part,big)
func confirm(part,big):
	marks.append([.4 if big else .22,part,big])
	if marks.size()>8: marks.pop_front()
	g.audio.play_fx("tick_big" if big else "tick")
	if big and part>0: say(Hull.NAMES[part]+"   /   GONE" if part<6 else Hull.NAMES[part]+"   /   HIT")
# An AI pilot enters the fight ahead of a player and facing them, never right in front of their guns.
func arrive(j):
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
	j.linear_velocity=-j.basis.z*215.
	j.aim=-j.basis.z
	j.speed=215.
	j.reset_physics_interpolation()
func revive(t):
	t.show()
	tactics.reset(t)
	if t is RigidBody3D:
		if t.get_meta("frame",t.frame_id)!=t.frame_id: g.refit(t,t.get_meta("frame"))
		var rolling=t==g.player and g.from_runway and not g.net.started
		t.position=g.terrain.runway_start()+Vector3.UP*-t.frame.wheels[1].y if rolling else t.get_meta("home")
		t.rotation=Vector3.ZERO
		t.linear_velocity=Vector3.ZERO if rolling else Vector3.FORWARD*205.
		t.angular_velocity=Vector3.ZERO
		t.speed=t.linear_velocity.length()
		t.hull.reset()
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
			refill()
	else: t.set_meta("hp",t.get_meta("full",100.))
	cooldown.erase(t)
func step_shot(s,dt):
	var b=s.node
	var a=b.position
	s.life+=dt
	var k=s.kind
	if k in [1,2]:
		var v=s.v.length()
		# Motor for two seconds, then coast and slow down.
		v=minf(v+430.*dt,760.) if s.life<2.1 else maxf(v-v*.075*dt,230.)
		var goal=seekers.guide(s,dt)
		if s.target==g.player:
			danger=true
			missile_type=k
		if goal!=null:
			var want=a.direction_to(goal)
			var dir=s.v.normalized()
			var angle=dir.angle_to(want)
			# Fins need speed. A late hard turn across the missile's path can beat it.
			var turn=(1.25 if k==1 else .95)*smoothstep(180.,480.,v)*dt
			s.v=dir.slerp(want,minf(1.,turn/maxf(angle,.0001)))*v if angle<3. else s.v.normalized()*v
		else: s.v=s.v.normalized()*v
	elif k==3: s.v.y-=dt*28.
	else: s.v.y-=dt*Shot.FALL
	b.position+=s.v*dt
	point(b,s.v)
	if k!=0 and s.life>s.trail:
		s.trail=s.life+.03
		smoke_line(a,s.v,k,s.life)
	var hit=b.position.y<=g.terrain.ground(b.position.x,b.position.z)
	var ground=hit
	var victim=null
	var part=-1
	for t in g.actors+sites+props:
		if t==s.owner or not t.visible: continue
		if a.distance_squared_to(t.position)>360000.: continue
		if t is RigidBody3D:
			var inv=t.transform.affine_inverse()
			var from=inv*(a+t.linear_velocity*dt)
			var to=inv*b.position
			if Geometry3D.get_closest_point_to_segment(Vector3.ZERO,from,to).length()>(26. if k==0 else 34.): continue
			part=Shot.strike(t.frame.boxes,from,to,2.6 if k==0 else 12.)
			if part<0: continue
			b.position=t.to_global(Geometry3D.get_closest_point_to_segment(t.frame.boxes[part].get_center(),from,to))
		elif Geometry3D.get_closest_point_to_segment(t.position,a,b.position).distance_to(t.position)>=t.get_meta("radius",33.): continue
		hit=true
		victim=t
		break
	if hit:
		var u=victim.linear_velocity if victim is RigidBody3D else Vector3.ZERO
		if k==0:
			if victim:
				fx.hit(b.position,u)
				g.audio.at("hit",b.position)
			elif ground and b.position.y>1.: fx.dust(b.position,2.)
		else:
			fx.explode(b.position,20. if k==3 else 9.,u*.7)
			g.audio.at("ground" if ground or k==3 else "burst",b.position)
		if k==3:
			for t in sites+g.actors+props:
				if t.position.distance_to(b.position)<145.: damage(t,HIT[k],s.owner)
		elif victim:
			damage(victim,HIT[k]*(1.25 if k!=0 and part==Hull.FUSELAGE else 1.)*(s.owner.frame.gun_damage if k==0 and s.owner is RigidBody3D else 1.),s.owner,part if victim is RigidBody3D else -1)
			# A warhead also peppers the fuselage.
			if k in [1,2] and victim is RigidBody3D and part!=Hull.FUSELAGE: damage(victim,HIT[k]*.9,s.owner,Hull.FUSELAGE)
	if hit or s.life>[Shot.LIFE,10.,16.,24.][k]:
		b.queue_free()
		shots.erase(s)
func smoke_line(at,v,kind,age):
	if kind==3: return
	fx.puff(0,at,v*.03,2.6,1.1,5.5,Color(.82,.81,.78,.62))
	if age<2.1: fx.puff(1,at,v*.6,.14,2.4,1.2,Color(1.,.72,.4))
# Fire, leaks, ground contact and slow repairs. Host only, once per tick.
func condition(j,dt):
	var h=j.hull
	if h.fire():
		h.burn+=dt*(-2.6 if j.speed>262. else 1.)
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
		if j.hp>=99. and h.flags&~1:
			h.flags=0
			h.burn=0.
			h.doomed=0.
		if j==g.player and j.hp>=100. and (ammo!=loadout(j) or decoys!=[10,10]):
			refill()
			say("REARMED   /   REPAIRED")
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
	if j.position.y<ground-1. or maxf(absf(j.position.x),absf(j.position.z))>16000.: j.hp=0.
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
	if not is_instance_valid(selected) or not selected.visible: cycle()
	vis=g.weather.bank(p.position,g.scenario)
	if weapon in [1,2] and p.visible and seeker_reason()=="":
		lock=minf(lock+dt,LOCK[weapon])
	else: lock=0.
	tactics.locks.clear()
	if p.visible and selected and lock>.15: tactics.locks[selected]=weapon
	for d in g.net.slots.values():
		if d.jet.visible and d.lock>.15 and d.target>=0 and d.target<g.actors.size(): tactics.locks[g.actors[d.target]]=d.weapon
	for j in g.actors:
		if not j.visible: continue
		glow(j)
		g.weather.shove(j,g.scenario)
		condition(j,dt)
		if j.visible and j.get_meta("ai",false) and active_ai: tactics.step(self,j,dt)
	tactics.ground(self,dt)
	targeted=tactics.locks.has(p)
	enemy_lock=tactics.locks.get(p,0)
	danger=false
	for s in shots.duplicate(): step_shot(s,dt)
	update_alerts(dt)
	if not g.free_flight and g.scenario>=g.duration: ended=true
func glow(j):
	var b=j.get_meta("burn",null)
	if not b: return
	b.visible=j.hull.power()>0.
	b.scale=Vector3.ONE*(randf_range(1.5,1.8) if j.boost else .8)
