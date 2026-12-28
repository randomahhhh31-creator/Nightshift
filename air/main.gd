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
var screen
var cam=Camera3D.new()
var hud=preload("res://ui/hud.gd").new()
var panel=preload("res://ui/panel.gd").new()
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
var safe=false
var evasive=false
var density=1.
var clouds=2 # Weather LEVELS index
var level=2
var crt=.35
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
	display.size=Vector2(1280,720)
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
	if not pilot.touch and not smoke: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if not smoke and DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--flight"):
		toggle()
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
	else: j.fit(actors.size()%Jet.FRAMES.size())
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
	if j.has_meta("burn"):
		j.get_meta("burn").free()
		arena.decorate(j)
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
	if panel.visible:
		panel.refresh()
		panel.sc.scroll_vertical=0
func _input(e):
	var esc=e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE
	if panel.visible and pilot.controls.pending!="":
		panel.capture(e,esc)
		get_viewport().set_input_as_handled()
		return
	if esc or (panel.visible and not e is InputEventMouseButton and not get_viewport().gui_get_focus_owner() is LineEdit and pilot.controls.action_for(pilot.controls.detect(e))=="menu"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	var was_open=panel.visible
	pilot.event(self,e)
	if panel.visible!=was_open: get_viewport().set_input_as_handled()
func reset():
	if net.started: return
	arena.revive(player)
func solo(empty):
	free_flight=empty
	restart()
	if panel.visible: toggle()
func apply_rules():
	for t in actors:
		if not t.get_meta("ai",false): continue
		var off=free_flight or (net.started and net.server and not host_ai)
		t.set_meta("parked",off)
		if off:
			arena.cooldown.erase(t)
			t.hide()
			t.freeze=true
			t.collision_layer=0
			t.collision_mask=0
	if free_flight or (net.started and net.server and not host_sams):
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
func choose_airframe(id):
	airframe=id
	player.set_meta("frame",id)
	if net.started and not net.server: pilots.send(1,37,[id])
	elif not net.started or net.waiting: arena.revive(player)
func _process(dt):
	pilot.camera(self,dt)
	weather.update(self)
	if sun.shadow_enabled!=shadows: sun.shadow_enabled=shadows
	if env.glow_enabled!=bloom: env.glow_enabled=bloom
	terrain.ambient(arena.fx,cam.global_position,dt)
	for j in actors: j.skin.mat.set_shader_parameter("snap_enabled",snap)
	audio.tick(player)
	screen.material.set_shader_parameter("strength",crt)
	view.size=Vector2i(1280*scale3d,720*scale3d)
	if Engine.get_process_frames()%45==0: terrain.quality(distance,detail)
	hud.queue_redraw()
	if smoke and Engine.get_process_frames()==100:
		if DisplayServer.get_name()!="headless": get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://flight.jpg"))
		print("AIR SMOKE ",player.speed," ",player.position," FPS ",Engine.get_frames_per_second())
		for p in audio.get_children(): p.stop()
		await get_tree().create_timer(.1).timeout
		get_tree().quit()
