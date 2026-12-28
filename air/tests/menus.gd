extends SceneTree
# Opens every page, presses the range tools and checks saved settings. Add --pictures for images.
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	g.smoke=false
	root.add_child(g)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var ok=true
	if not g.panel.visible: g.toggle()
	for page in g.panel.PAGES:
		g.panel.page(page)
		for i in 12: await process_frame
		if g.panel.rows.get_child_count()<2: ok=false
		if "--pictures" in OS.get_cmdline_user_args(): root.get_texture().get_image().save_jpg("res://logs/menu_%s.jpg"%page.replace(" ","_"),.88)
	for i in 3:
		g.choose_airframe(i)
		g.panel.page("Hangar")
		await process_frame
		ok=ok and g.player.frame_id==i
	g.apply_level(1)
	g.panel.save_preset()
	g.apply_level(3)
	g.airframe=0
	g.panel.load_preset()
	ok=ok and g.level==1 and g.airframe==2 and g.player.frame_id==2 and is_equal_approx(g.scale3d,.65)
	g.choose_airframe(0)
	g.apply_level(2)
	g.panel.save_preset() # Leave the shared test profile as it was
	print("PASS menus" if ok else "FAIL menus")
	for p in g.audio.get_children(): p.stop()
	quit(0 if ok else 1)
