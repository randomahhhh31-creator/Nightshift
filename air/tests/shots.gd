extends SceneTree
# Pictures and GPU cost at fixed viewpoints: shots.gd -- sky=0 level=2 only=high,low out=after
func _initialize(): call_deferred("run")
func run():
	var o={"sky":"0","level":"2","only":"","out":"after","scale":"1"}
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2: o[p[0]]=p[1]
	var g=preload("res://main.tscn").instantiate()
	g.smoke=false
	root.add_child(g)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if g.panel.visible: g.toggle()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	g.sams=false
	g.safe=true
	g.weather.sky=int(o.sky)
	g.apply_level(int(o.level))
	g.scale3d=float(o.scale)
	var rid=g.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 30: await process_frame
	var j=g.player
	var views={"high":[Vector3(0,1480,6700),0.,0.],"top":[Vector3(0,6600,9000),0.,-.22],"woods":[Vector3(5200,0,-5200),.7,-.14],"airfield":[Vector3(-1000,330,3500),.15,-.05],"above":[Vector3(5000,3300,-9000),.6,-.12],"inside":[Vector3(5000,1850,-11800),0.,0.],"valley":[Vector3(2500,900,-2500),.9,0.],"low":[Vector3(-1250,190,3100),0.,0.],
		"apron":[Vector3(-1395,163,2010),1.0,.02],"plant":[Vector3(1500,330,-700),-.35,.03],"array":[Vector3(-3420,420,-1620),.78,.06],"ground":[Vector3(-1250,151.2,2950),0.,0.],"tower":[Vector3(-1420,185,2480),.9,.0],"range":[Vector3(-905,161,1420),-.35,.0],"sea":[Vector3(-22000,260,2000),1.57,-.12],"coast":[Vector3(-18500,900,3000),-1.57,-.3],"shelter":[Vector3(-1585,154,1505),1.35,.0],"hangar":[Vector3(-1560,155,2060),1.2,.02],"sun":[Vector3(1000,2300,3000),float(g.weather.toward(g.weather.SKIES[g.weather.sky].sun).x*0.)+deg_to_rad(g.weather.SKIES[g.weather.sky].sun[1]+180.),.0]}
	for n in views:
		if o.only and n not in o.only.split(","): continue
		var v=views[n]
		j.freeze=true
		j.position=v[0]
		if n in ["array","woods"]: j.position.y=g.terrain.ground(v[0].x,v[0].z)+(70. if n=="array" else 45.)
		j.rotation=Vector3(v[2],v[1],0)
		j.reset_physics_interpolation()
		g.pilot.spawn_reset(j)
		g.set_physics_process(false)
		if g.has_meta("smoke") or n in ["plant","airfield","woods","sea","coast"]:
			for i in 200: await process_frame
		for i in 20: await process_frame
		var gpu=[]
		for i in 40:
			await RenderingServer.frame_post_draw
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		gpu.sort()
		print("VIEW %s gpu_ms p50 %.2f p95 %.2f draws %d prims %d vram %.0f MB"%[n,gpu[20],gpu[38],RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.])
		root.get_texture().get_image().save_jpg("res://logs/%s_%s.jpg"%[o.out,n],.88)
	for p in g.audio.get_children(): p.stop()
	quit()
