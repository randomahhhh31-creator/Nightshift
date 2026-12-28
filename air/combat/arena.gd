extends Node3D
const LABEL=["CANNON","HEAT","RADAR","BOMB"]
# Arcade values indexed by weapon. All distances in game metres.
const AMMO=[640,8,6,8]
const DELAY=[.062,.68,1.,.4]
const HIT=[18.,115.,105.,180.]
const REACH=[2300.,4500.,8200.,3600.]
const LOCK=[0.,.66,1.25,0.]
var g
var ammo=AMMO.duplicate()
var weapon=0
var selected
var lock=0.
var delay=0.
var shots=[]
var sites=[]
var cooldown={}
var decoys=[10,10]
var signal_time=[0.,0.]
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
	wreck.begin(self,j.basis,velocity)
	burst(pos,32,orange)
	if not g.net.server and g.net.started: g.audio.play_fx("blast")
	return wreck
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
		smoke_wait=.14
		for j in g.actors:
			if not j.visible or j.hp>=65.: continue
			var puff=sprite(self,j.position+j.basis.z*7.,6.,Color("756353"),SMOKE)
			var tw=puff.create_tween().set_parallel()
			tw.tween_property(puff,"modulate:a",0.,1.7)
			tw.tween_property(puff,"scale",Vector3.ONE*2.5,1.7)
			tw.chain().tween_callback(puff.queue_free)
func update_alerts(dt):
	cues(dt)
	var p=g.player
	var list=[]
	if p.visible:
		if danger: list.append("RADAR   /   C  CHAFF" if missile_type==2 else "HEAT   /   F  FLARE")
		if targeted: list.append("RADAR TRACK" if enemy_lock==2 else "HEAT TRACK")
		if p.position.y-g.terrain.ground(p.position.x,p.position.z)<210.: list.append("LOW ALTITUDE")
		if p.hp<65: list.append("ENGINE + CONTROL DAMAGE")
		if ammo[weapon]<=maxi(1,AMMO[weapon]/8): list.append("LOW AMMO")
		if p.stalled: list.push_front("STALL    /    UNLOAD")
		elif p.buffet: list.push_front("HIGH AOA    /    EASE OFF")
		elif p.speed>1. and p.speed<85.: list.append("LOW ENERGY")
		elif absf(p.gs)>8.5: list.append("G LIMIT")
	warn_after-=dt
	if list and (not alerts or list[0]!=alerts[0] or warn_after<=0.):
		g.audio.play_fx(("incoming_radar" if (missile_type if danger else enemy_lock)==2 else "incoming_heat") if (danger or targeted) and not p.stalled else "warning")
		warnings+=1
		warn_after=(.8 if p.stalled else (1.3 if danger or p.buffet else 4.))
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
var vis=0.
var ended=false
var notice=""
var notice_left=0.
var warnings=0.
var white=Color("f8edce")
var orange=Color("ff7026")
const FIRE=preload("res://assets/fire_01.png")
const GLOW=preload("res://assets/flare_01.png")
const SMOKE=preload("res://assets/smoke_02.png")
const TRACE=preload("res://assets/trace_01.png")
var active_ai=true
var sam_interval=13.
var shot_count=0
func attach(game):
	g=game
	g.player.set_meta("home",g.player.position)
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
	for j in g.actors: decorate(j)
	cycle()
func bot():
	if g.actors.size()>=12: return
	var i=g.actors.size()
	var j=g.spawn("VIPER "+str(i),Vector3(48+(i-1)*320,1490,5840-i*230))
	j.set_meta("home",j.position)
	j.set_meta("ai",true)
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
func decorate(j):
	j.set_meta("burn",sprite(j,Vector3(0,-.05,7.),2.3,orange,GLOW))
func targets():
	var all=[]
	for t in g.actors+sites:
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
	ammo=AMMO.duplicate()
	decoys=[10,10]
