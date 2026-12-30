extends Node3D
const Jet=preload("res://flight/jet.gd")
var weather=preload("res://world/weather.gd").new()
var terrain=preload("res://world/range.gd").new()
var net=preload("res://network/p2p_session.gd").new()
var arena=preload("res://combat/arena.gd").new()
var audio=preload("res://combat/radio.gd").new()
var player
var pilots=preload("res://network/pilots.gd").new()
var pilot=preload("res://flight/pilot.gd").new()
var view=SubViewport.new()
var layout=preload("res://ui/layout.gd").new() # Window size and where things go on the screen
var screen
var cam=Camera3D.new()
var hud=preload("res://ui/hud.gd").new()
var panel=preload("res://ui/panel.gd").new()
var comms=preload("res://ui/comms.gd").new() # Chat and invites over the flight picture
var debug=false
var minds=false # AI decision overlay
var tactics_tags=true # AI state above its marker
var marker_names=1 # Names beside the aiming marks: off, first 45 seconds, always
var actors=[]
var scenario=0.
var duration=300.
var free_flight=false
var host_ai=false
var host_sams=false
var sams=true
var respawns=true
var rearm=true # Slow reloads in flight
var battle=null # Set while a custom battle runs, see combat/battle.gd
var plan=preload("res://combat/battle.gd").new() # What the custom battle page is set to
var kits={} # The chosen kit of each aircraft
var safe=false
var evasive=false
var density=1.
var clouds=2 # Weather LEVELS index
var level=2
var crt=preload("res://tuning/hud.tres").screen_tube_effect
var shadows=true
var bloom=true
var sun=DirectionalLight3D.new()
var env=Environment.new()
var distance=16000.
var particles=1.
var retro=1.
var airframe=0
var from_runway=false
var snap=false
var detail=true
var scale3d=.75
var smoke="--smoke" in OS.get_cmdline_user_args()
func _ready():
	if preload("res://p2p/check.gd").wanted(): add_child(preload("res://p2p/check.gd").new())
	layout.prepare(self)
	add_child(terrain)
	view.world_3d=get_world_3d()
	view.audio_listener_enable_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(view)
	view.add_child(cam)
	# Placed every drawn frame from the smoothed aircraft. Smoothing it again left it far behind at low frame rates.
	cam.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	var display=TextureRect.new()
	display.texture=view.get_texture()
	display.size=layout.canvas
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	display.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	display.mouse_filter=Control.MOUSE_FILTER_IGNORE
	display.material=ShaderMaterial.new()
	display.material.shader=preload("res://ui/tube.gdshader")
	screen=display
	add_child(display)
	cam.far=48000.
	cam.near=.65
	cam.current=true
	cam.add_child(weather)
	weather.position.z=-2.
	player=spawn("RAVEN",Vector3(0,1480,6700))
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=420.
	sun.shadow_bias=.06
	sun.shadow_normal_bias=1.5
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment=env
	add_child(sun)
	weather.sun=sun
	weather.env=env
	apply_level(1 if OS.has_feature("mobile") else 2)
	var layer=CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.game=self
	layer.add_child(panel)
	audio.g=self
	add_child(audio)
	add_child(arena)
	arena.attach(self)
	add_child(pilots)
	pilots.setup(self)
	panel.setup(self)
	layer.add_child(comms)
	comms.setup(self)
	if not pilot.touch and not smoke: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if not smoke and DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--flight"):
		toggle()
# The 3D picture follows the window. Whole small pixels stay hard, the way the retro look wants
# them. A picture close to the window's own size is smoothed, or the pixels would come out uneven.
func fit_view():
	layout.measure(self)
	view.size=layout.drawn(scale3d)
	screen.size=layout.canvas
	var ratio=layout.pixels.y/view.size.y
	screen.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST if ratio>=1.9 or absf(ratio-1.)<.01 else CanvasItem.TEXTURE_FILTER_LINEAR
	# Tube lines are a whole number of pixels thick, or they would crawl.
	screen.material.set_shader_parameter("lines",layout.pixels.y/maxf(2.,roundf(layout.pixels.y/360.)))
	panel.position=layout.off(.5,.5)+Vector2(69,41)
