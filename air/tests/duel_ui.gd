extends SceneTree
func _initialize(): call_deferred("run")
func capture(name):
	if DisplayServer.get_name()=="headless": return
	for i in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://logs/"+name+".jpg",.91)
func run():
	var g=preload("res://main.tscn").instantiate()
	g.smoke=true
	root.add_child(g)
	g.sams=false
	g.toggle()
	for tab in g.panel.PAGES:
		g.panel.page(tab)
		await process_frame
		if tab in ["Briefing","Weapons","Controls","Settings","Pilots"]: await capture(tab)
	g.toggle()
	g.smoke=false
	g.pilot.zoom=true
	g.pilot.locked=true
	var t=g.actors[1]
	g.pilot.tracked=t
	t.set_meta("ai",false)
	g.refit(t,0)
	g.action("weapon")
	g.action("weapon")
	var a=g.arena
	var seeking=false
	for i in 90:
		await physics_frame
		seeking=seeking or a.cue_key=="radar_seek"
	var ok=seeking and a.cue_key=="radar_lock" and a.lock>=1.25 and g.cam.fov<27.
	print("Radar ",ok," ",a.cue_key," fov ",g.cam.fov)
	await capture("ready")
	g.action("fire")
	ok=ok and a.ammo[2]==a.loadout(g.player)[2]-1
	for i in 220:
		await physics_frame
		if not t.visible: break
	print("Radar intercept ",t.deaths)
	ok=ok and t.deaths==1
	var j=g.player
	var wreck=a.breakup(j,j.position-j.basis.z*110.,Vector3(0,-5,-15))
	print("Pieces ",wreck.debris.size())
	for i in 20: await physics_frame
	await capture("wreck")
	for i in 300: await physics_frame
	ok=ok and is_instance_valid(wreck) and wreck.debris.size()>=3
	var monitor=preload("res://network/delivery.gd").new()
	for i in range(1,109):
		if i in [5,55,83]:continue
		monitor.record(i)
		if i==85: monitor.record(83);monitor.record(83)
	print("Loss fixture ",monitor.missing," / ",monitor.confirmed)
	ok=ok and monitor.missing==2 and monitor.confirmed==100
	print("Duel UI ",ok)
	quit(0 if ok else 1)
