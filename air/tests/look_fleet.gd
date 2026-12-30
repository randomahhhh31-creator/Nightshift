extends SceneTree
# One sheet of every aircraft with weapons mounted: look_fleet.gd -- view=under|side|rear only=a,b kit=0 bay=1 out=name
func _initialize(): call_deferred("run")
func run():
	var o={"view":"under","only":"","kit":"0","bay":"1","out":"fleet","sky":"0"}
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2: o[p[0]]=p[1]
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if g.panel.visible: g.toggle()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	g.solo(true)
	g.weather.sky=int(o.sky)
	g.set_physics_process(false)
	g.scale3d=1.
	var names=Array(o.only.split(",")) if o.only else Array(g.Jet.NAMES)
	var cols=4 if names.size()>4 else 2
	var wide=1920/cols
	var sheet=Image.create(1920,ceili(names.size()/float(cols))*wide*9/16,false,Image.FORMAT_RGB8)
	var j=g.player
	j.freeze=true
	for i in names.size():
		var id=g.Jet.NAMES.find(names[i])
		g.airframe=id
		j.set_meta("frame",id)
		j.set_meta("kit",int(o.kit))
		g.arena.revive(j)
		j.freeze=true
		j.position=Vector3(5000,1900,-9000)
		j.spool=.9
		j.stores.bay=float(o.bay)
		j.stores.bay_open=9.
		j.surfaces=Vector3(.5,.5,.5)
		j.reset_physics_interpolation()
		var big=maxf(j.frame.span,j.frame.length())
		var from={"under":Vector3(-.75,-.62,-.8),"side":Vector3(-1.,.12,-.25),"rear":Vector3(.55,.3,.85),"nose":Vector3(-.35,.22,-1.)}[o.view]
		g.set_process(false)
		g.cam.fov=40.
		for k in 6:
			g.cam.look_at_from_position(j.position+from.normalized()*big*1.45,j.position,Vector3.UP)
			g.weather.update(g)
			await process_frame
		await RenderingServer.frame_post_draw
		var shot=g.view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(wide,wide*9/16,Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(shot,Rect2i(0,0,wide,wide*9/16),Vector2i((i%cols)*wide,(i/cols)*wide*9/16))
	sheet.save_jpg("res://logs/%s.jpg"%o.out,.9)
	print("SHEET ",o.out)
	for p in g.audio.get_children(): p.stop()
	quit()