func say(s):
	notice=s
	notice_left=2.
func handle(what):
	if ended or not g.player.visible: return
	match what:
		"weapon":
			weapon=(weapon+1)%4
			if weapon in [1,2] and not selected is RigidBody3D: cycle()
			lock=0.
			g.audio.play_fx("switch")
		"target":
			cycle()
			g.audio.play_fx("switch")
		"flare","chaff":
			var i=0 if what=="flare" else 1
			if decoys[i]<=0 or signal_time[i]>1.4: return
			decoys[i]-=1
			signal_time[i]=2.
			burst(g.player.position+g.player.basis.z*8,6,orange if i==0 else white)
			g.audio.play_fx("launch")
		"fire":
			if weapon in [1,2] and seeker_reason()!="": return
			if delay>0. or ammo[weapon]<=0 or lock<LOCK[weapon]: return
			var p=g.player
			var dir=-p.basis.z
			if weapon==0 and is_instance_valid(selected):
				var lead=lead_point()
				if dir.dot(p.position.direction_to(lead))>.998: dir=p.position.direction_to(lead)
			launch(p,weapon,selected,dir)
			delay=DELAY[weapon]
			ammo[weapon]-=1
			if weapon in [1,2]: say(LABEL[weapon]+"   /   LAUNCHED")
			if weapon!=0: lock=0.
func lead_point():
	var pt=selected.position
	if selected is RigidBody3D: pt+=selected.linear_velocity*pt.distance_to(g.player.position)/1060.
	return pt
func launch(owner,kind,target,dir):
	var b=sprite(self,owner.position+dir*10.,3. if kind==0 else 5.,white if kind==0 else orange,TRACE if kind==0 else GLOW)
	var v=dir*(1060. if kind==0 else 595.)
	if kind==3: v=owner.linear_velocity+Vector3.DOWN*15.
	if owner in sites:
		b.position.y+=35.
		v=owner.position.direction_to(target.position)*385.
	shots.append({"id":shot_count,"node":b,"owner":owner,"target":target,"v":v,"kind":kind,"life":0.,"trail":0.})
	shot_count+=1
	if owner==g.player: g.audio.play_fx("gun" if kind==0 else "launch")
func burst(p,r,col):
	for i in range(1+int(7*g.particles)):
		var b=sprite(self,p,r*1.6,col if i%2==0 else Color("938e88"),FIRE if i%2==0 else SMOKE)
		var tw=create_tween().set_parallel()
		tw.tween_property(b,"position",p+Vector3(randf_range(-1,1),randf_range(-.2,1.5),randf_range(-1,1))*r*2.,.54)
		tw.tween_property(b,"scale",Vector3.ONE*1.6,.61)
		tw.tween_property(b,"modulate:a",0.,.61)
		tw.chain().tween_callback(b.queue_free)
func damage(t,amount,source):
	if not t.visible or (t==g.player and g.safe): return
	if t is RigidBody3D:
		t.hp-=amount
		if t.hp>0.: return
		breakup(t,t.position,t.linear_velocity)
		t.deaths+=1
		t.freeze=true
		t.collision_layer=0
		t.collision_mask=0
	else:
		t.set_meta("hp",t.get_meta("hp")-amount)
		if t.get_meta("hp")>0.: return
	if source is RigidBody3D and source!=t: source.kills+=1
	say(tag(t)+"   /   DOWN")
	g.audio.play_fx("blast")
	if t==g.player and g.pilot.shake and not Input.get_connected_joypads().is_empty(): Input.start_joy_vibration(Input.get_connected_joypads()[0],.6,.9,.3)
	if not t is RigidBody3D: burst(t.position,36,orange)
	t.hide()
	cooldown[t]=4. if t is RigidBody3D else 14.
