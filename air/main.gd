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
var cam=Camera3D.new()
var hud=preload("res://ui/hud.gd").new()
var panel=preload("res://ui/panel.gd").new()
var debug=false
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
var clouds=1.
var distance=16000.
var particles=1.
var retro=1.
var alloy=ShaderMaterial.new()
var snap=false
var detail=true
var scale3d=.75
var smoke="--smoke" in OS.get_cmdline_user_args()
func _ready():
	if preload("res://p2p/check.gd").wanted(): add_child(preload("res://p2p/check.gd").new())
	add_child(terrain)
	view.world_3d=get_world_3d()
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(view)
	view.add_child(cam)
	var display=TextureRect.new()
	display.texture=view.get_texture()
	display.size=Vector2(1280,720)
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	display.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	display.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(display)
	cam.far=48000.
	cam.near=.65
	cam.current=true
	cam.add_child(weather)
	weather.position.z=-2.
	if OS.has_feature("mobile"):
		clouds=.15
		scale3d=.6
	player=spawn("RAVEN",Vector3(0,1480,6700))
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-37,-29,0)
	sun.light_color=Color("ffdfb0")
	sun.light_energy=.92
	var env=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("bed0de")
	env.ambient_light_energy=.56
	cam.environment=env
	add_child(sun)
	var layer=CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.game=self
	layer.add_child(panel)
	add_child(audio)
	add_child(arena)
	arena.attach(self)
	add_child(pilots)
	pilots.setup(self)
	panel.setup(self)
	if not pilot.touch and not smoke: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if not smoke and DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--flight"):
		toggle()
func spawn(tag,pos):
	var j=Jet.new()
	j.callsign=tag
	j.position=pos
	j.linear_velocity=Vector3.FORWARD*205.
	var model=preload("res://assets/f16.glb").instantiate()
	j.add_child(model)
	alloy.shader=preload("res://vendor/aircraft.gdshader")
	for m in model.find_children("*","MeshInstance3D"):
		for i in m.mesh.get_surface_count():
			var material=m.mesh.surface_get_material(i)
			if material is StandardMaterial3D and material.albedo_texture:
				alloy.set_shader_parameter("albedo_texture",material.albedo_texture)
				m.set_surface_override_material(i,alloy)
	if tag!="RAVEN":
		var far=preload("res://assets/f16_lod.glb").instantiate()
		j.add_child(far)
		for m in model.find_children("*","MeshInstance3D"): m.visibility_range_end=620.
		for m in far.find_children("*","MeshInstance3D"): m.visibility_range_begin=620.
	add_child(j)
	actors.append(j)
	return j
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
	for t in actors+arena.sites:
		arena.revive(t)
		if t in actors:
			t.kills=0
			t.deaths=0
		t.set_meta("next",10.)
	apply_rules()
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
func _process(dt):
	pilot.camera(self,dt)
	weather.update(self)
	alloy.set_shader_parameter("snap_enabled",snap)
	audio.tick(player)
	view.size=Vector2i(1280*scale3d,720*scale3d)
	if Engine.get_process_frames()%45==0: terrain.quality(distance,detail)
	hud.queue_redraw()
	if smoke and Engine.get_process_frames()==100:
		if DisplayServer.get_name()!="headless": get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://flight.jpg"))
		print("AIR SMOKE ",player.speed," ",player.position," FPS ",Engine.get_frames_per_second())
		for p in audio.get_children(): p.stop()
		await get_tree().create_timer(.1).timeout
		get_tree().quit()
