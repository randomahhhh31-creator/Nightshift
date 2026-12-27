extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.store=ConfigFile.new()
	g.link.username="TestDriver"
	var b=g.social.board
	b.prefix="user://test-signed-device"
	b.cloud.filename="user://test16-account.cfg"
	b.directory.start(b.prefix)
	b.key=b.directory.key
	b.uid=b.directory.uid
	b.pub=b.directory.pub
	for i in 900:
		await physics_frame
		b.cloud.tick(Time.get_ticks_msec())
		if b.cloud.ready:
			print("ACCOUNT PASS ",b.cloud.owner==b.uid)
			quit()
			return
	print("ACCOUNT FAILED ",b.cloud.status)
	quit(1)
