extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	var board=g.social.board
	var host=OS.get_cmdline_user_args().has("host")
	board.topic="nightshift/test/"+OS.get_cmdline_user_args()[-1]
	board.prefix="user://"+OS.get_cmdline_user_args()[-1]+"-"+("host" if host else "guest")
	board.enabled=true
	g.link.username="Atlas" if host else "Delta"
	preload("res://p2p/peer.gd").allow_loopback=true
	g.store=ConfigFile.new()
	g.store.set_value("time","course_0",65. if host else 59.)
	var sent=false
	var accepted=false
	for i in 2700:
		await physics_frame
		if i%300==0: print(board.status," drivers ",board.people.size()," active ",g.link.active," ",g.link.message)
		if board.people.size()==2 and not sent and host:
			for row in board.people.values():
				if row.nick=="Delta" and row.laps[0]==59000:
					if board.directory.state(row.id)=="": board.directory.change(row,"request")
					if board.directory.state(row.id)!="friend": continue
					board.invite(row)
					sent=true
		if not host:
			for row in board.people.values():
				if board.directory.state(row.id)=="incoming": board.directory.change(row,"accept")
		if not host and board.offer and not accepted:
			board.accept()
			accepted=true
		if g.link.active and g.link.relay.ids() and g.link.names.size()==2 and g.link.stats.ping>=0:
			var restored=preload("res://driver_directory.gd").new()
			assert(restored.start(board.prefix) and restored.uid==board.uid)
			assert(restored.contacts.values().any(func(c): return c.state=="friend"))
			print("FRIENDS RELOAD PASS")
			print("INVITE PASS ",g.link.names," ",g.link.stats.summary())
			await create_timer(1.2).timeout
			g.link.shutdown()
			quit()
			return
	print("INVITE FAILED ",sent,accepted)
	quit(1)
