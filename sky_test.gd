extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.switch_track(6)
	g.rivals=0
	g.start()
	g.demo=true
	g.mode="race"
	g.sound.banner=0.
	var c=g.sim.player
	for d in [12,145,550,1350,2240,2975,3320]:
		c.d=d
		g.sim.recover()
		c.v=51.
		g.sim.clock=d/51.+8.
		g.sim.chassis.speed=51.
		g.sim.chassis.rpm=6830.
		g.sim.chassis.gear=5
		g.sim.chassis.power=537.
		g.position_cars(0.)
		for i in 4:
			g.position_cars(.075)
			g.world.update(g.cam)
			g.ui.queue_redraw()
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://Halcyon%d.jpg"%d,.97)
	for p in g.sound.get_children(): p.stop()
	await create_timer(.2).timeout
	quit()
