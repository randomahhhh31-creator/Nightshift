extends SceneTree
const Driver=preload("res://bench.gd")
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.switch_track(6)
	g.demo=true
	g.rivals=0
	g.sound.radio=false
	
	for model in 4:
		g.choice=model
		g.start()
		g.sound.ping.stop()
		g.mode="race"
		g.sim.clock=7.
		var c=g.sim.player
		c.d=[4.,15.,3300.,120.][model]
		g.sim.recover()
		c.v=20.
		g.sim.chassis.speed=20.
		g.sim.chassis.rpm=5100.
		g.position_cars(0.)
		for i in 150:
			for j in 2:
				var keys=Driver.test_input(g.sim,1.15)
				if i>99 and model==1:
					keys=Vector3(1. if i<111 else 0.,1.,float(i>104 and i<109))
				g.sim.tick(1./60.,keys)
			g.time+=1./30.
			g.position_cars(1./30.)
			g.world.update(g.cam)
			g.ui.queue_redraw()
			await RenderingServer.frame_post_draw
		print("engine ",g.sound.model," speed ",c.v," loop ",g.sound.motor.playing)
	quit()