func revive(t):
	t.show()
	tactics.reset(t)
	if t is RigidBody3D:
		t.position=t.get_meta("home")
		t.rotation=Vector3.ZERO
		t.linear_velocity=Vector3.FORWARD*205.
		t.angular_velocity=Vector3.ZERO
		t.clear_impact()
		t.freeze=false
		t.collision_layer=1
		t.collision_mask=1
		t.hp=100.
		t.aim=Vector3.FORWARD
		t.assist=Vector3.ONE
		t.manual=Vector3.ZERO
		t.spool=-1.
		t.set_meta("next",g.scenario+5.)
		t.reset_physics_interpolation()
		if t==g.player:
			g.pilot.spawn_reset(t)
			refill()
	else: t.set_meta("hp",100.)
	cooldown.erase(t)
func step_shot(s,dt):
	var b=s.node
	var a=b.position
	s.life+=dt
	var k=s.kind
	if k in [1,2] and is_instance_valid(s.target) and s.target.visible:
		if (s.target==g.player and signal_time[k-1]>0.) or s.target.get_meta("decoy"+str(k-1),-1.)>g.scenario:
			s.target=null
		else:
			if s.target==g.player:
				danger=true
				missile_type=k
			var v=s.v.length()
			var intercept=s.target.position+s.target.linear_velocity*minf(.8,a.distance_to(s.target.position)/v)
			s.v=s.v.normalized().lerp(a.direction_to(intercept),dt*(4.8 if k==1 else 3.6)).normalized()*v
	elif k==3: s.v.y-=dt*28.
	b.position+=s.v*dt
	if k!=0 and g.particles>0. and s.life>s.trail:
		s.trail=s.life+.044/maxf(.2,g.particles)
		var puff=sprite(self,a,6.,Color(.85,.86,.89,.68),SMOKE)
		var tw=create_tween().set_parallel()
		tw.tween_property(puff,"scale",Vector3.ONE*3.,1.2)
		tw.tween_property(puff,"modulate:a",0.,1.2)
		tw.chain().tween_callback(puff.queue_free)
	var hit=b.position.y<=g.terrain.ground(b.position.x,b.position.z)
	var victim=null
	for t in g.actors+sites:
		if t==s.owner or not t.visible: continue
		var near=Geometry3D.get_closest_point_to_segment(t.position,a,b.position)
		if near.distance_to(t.position)<(33. if t in sites else (13. if k==0 else 24.)):
			hit=true
			victim=t
			break
	if hit:
		if k==3:
			for t in sites+g.actors:
				if t.position.distance_to(b.position)<145.: damage(t,HIT[k],s.owner)
		elif victim: damage(victim,HIT[k],s.owner)
		burst(b.position,3 if k==0 else 17,orange)
	if hit or s.life>[2.3,10.,16.,24.][k]:
		b.queue_free()
		shots.erase(s)
func tick(dt):
	if ended: return
	var p=g.player
	delay=maxf(0.,delay-dt)
	notice_left-=dt
	for i in 2: signal_time[i]=maxf(0.,signal_time[i]-dt)
	for t in cooldown.keys():
		cooldown[t]-=dt
		if cooldown[t]<=0.: revive(t)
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
		var b=j.get_meta("burn")
		b.scale=Vector3.ONE*(randf_range(1.9,2.3) if j.boost else .95)
		b.position.z=7.35 if j.boost else 7.
		if (Engine.get_physics_frames()>=j.contact_resume_frame and j.get_contact_count()>0) or j.position.y<g.terrain.ground(j.position.x,j.position.z)-1. or maxf(absf(j.position.x),absf(j.position.z))>16000.:
			damage(j,110.,null)
		if j.visible and j.get_meta("ai",false) and active_ai: tactics.step(self,j,dt)
	tactics.ground(self,dt)
	targeted=tactics.locks.has(p)
	enemy_lock=tactics.locks.get(p,0)
	danger=false
	for s in shots.duplicate(): step_shot(s,dt)
	update_alerts(dt)
	if not g.free_flight and g.scenario>=g.duration: ended=true
