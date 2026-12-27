extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.rivals=1
	g.start()
	g.demo=true
	g.mode="race"
	g.sim.clock=7.
	g.sound.banner=0.
	var c=g.sim.player
	c.d=110.
	g.sim.recover()
	c.v=55.
	g.sim.chassis.gear=5
	g.sim.chassis.rpm=7010.
	g.sim.chassis.power=506.
	var rival=g.sim.cars[1]
	rival.d=126.
	rival.x=.3
	rival.v=55.
	g.position_cars(0.)
	for i in 42:
		g.sim.slipstream(c,.016)
		g.sim.chassis.speed=c.v
		g.position_cars(.016)
		g.world.update(g.cam)
		g.ui.queue_redraw()
		await RenderingServer.frame_post_draw
	assert(g.wake.ribbon.get_surface_count()==2)
	root.get_texture().get_image().save_jpg("res://Slipstream.jpg",.95)
	rival.x=6.
	for i in 20:
		g.sim.slipstream(c,.016)
		g.position_cars(.016)
	assert(g.wake.ribbon.get_surface_count()==0)
	print("Slipstream passed")
	for p in g.sound.get_children(): p.stop()
	await create_timer(.2).timeout
	quit()