func full_screen():
	if not layout.ours(): return
	layout.mode=0 if layout.mode else 1
	layout.apply(get_window())
	panel.keep_window()
	if panel.visible: panel.refresh()
# One switch for all display costs. Cloud shapes, haze distance and fog are the same at every level,
# so no setting lets a pilot see further than another.
const GRAPHICS=["LOW","MEDIUM","HIGH","ULTRA"]
func apply_level(i):
	level=clampi(i,0,3)
	clouds=[0,0,2,3][level] if OS.has_feature("mobile") else level
	scale3d=[.5,.65,.75,1.][level]
	particles=[.4,.7,1.,1.][level]
	detail=level>0
	shadows=level>1
	bloom=level>1
func spawn(tag,pos):
	var j=Jet.new()
	j.callsign=tag
	j.position=pos
	j.linear_velocity=Vector3.FORWARD*205.
	j.terrain=terrain
	if actors.is_empty(): j.fit(airframe)
	else:
		j.fit(actors.size()%3) # The classic lineup. Custom battles choose for themselves.
	dress(j)
	add_child(j)
	actors.append(j)
	return j
func dress(j):
	if j.skin: j.skin.free()
	j.skin=preload("res://flight/skin.gd").new()
	j.add_child(j.skin)
	j.skin.arena=arena
	j.skin.dress(j)
# Change the aircraft type in place. Used on respawn and by replicated state.
func refit(j,id):
	j.fit(id)
	dress(j)
	if arena.g: arena.decorate(j)
func toggle():
	if pilot.edit: pilot.edit=false
	else: panel.visible=not panel.visible
	pilot.fingers.clear()
	pilot.pending_drag.clear()
	pilot.stick=Vector2.ZERO
	pilot.controls.pending=""
	pilot.controls.wheel.clear()
	pilot.last_look_press=-1
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if panel.visible or pilot.touch else Input.MOUSE_MODE_CAPTURED
	pilot.mouse_from=Time.get_ticks_msec()+60
	if panel.visible:
		panel.refresh()
		panel.sc.scroll_vertical=0
