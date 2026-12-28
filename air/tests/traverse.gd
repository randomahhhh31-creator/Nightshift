extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.sams=false
	g.safe=true
	g.set_process(false)
	g.set_physics_process(false)
	for j in g.actors: j.freeze=true
	g.hud.hide()
	g.view.size=Vector2i(960,540)
	var j=g.player
	var cpu=[]
	var times=FileAccess.open("res://logs/profile.csv",FileAccess.WRITE)
	times.store_line("quality,y,frame_us,render_cpu_ms,render_gpu_ms,static_mb,video_mb")
	var rid=g.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for q in [1.,0.]:
		g.clouds=q
		g.weather.update(g)
		var last=Time.get_ticks_usec()
		var total=0
		var frames=0
		for i in 150:
			var y=820.+i*34.
			j.position=Vector3(5000,y,-11800)
			j.reset_physics_interpolation()
			g.cam.position=j.position+Vector3(0,5,29)
			g.cam.look_at(j.position+Vector3(0,-2,-42))
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			var us=now-last
			var gpu=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var render=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if i>12:
				total+=us
				frames+=1
				times.store_csv_line(PackedStringArray([q,y,us,render,gpu,OS.get_static_memory_usage()/1048576.,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.]))
			if i in [4,35,91,114,145]:
				root.get_texture().get_image().save_jpg("res://logs/cloud_%d_%d.jpg"%[q,i])
			last=Time.get_ticks_usec()
		print("TRAVERSE ",q," average FPS ",1000000.*frames/total)
	times.close()
	for p in g.audio.get_children(): p.stop()
	await create_timer(.2).timeout
	quit()
