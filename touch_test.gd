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
	g.link.username="Apex"
	await RenderingServer.frame_post_draw
	assert(g.touch.enabled)
	g.touch.path="user://test-only-layout.cfg"
	g.touch.controls=g.touch.DEFAULTS.duplicate()
	root.get_texture().get_image().save_jpg("res://docs/garage.jpg",.95)
	tap(1060,622)
	await RenderingServer.frame_post_draw
	assert(g.link.panel and g.link.entry)
	root.get_texture().get_image().save_jpg("res://docs/join.jpg",.95)
	tap(130,340)
	assert(g.link.code=="0")
	await RenderingServer.frame_post_draw
	tap(80,66)
	await RenderingServer.frame_post_draw
	tap(1110,68)
	await RenderingServer.frame_post_draw
	tap(888,525)
	await RenderingServer.frame_post_draw
	assert(g.touch.editing)
	finger(4,1100,530)
	finger(4,799,427,false)
	assert(g.touch.controls.gas.position==Vector2(1067,457))
	finger(4,1100,530)
	var drag=InputEventScreenDrag.new()
	drag.index=4
	drag.position=Vector2(742,427)
	g._input(drag)
	finger(4,742,427,false)
	await RenderingServer.frame_post_draw
	assert(g.touch.controls.gas.position==Vector2(709,354))
	root.get_texture().get_image().save_jpg("res://docs/layout.jpg",.95)
	tap(805,656)
	await RenderingServer.frame_post_draw
	var clean=preload("res://touch.gd").new()
	clean.path=g.touch.path
	clean.restore()
	assert(clean.controls.gas==g.touch.controls.gas)
	tap(888,525)
	await RenderingServer.frame_post_draw
	tap(618,640)
	assert(g.touch.controls.gas.position==Vector2(1067,457))
	tap(800,642)
	await RenderingServer.frame_post_draw
	tap(103,77)
	await RenderingServer.frame_post_draw
	tap(68,200)
	await RenderingServer.frame_post_draw
	assert(g.track_id==6)
	g.rivals=2
	tap(242,640)
	g.countdown=.08
	await RenderingServer.frame_post_draw
	finger(1,1150,591)

	for i in 145: await physics_frame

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
	var rig=g.camera_controls
	rig.profile_path="user://test-view.cfg"
	var initial=rig.view
	for i in 4:
		tap(422,58)
		await RenderingServer.frame_post_draw
		assert(rig.view==(initial+i+1)%4 and g.cam.position.is_finite())
	finger(5,640,340)
	var look=InputEventScreenDrag.new()
	look.index=5
	look.relative=Vector2(90,11)
	g._input(look)
	assert(absf(rig.orbit)>.5 and g.touch.throttle()==1.)
	finger(5,730,351,false)
	assert(rig.drag==-1)
	finger(6,423,51)
	rig.pressed_at-=350
	await RenderingServer.frame_post_draw
	finger(6,423,51,false)
	assert(rig.view==initial)
	print("CAMERA PASS")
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
