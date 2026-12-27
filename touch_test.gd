extends SceneTree
var g
func _initialize(): call_deferred("run")
func finger(index,x,y,pressed=true):
	var e=InputEventScreenTouch.new()
	e.index=index
	e.position=Vector2(x,y)
	e.pressed=pressed
	g._input(e)
func tap(x,y):
	finger(0,x,y)
	finger(0,x,y,false)
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	await RenderingServer.frame_post_draw
	assert(g.touch.enabled)
	tap(996,495)
	await RenderingServer.frame_post_draw
	tap(830,281)
	await RenderingServer.frame_post_draw
	tap(221,315)
	assert(g.link.code=="0")
	tap(80,66)
	await RenderingServer.frame_post_draw
	tap(986,440)
	assert(g.track_id==6)
	g.rivals=2
	tap(242,600)
	g.countdown=.08
	await RenderingServer.frame_post_draw
	finger(1,1150,591)
	print("init ",g.mode," ",g.touch.scene," ",g.touch.fingers," ",g.touch.throttle())
	for i in 145: await physics_frame
	print("after ",g.mode," ",g.touch.scene," ",g.touch.fingers," ",g.sim.chassis.speed)
	assert(g.sim.chassis.speed>10.)
	finger(2,250,587)
	finger(3,968,444)
	for i in 10: await physics_frame
	assert(g.sim.chassis.hand>.65 and g.sim.chassis.rack>0. and g.sim.chassis.pedal>.4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://docs/touch.jpg",.93)
	finger(2,0,0,false)
	finger(3,0,0,false)
	assert(g.touch.throttle()==1.)
	tap(780,50)
	await RenderingServer.frame_post_draw
	assert(g.mode=="paused" and not g.touch.down("gas"))
	tap(503,480)
	await RenderingServer.frame_post_draw
	assert(g.mode=="race")
	tap(765,58)
	await RenderingServer.frame_post_draw
	tap(774,483)
	assert(g.mode=="menu")
	print("MULTITOUCH PASS")
	for p in g.sound.get_children(): p.stop()
	await create_timer(.25).timeout
	quit()
