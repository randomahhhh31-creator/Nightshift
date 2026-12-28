extends SceneTree
func _initialize(): call_deferred("run")
func run():
	if not "/logs/" in OS.get_user_data_dir().replace("\\","/"): quit(2);return
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.safe=true
	g.panel.page("Pilots")
	for i in 150:
		await create_timer(.1).timeout
		if g.pilots.status=="Connected": break
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://logs/panel.jpg")
	print("Pilot API ",g.pilots.status," entries ",g.pilots.board.size())
	quit(0 if g.pilots.status=="Connected" else 1)
