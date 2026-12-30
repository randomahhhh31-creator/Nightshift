extends SceneTree
# The IP notice on a phone: fingers must reach its buttons, and nothing behind it. Run in a window, not
# headless: notice_test.gd. Phones have no mouse emulation (project.godot), and Godot's own dialog buttons
# only listen to a mouse.
const Config=preload("res://p2p/config.gd")
var g
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func tap(at):
	for down in [true,false]:
		var e=InputEventScreenTouch.new()
		e.position=root.get_final_transform()*at
		e.pressed=down
		Input.parse_input_event(e)
		for i in 3: await process_frame
func middle(b): return Vector2(g.link.warning.position)+b.get_global_rect().get_center()
func run():
	root.gui_embed_subwindows=true # As on Android
	Input.emulate_mouse_from_touch=false
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	var link=g.link
	for legacy in [false,true]:
		for way in ["cancel","close","ok"]:
			link.panel=true
			link.code="FD12"+"AB".repeat(10)
			var before=[g.mode,link.entry,g.front.settings]
			if legacy: link.confirm_direct(false)
			else: link.direct_notice(false)
			for i in 8: await process_frame
			var w=link.warning
			root.get_texture().get_image().save_jpg("res://build/notice_%s.jpg"%legacy) if way=="cancel" and DirAccess.dir_exists_absolute("res://build") else OK
			var size=w.get_ok_button().size
			if way=="cancel": check(size.y>=60. and w.get_cancel_button().size.y>=60.,"buttons are big enough for a finger, %s"%size)
			check(Rect2(0,0,1280,720).encloses(Rect2(w.position,w.size)),"fits on the screen")
			await tap(Vector2(60,60))
			await tap(Vector2(1060,622))
			check(is_instance_valid(w) and not w.is_queued_for_deletion() and before==[g.mode,link.entry,g.front.settings],"a finger beside it changes nothing behind")
			var done=[false]
			if way=="ok": # Only the button is tested here, not the public network
				for c in w.confirmed.get_connections(): w.confirmed.disconnect(c.callable)
				w.confirmed.connect(func(): done[0]=true)
				await tap(middle(w.get_ok_button()))
				check(done[0],"OK answers to a finger, legacy %s at %s, button %s, window %s"%[legacy,middle(w.get_ok_button()) if is_instance_valid(w) else 0,w.get_ok_button().get_global_rect() if is_instance_valid(w) else 0,w.position if is_instance_valid(w) else 0])
				if link.has_method("dismiss"): link.dismiss()
			elif way=="cancel": await tap(middle(w.get_cancel_button()))
			else: await tap(Vector2(w.position)+Vector2(w.size.x-w.get_theme_constant("close_h_offset","Window")+w.get_theme_icon("close","Window").get_width()*.5,-w.get_theme_constant("close_v_offset","Window")+w.get_theme_icon("close","Window").get_height()*.5))
			for i in 4: await process_frame
			check(not is_instance_valid(link.warning),"%s closes it"%way)
			check(not Input.emulate_mouse_from_touch,"fingers are fingers again")
			if is_instance_valid(link.warning): link.warning.free()
	# The back button of the phone.
	g.touch.enabled=true
	link.direct_notice(false)
	for i in 4: await process_frame
	g.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	for i in 4: await process_frame
	check(not is_instance_valid(link.warning),"the back button closes it")
	print("NOTICE ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
