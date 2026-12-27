extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.rivals=0
	g.start()
	g.demo=true
	g.mode="race"
	g.sim.clock=7.
	g.sound.banner=0.
	var c=g.sim.player
	c.d=110.
	g.sim.recover()
	c.v=42.
	g.sim.chassis.gear=3
	for i in 12: g.sim.tick(1./60,Vector3(0,1,0))
	c.dent(Vector2(-1.,.4),2.,Vector2.LEFT,41.)
	assert(c.wear.length()<.002)
	c.dent(Vector2(-.68,2.18),27.,Vector2.DOWN,6.)
	c.dent(Vector2(-.94,1.43),15.,Vector2.LEFT,28.)
	assert(c.suspension.y<.95 and c.wheel_damage.z>.25 and c.engine_scale>.96)
	g.position_cars(0.)
	for i in 10:
		g.position_cars(.016)
		g.world.update(g.cam)
		g.ui.queue_redraw()
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://Damage.jpg",.95)
	c.dent(Vector2(.0,-2.2),30.,Vector2.UP)
	assert(c.engine_scale<.84)
	g.sim.recover()
	assert(c.engine_scale<.84)
	print("Damage passed")
	for p in g.sound.get_children(): p.stop()
	await create_timer(.2).timeout
	quit()


