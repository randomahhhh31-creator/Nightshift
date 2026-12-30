extends SceneTree
# Pictures of launches, propellers, warnings and the sandbox pages: look_combat.gd -- set=launch|pages|props wide=1280 high=720
var g
func _initialize(): call_deferred("run")
func snap(name,whole=false):
	await RenderingServer.frame_post_draw
	(root if whole else g.view).get_texture().get_image().save_jpg("res://logs/%s.jpg"%name,.88)
func watch(j,off,at=Vector3.ZERO):
	g.cam.look_at_from_position(j.position+j.basis*off,j.position+j.basis*at,Vector3.UP)
	g.cam.fov=46.
func fly(id,kit=0):
	g.choose_airframe(id,kit)
	var j=g.player
	j.position=Vector3(0,3400,2000)
	j.linear_velocity=Vector3.FORWARD*g.arena.cruise(j)
	j.rotation=Vector3.ZERO
	j.reset_physics_interpolation()
	g.pilot.spawn_reset(j)
	for i in 30: await physics_frame
	return j
func run():
	var o={"set":"launch","wide":"1280","high":"720"}
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2: o[p[0]]=p[1]
	g=preload("res://main.tscn").instantiate()
	DisplayServer.window_set_size(Vector2i(int(o.wide),int(o.high)))
	root.add_child(g)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if o.set=="pages":
		if not g.panel.visible: g.toggle()
		for page in ["Hangar","Custom battle","Weapons"]:
			g.panel.page(page)
			for i in 20: await process_frame
			await snap("page_%s_%s"%[page.to_lower().replace(" ","_"),o.wide],true)
		quit()
		return
	if g.panel.visible: g.toggle()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	g.solo(true)
	g.sams=false
	g.arena.active_ai=false
	g.weather.sky=0
	g.scale3d=1.
	if o.set=="props":
		for id in [12,13,14,15]:
			var j=await fly(id)
			g.set_process(false)
			watch(j,Vector3(-6,2.,-9))
			for i in 3: await process_frame
			watch(j,Vector3(-6,2.,-9))
			await snap("prop_%d"%id)
			g.set_process(true)
	else:
		for shot in [[0,1,"rail",Vector3(-9,-1.5,4)],[3,2,"bay",Vector3(-9,-6,-6)],[9,2,"old",Vector3(-10,-5,3)],[7,3,"bomb",Vector3(-12,-4,2)]]:
			var j=await fly(shot[0])
			g.set_process(false)
			g.arena.shoot(j,shot[1],null,-j.basis.z)
			var at=[4,20,34,60]
			for i in 61:
				await physics_frame
				watch(j,shot[3],Vector3(0,-1,-6))
				if i in at: await snap("launch_%s_%d"%[shot[2],i])
			g.set_process(true)
		# The warning panel, from the pilot's view
		var j=await fly(0)
		var foe=g.actors[1]
		foe.freeze=true
		foe.position=j.position+Vector3(200,0,2600)
		g.arena.launch(foe,1,j,Vector3.FORWARD,g.arena.Arsenal.ADDER)
		for i in 170:
			await physics_frame
			if i in [40,110,150]: await snap("warn_%d"%i,true)
	for p in g.audio.get_children(): p.stop()
	quit()
