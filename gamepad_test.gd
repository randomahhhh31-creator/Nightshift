extends SceneTree
var g
func _initialize(): call_deferred("run")
func button(id,down):
	var event=InputEventJoypadButton.new()
	event.button_index=id
	event.pressed=down
	event.device=2
	g._input(event)
func tap(id):
	button(id,true)
	button(id,false)
func axis(id,value):
	var event=InputEventJoypadMotion.new()
	event.axis=id
	event.axis_value=value
	event.device=2
	g._input(event)
func headless_check():
	axis(JOY_AXIS_LEFT_X,.09)
	assert(g.pad.drive(Vector3.ZERO).x==0.)
	tap(JOY_BUTTON_START)
	assert(g.mode=="count")
	g.mode="race"
	axis(JOY_AXIS_LEFT_X,-.57)
	axis(JOY_AXIS_TRIGGER_RIGHT,.52)
	button(JOY_BUTTON_A,true)
	for i in 20: await physics_frame
	assert(g.sim.chassis.rack<0. and g.sim.chassis.pedal>.4 and g.sim.chassis.hand>.7)
	axis(JOY_AXIS_TRIGGER_LEFT,.76)
	assert(absf(g.pad.drive(Vector3.ZERO).y+.75)<.01)
	tap(JOY_BUTTON_START)
	assert(g.mode=="paused")
	tap(JOY_BUTTON_A)
	assert(g.mode=="race")
	g.pad_changed(2,false)
	assert(g.mode=="paused" and g.pad.drive(Vector3.ZERO)==Vector3.ZERO)
	print("GAMEPAD HEADLESS PASS")
	quit()
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if DisplayServer.get_name()=="headless":
		await headless_check()
		return
	await RenderingServer.frame_post_draw
	var pad=g.pad
	assert(pad.items.size()>12)
	var reachable=[pad.focus]
	for rect in reachable:
		for dir in pad.DIR.values():
			pad.focus=rect
			pad.move_focus(dir)
			if pad.focus not in reachable: reachable.append(pad.focus)
	print("Garage reachable ",reachable.size()," / ",pad.items.size())
	for p in pad.items:
		if p[0] not in reachable: print("Unreachable ",p[0])
	pad.focus=Rect2(28,590,464,103)
	tap(JOY_BUTTON_DPAD_UP)
	assert(pad.focus.position.y<590)
	var track=g.track_id
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	assert(g.track_id!=track)
	await RenderingServer.frame_post_draw
	tap(JOY_BUTTON_START)
	assert(g.mode=="count")
	g.mode="race"
	axis(JOY_AXIS_LEFT_X,.09)
	assert(pad.drive(Vector3.ZERO).x==0.)
	axis(JOY_AXIS_LEFT_X,-.57)
	axis(JOY_AXIS_TRIGGER_RIGHT,.52)
	var keys=pad.drive(Vector3.ZERO)
	assert(absf(keys.x+.5)<.01 and absf(keys.y-.5)<.01)
	axis(JOY_AXIS_TRIGGER_LEFT,.76)
	assert(absf(pad.drive(Vector3.ZERO).y+.75)<.01)
	axis(JOY_AXIS_TRIGGER_LEFT,0.)
	button(JOY_BUTTON_A,true)
	for i in 18: await physics_frame
	assert(g.sim.chassis.rack<0. and g.sim.chassis.pedal>.4 and g.sim.chassis.hand>.7)
	button(JOY_BUTTON_A,false)
	button(JOY_BUTTON_X,true)
	assert(pad.rear())
	button(JOY_BUTTON_X,false)
	axis(JOY_AXIS_RIGHT_X,.8)
	for i in 8: await RenderingServer.frame_post_draw
	assert(absf(g.camera_controls.orbit)>.2)
	tap(JOY_BUTTON_DPAD_UP)
	if not g.automatic:
		tap(JOY_BUTTON_RIGHT_SHOULDER)
		assert(g.sim.chassis.gear==2)
	tap(JOY_BUTTON_START)
	assert(g.mode=="paused")
	tap(JOY_BUTTON_A)
	assert(g.mode=="race")
	g.pad_changed(2,false)
	assert(g.mode=="paused" and pad.drive(Vector3.ZERO)==Vector3.ZERO)
	tap(JOY_BUTTON_B)
	assert(g.mode=="menu")
	await RenderingServer.frame_post_draw
	tap(JOY_BUTTON_A)
	assert(g.mode=="count")
	print("GAMEPAD PASS")
	quit()
