extends SceneTree
# Every window shape: pictures, and that marks, panel and touch land where they should.
# look_screens.gd -- sizes=1024x768,2560x1440   or   look_screens.gd -- nozzles=1
var g
var ok=true
func _initialize(): call_deferred("run")
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func snap(name,small=false):
	await RenderingServer.frame_post_draw
	var picture=(g.view if small else root).get_texture().get_image()
	picture.save_jpg("res://logs/%s.jpg"%name,.88)
	return picture.get_size()
func frames(n):
	for i in n: await process_frame
func run():
	var o={"sizes":"640x360,1024x768,1280x800,1366x768,1920x1080,2560x1080,2560x1440","nozzles":""}
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2: o[p[0]]=p[1]
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.solo(true)
	g.sams=false
	g.weather.sky=0
	if o.nozzles: await nozzles()
	else:
		for text in o.sizes.split(","):
			var s=Vector2i(int(text.split("x")[0]),int(text.split("x")[1]))
			root.borderless=true # So a window as large as the screen is not trimmed
			root.size=s
			await frames(12)
			g.choose_airframe(5)
			g.pilot.touch=false
			await frames(30)
			var got=await snap("screen_"+text)
			var place=g.layout
			check(got==s,"%s window, 3D %s, canvas %s"%[text,g.view.size,place.canvas])
			check(absf(float(g.view.size.x)/g.view.size.y-float(s.x)/s.y)<.01 and absf(place.canvas.x/place.canvas.y-float(s.x)/s.y)<.01,"no stretching")
			# A mark must sit on the thing it marks: project a point and go back again.
			var point=g.cam.global_transform*Vector3(300,120,-1000)
			var mark=g.hud.cue(point)
			check((g.cam.project_ray_normal(mark*Vector2(g.view.size)/place.canvas)).dot(g.cam.position.direction_to(point))>.999999,"marks land on their target")
			var finger=InputEventScreenTouch.new()
			finger.pressed=true
			finger.position=place.off(0,1)+Vector2(165,550)
			g.pilot.event(g,finger)
			var stick=g.pilot.fingers.get(0)==-1
			finger.pressed=false
			g.pilot.event(g,finger)
			finger.pressed=true
			finger.position=place.off(1,1)+g.pilot.spots[g.pilot.NOSE]
			g.pilot.event(g,finger)
			await frames(6)
			check(stick and g.player.hold,"touch stick and nose button")
			await snap("touch_"+text)
			finger.pressed=false
			g.pilot.event(g,finger)
			g.pilot.touch=false
			g.toggle()
			g.panel.page("Settings")
			await frames(12)
			var box=g.panel.get_global_rect()
			check(Rect2(Vector2.ZERO,place.canvas).encloses(box) and absf(box.get_center().x-place.canvas.x*.5)<2.,"menu inside and centred")
			await snap("menu_"+text)
			g.toggle()
	for p in g.audio.get_children(): p.stop()
	print("SCREENS ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
func nozzles():
	root.size=Vector2i(1280,720)
	g.scale3d=1.
	for id in [3,5]:
		g.choose_airframe(id)
		var j=g.player
		j.position=Vector3(0,3400,2000)
		j.linear_velocity=Vector3.FORWARD*130.
		g.pilot.burner=true
		for i in 60: await physics_frame
		g.set_process(false)
		j.set_physics_process(false)
		j.enabled=false
		j.freeze=true
		var n=0
		for n3 in [Vector3.ZERO,Vector3(1,0,0),Vector3(-1,0,0),Vector3(0,1 if id==5 else 0,1 if id==5 else 0)]:
			j.nozzle=n3
			g.cam.look_at_from_position(j.position+Vector3(-7,2.2,14),j.position+Vector3(0,0,5),Vector3.UP)
			g.cam.fov=40.
			await frames(4)
			g.cam.look_at_from_position(j.position+Vector3(-7,2.2,14),j.position+Vector3(0,0,5),Vector3.UP)
			await snap("nozzle_%d_%d"%[id,n],true)
			n+=1
		j.enabled=true
		j.freeze=false
		g.set_process(true)
