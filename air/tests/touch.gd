extends SceneTree
func _initialize(): call_deferred("run")
func run():
	root.size=Vector2i(1280,720) # A headless window starts square
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.pilot.touch=true
	var e=InputEventScreenTouch.new()
	e.position=Vector2(165,550)
	e.pressed=true
	g._input(e)
	var m=InputEventMouseButton.new()
	m.button_index=MOUSE_BUTTON_LEFT
	m.pressed=true
	Input.parse_input_event(m)
	for i in 10: await physics_frame
	var ok=Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and g.arena.ammo[0]==510
	print("Stick ignores emulated mouse ",ok)
	m.pressed=false
	Input.parse_input_event(m)
	e.index=1
	e.position=g.pilot.spots[0]
	g._input(e)
	for i in 10: await physics_frame
	ok=ok and g.arena.ammo[0]<510
	print("Second finger fire ",g.arena.ammo[0])
	g.pilot.edit=true
	var drag=InputEventScreenDrag.new()
	drag.index=1
	drag.position=Vector2(990,510)
	g._input(drag)
	var count=g.arena.ammo[0]
	for i in 10: await physics_frame
	ok=ok and g.pilot.spots[0]==drag.position and count==g.arena.ammo[0] and g.player.freeze
	print("Touch checks ",ok)
	quit(0 if ok else 1)
