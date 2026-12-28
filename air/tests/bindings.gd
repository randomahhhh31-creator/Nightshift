extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	g.smoke=true
	root.add_child(g)
	var ui=g.panel
	var c=g.pilot.controls
	g.toggle()
	ui.page("Controls")
	c.reset()
	ui.update_slots()
	await process_frame
	print("Control columns ",ui.binding_buttons.size()," width ",ui.rows.size.x)
	var key=InputEventKey.new()
	key.keycode=KEY_S
	key.pressed=true
	ui.listen("throttle_up",0)
	g._input(key)
	assert(c.map.throttle_up[0]==KEY_S and c.map.throttle_down[0]==KEY_W)
	var axis=InputEventJoypadMotion.new()
	axis.axis=JOY_AXIS_LEFT_Y
	axis.axis_value=-.95
	ui.listen("throttle_up",2)
	g._input(axis)
	assert(c.map.throttle_up[2]=="a1-" and c.map.pitch_down[2]=="a5+")
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_XBUTTON1
	click.pressed=true
	ui.listen("zoom",1)
	g._input(click)
	c.reset()
	ui.load_preset()
	assert(c.map.zoom[1]==-8 and c.map.throttle_up[2]=="a1-" and c.map.throttle_up[0]==KEY_S)
	ui.listen("boost",2)
	key.keycode=KEY_ESCAPE
	g._input(key)
	assert(c.pending=="" and ui.visible)
	g.toggle()
	g._input(click)
	assert(g.pilot.zoom)
	key.keycode=KEY_S
	Input.parse_input_event(key)
	await process_frame
	var start=g.pilot.dry
	g.pilot.tick(g,.3)
	assert(g.pilot.dry>start)
	key.pressed=false
	Input.parse_input_event(key)
	c.reset()
	c.save(ui.prefs)
	print("PASS keyboard throttle, signed axis, conflict swap, mouse, save/load, cancel and defaults")
	quit()
