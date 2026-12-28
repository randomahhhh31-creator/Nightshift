extends SceneTree
# A flown demo for review: the AI flies the player's jet against others, the chase camera and HUD
# run as usual. play.gd -- secs=40 every=5 sky=0 out=play level=2 bots=3 frame=0
func _initialize(): call_deferred("run")
func run():
	var o={"secs":"40","every":"5","sky":"0","out":"play","level":"2","bots":"3","frame":"0","skill":"3"}
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2: o[p[0]]=p[1]
	var g=preload("res://main.tscn").instantiate()
	g.smoke=false
	root.add_child(g)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if g.panel.visible: g.toggle()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	g.weather.sky=int(o.sky)
	g.apply_level(int(o.level))
	g.choose_airframe(int(o.frame))
	for i in int(o.bots)-1: g.arena.bot()
	g.arena.tactics.skill=int(o.skill)
	g.sams=false
	g.solo(false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var j=g.player
	g.pilot.steer_frame(g,.01,Vector3.ZERO,Vector2.ZERO)
	var rid=g.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var fake=preload("res://flight/pilot.gd").new()
	fake.set_script(preload("res://tests/copilot.gd"))
	g.pilot=fake
	var next=float(o.every)
	var times=[]
	var gpu=[]
	var last=Time.get_ticks_usec()
	while g.scenario<float(o.secs):
		await process_frame
		var now=Time.get_ticks_usec()
		times.append((now-last)*.001)
		last=now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		if g.scenario>=next:
			root.get_texture().get_image().save_jpg("res://logs/%s_%02d.jpg"%[o.out,int(next)],.88)
			last=Time.get_ticks_usec()
			next+=float(o.every)
	times.sort()
	gpu.sort()
	print("PLAY frame ms p50 %.2f p95 %.2f p99 %.2f   gpu p50 %.2f p95 %.2f   vram %.0f MB  mem %.0f MB  kills %s"%[times[times.size()/2],times[times.size()*95/100],times[times.size()*99/100],gpu[gpu.size()/2],gpu[gpu.size()*95/100],Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.,Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.,g.actors.map(func(x): return [x.kills,x.deaths])])
	for p in g.audio.get_children(): p.stop()
	quit()
