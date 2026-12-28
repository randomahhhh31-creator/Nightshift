extends SceneTree
# Pictures of the aircraft for review: look.gd -- <name> <distance> <yaw> <pitch> [damage]
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.size=Vector2i(1280,720)
	root.add_child(g)
	if g.panel.visible: g.toggle()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	g.solo(true)
	g.sams=false
	var j=g.player
	for id in 3:
		g.refit(j,id)
		for shot in [[0,"side"],[1,"hurt"],[2,"gear"]]:
			g.arena.revive(j)
			j.position=Vector3(-1250,1900,4000)
			j.throttle=1.2
			g.pilot.dry=1.
			await physics_frame
			if shot[0]==1:
				j.hull.part[1]=.3
				j.hull.part[4]=.2
				j.hull.part[6]=.3
				j.hull.flags=64|128|2 if id==1 else 64|128
				j.hp=35.
			if shot[0]==2: j.gear=true
			g.set_process(false)
			for i in 75: await physics_frame
			g.arena.active_ai=false
			var a=[2.4,2.5,3.9][shot[0]]
			var off=j.basis*Vector3(sin(a),[.35,.45,-.12][shot[0]],-cos(a)).normalized()*(14.+id%2*7.)
			g.set_physics_process(false)
			j.freeze=true
			g.cam.global_position=j.position+off
			g.cam.look_at(j.position)
			g.cam.fov=48.
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			g.view.get_texture().get_image().save_jpg("res://logs/look_%d_%s.jpg"%[id,shot[1]],.85)
			j.freeze=false
			g.set_physics_process(true)
	quit()
