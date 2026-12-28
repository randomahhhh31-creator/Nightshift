extends SceneTree
# Default layout, rebinding, inversion, stick shaping, and moving a saved 1.9.0 layout over.
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	g.smoke=true
	root.add_child(g)
	var ui=g.panel
	var c=g.pilot.controls
	var j=g.player
	g.toggle()
	ui.page("Controls")
	c.reset()
	ui.update_slots()
	await process_frame
	var want={"pitch_up":[KEY_W,"a3-"],"pitch_down":[KEY_S,"a3+"],"roll_left":[KEY_A,"a2-"],"roll_right":[KEY_D,"a2+"],"yaw_left":[KEY_Q,"b9"],"yaw_right":[KEY_E,"b10"],"throttle_up":[KEY_SHIFT,"a5+"],"throttle_down":[KEY_CTRL,"a4+"],"flare":[KEY_F,"b13"],"chaff":[KEY_C,"b14"]}
	var good=true
	for k in want: good=good and c.map[k][0]==want[k][0] and c.map[k][2]==want[k][1]
	check(good,"requested default keys and controller buttons")
	var used={}
	for k in c.map:
		for code in c.map[k]:
			if code: used[code]=used.get(code,0)+1
	check(used.values().all(func(n): return n==1),"no input is bound twice")
	var key=InputEventKey.new()
	key.keycode=KEY_S
	key.pressed=true
	ui.listen("throttle_up",0)
	g._input(key)
	check(c.map.throttle_up[0]==KEY_S and c.map.pitch_down[0]==KEY_SHIFT,"conflict swaps")
	var axis=InputEventJoypadMotion.new()
	axis.axis=JOY_AXIS_RIGHT_Y
	axis.axis_value=-.95
	ui.listen("throttle_up",2)
	g._input(axis)
	check(c.map.throttle_up[2]=="a3-" and c.map.pitch_up[2]=="a5+","signed stick axis")
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_XBUTTON1
	click.pressed=true
	ui.listen("zoom",1)
	g._input(click)
	c.reset()
	ui.load_preset()
	check(c.map.zoom[1]==-8 and c.map.throttle_up[2]=="a3-" and c.map.throttle_up[0]==KEY_S,"saved and loaded")
	ui.listen("boost",2)
	key.keycode=KEY_ESCAPE
	g._input(key)
	check(c.pending=="" and ui.visible,"cancel")
	c.reset()
	c.save(ui.prefs)
	g.toggle()
	click.button_index=MOUSE_BUTTON_XBUTTON2
	# A layout saved by 1.9.0 with one change of its own: flare on H. The rest takes the new keys.
	var old=ConfigFile.new()
	for k in c.DEFAULTS: old.set_value("controls",k,c.BEFORE.get(k,c.DEFAULTS[k]).duplicate())
	old.set_value("controls","flare",[KEY_H,0,"b9"])
	old.set_value("pointer","invert_y",true)
	c.read_config(old)
	good=true
	for k in want:
		if k!="flare": good=good and c.map[k][0]==want[k][0] and c.map[k][2]==want[k][1]
	check(good and c.map.flare==[KEY_H,0,"b13"] and c.invert_y,"old saved layout moves to the new keys, own changes stay")
	c.reset()
	# Real key presses reach the aircraft.
	var demand=func(code):
		var e=InputEventKey.new()
		e.keycode=code
		e.pressed=true
		Input.parse_input_event(e)
		await process_frame
		g.pilot.tick(g,.016)
		var m=j.manual
		e=e.duplicate()
		e.pressed=false
		Input.parse_input_event(e)
		await process_frame
		return m
	for t in [[KEY_W,Vector3(1,0,0)],[KEY_S,Vector3(-1,0,0)],[KEY_A,Vector3(0,0,1)],[KEY_D,Vector3(0,0,-1)],[KEY_Q,Vector3(0,1,0)],[KEY_E,Vector3(0,-1,0)]]:
		var got=await demand.call(t[0])
		check(got==t[1],"%s gives %s"%[OS.get_keycode_string(t[0]),got])
	c.invert_keys=true
	check((await demand.call(KEY_W))==Vector3(-1,0,0),"pitch keys invert")
	c.invert_keys=false
	# Stick shaping
	c.dead=.1
	c.curve=1.7
	c.gain=1.
	c.separation=.12
	check(c.shape(.09,0.,true)==0. and c.shape(1.,0.,true)==1.,"dead zone and full travel")
	check(c.shape(.5,0.,true)<.33 and c.shape(.5,0.,true)>.2,"curve softens the middle, %.2f at half"%c.shape(.5,0.,true))
	check(c.shape(.18,1.,true)==0. and c.shape(.75,.75,true)>.5,"full pull does not leak into roll, diagonal still works")
	check(is_equal_approx(c.shape(.55,0.,false),.5),"triggers stay linear")
	c.save(ui.prefs)
	quit(0 if ok else 1)