func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_IN and pilot: pilot.mouse_from=Time.get_ticks_msec()+60
func _input(e):
	var esc=e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE
	if panel.visible and pilot.controls.pending!="":
		panel.capture(e,esc)
		get_viewport().set_input_as_handled()
		return
	if comms.typing():
		if esc:
			comms.stop()
			get_viewport().set_input_as_handled()
			return
		if e is InputEventKey: return # It goes to the line being written
	if esc or (panel.visible and not e is InputEventMouseButton and not get_viewport().gui_get_focus_owner() is LineEdit and pilot.controls.action_for(pilot.controls.detect(e))=="menu"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and not get_viewport().gui_get_focus_owner() is LineEdit and pilot.controls.action_for(pilot.controls.detect(e))=="full_screen":
		full_screen()
		get_viewport().set_input_as_handled()
		return
	var was_open=panel.visible
	pilot.event(self,e)
	if panel.visible!=was_open or (comms.typing() and e is InputEventKey): get_viewport().set_input_as_handled()
func reset():
	if net.started: return
	arena.revive(player)
func solo(empty):
	end_battle()
	free_flight=empty
	restart()
	if panel.visible: toggle()
# Back to the normal rules, with the usual single opponent.
func end_battle():
	if not battle: return
	battle=null
	respawns=true
	rearm=true
	duration=300.
	arena.selected=null
	for s in arena.shots: s.node.queue_free()
	arena.shots.clear()
	arena.tactics.locks.clear()
	arena.tactics.tracking.clear()
	while actors.size()>2:
		var j=actors.pop_back()
		arena.cooldown.erase(j)
		j.queue_free()
	for j in actors:
		j.team=-1
		j.remove_meta("spare")
		if j.has_meta("skill"): j.remove_meta("skill")
	player.set_meta("kit",kit_of(airframe))
func kit_of(id): return Jet.Stores.clean(Jet.FRAMES[id],kits.get(id,0))
func apply_rules():
	for t in actors:
		if not t.get_meta("ai",false): continue
		var off=free_flight or t.get_meta("spare",false) or (net.started and net.server and not host_ai)
		t.set_meta("parked",off)
		if off:
			arena.cooldown.erase(t)
			t.hide()
			t.freeze=true
			t.collision_layer=0
			t.collision_mask=0
	if free_flight or (battle and not battle.sams) or (net.started and net.server and not host_sams):
		for site in arena.sites:
			arena.cooldown.erase(site)
			site.hide()
			site.set_meta("hp",0.)
	for t in arena.props:
		t.visible=not net.started
		arena.cooldown.erase(t)
	arena.selected=null
	arena.cycle()
	arena.danger=false
	arena.targeted=false
	arena.alerts.clear()
	arena.tactics.locks.clear()
func restart():
	if net.started and not net.server and net.joined: return
	scenario=0.
	arena.ended=false
	if battle: battle.won=0
	for s in arena.shots: s.node.queue_free()
	arena.shots.clear()
	for t in actors+arena.sites+arena.props:
		arena.revive(t)
		if t in actors:
			t.kills=0
			t.deaths=0
		t.set_meta("next",3.)
	apply_rules()
	for t in actors: arena.arrive(t)
func action(what):
	if panel.visible or pilot.edit or net.waiting: return
	if net.started and not net.server: net.request(what)
	else: arena.handle(what)
func _physics_process(dt):
	if net.started:
		if not net.waiting and not panel.visible and not arena.ended: pilot.tick(self,dt)
		net.tick(dt)
		if net.server and not net.waiting and not arena.ended:
			scenario+=dt
			arena.tick(dt)
		return
	for j in actors:
		var pause=panel.visible or pilot.edit or arena.ended
		if pause and not j.freeze:
			j.set_meta("momentum",[j.linear_velocity,j.angular_velocity])
			j.freeze=true
		elif not pause and j.visible and j.freeze and j.has_meta("momentum"):
			j.freeze=false
			j.linear_velocity=j.get_meta("momentum")[0]
			j.angular_velocity=j.get_meta("momentum")[1]
			j.remove_meta("momentum")
	if panel.visible or pilot.edit or arena.ended: return
	pilot.tick(self,dt)
	scenario+=dt
	arena.tick(dt)
func _exit_tree():
	if pilots.friends.feed: pilots.friends.feed.socket.close()
	if net.room: net.room.close()
	if net.relay: net.relay.close()
	if net.lan: net.lan.close()
func choose_airframe(id,kit=-1):
	airframe=id
	if kit>=0: kits[id]=Jet.Stores.clean(Jet.FRAMES[id],kit)
	kit=kit_of(id)
	if battle:
		battle.frame=id
		battle.kit=kit
		kit=battle.fitting(Jet.FRAMES[id],kit)
	player.set_meta("frame",id)
	player.set_meta("kit",kit)
	if net.started and not net.server: pilots.send(1,37,[id,kit])
	elif not net.started or net.waiting: arena.revive(player)
# Quick changes without the menu. Solo only.
func swap(step,mix):
	if net.started or free_flight and pilot.edit: return
	var id=posmod(airframe+step,Jet.FRAMES.size())
	var kit=kit_of(id)
	if mix: kit=(kit&~7)|((kit&7)+1)%Jet.Stores.MIXES.size()
	choose_airframe(id,kit)
	arena.say(Jet.FRAMES[id].title+"   /   "+Jet.Stores.MIXES[kit&7])
func _process(dt):
	pilot.camera(self,dt)
	weather.update(self)
	if sun.shadow_enabled!=shadows: sun.shadow_enabled=shadows
	if env.glow_enabled!=bloom: env.glow_enabled=bloom
	terrain.ambient(arena.fx,cam.global_position,dt)
	for j in actors: j.skin.mat.set_shader_parameter("snap_enabled",snap)
	audio.tick(player)
	screen.material.set_shader_parameter("strength",crt)
	fit_view()
	if Engine.get_process_frames()%45==0: terrain.quality(distance,detail)
	hud.queue_redraw()
	if smoke and Engine.get_process_frames()==100:
		if DisplayServer.get_name()!="headless": get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://flight.jpg"))
		print("AIR SMOKE ",player.speed," ",player.position," FPS ",Engine.get_frames_per_second())
		for p in audio.get_children(): p.stop()
		await get_tree().create_timer(.1).timeout
		get_tree().quit()
