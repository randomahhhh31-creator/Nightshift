extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	var board=g.social.board
	board.topic="nightshift/test/"+OS.get_cmdline_user_args()[-1]
	board.prefix="user://observer-"+str(Time.get_ticks_usec())
	var archive=OS.get_cmdline_user_args().has("archive")
	if archive: board.prefix="user://qa-cache-"+OS.get_cmdline_user_args()[-1]
	board.enabled=true
	g.store=ConfigFile.new()
	g.link.username="Observer"
	if archive or OS.get_cmdline_user_args().has("seed"):
		var one=preload("res://driver_directory.gd").new()
		var two=preload("res://driver_directory.gd").new()
		one.start("user://qa-seed-1")
		two.start("user://qa-seed-2")
		for i in 600:
			await physics_frame
			if board.feed and board.feed.online:
				for d in [one,two]:
					var row={"kind":"record","nick":"Atlas" if d==one else "Delta","laps":[59000,0,0,0,0,0,0],"ts":Time.get_unix_time_from_system()}
					var envelope=d.seal(row)
					if archive:
						board.receive(board.directory.unpack(envelope),Time.get_ticks_msec(),envelope)
					else: board.feed.retain(board.topic,d.uid,envelope)
				await create_timer(16. if archive else 3.).timeout
				print("Seeded ",board.directory.signed_scores.size())
				quit()
				return
	for i in 900:
		await physics_frame
		var names=board.directory.records.values().map(func(row): return row.nick)
		if "Atlas" in names and "Delta" in names and board.people.size()<=2:
			assert(board.rows_for_board().any(func(row): return row.nick=="Delta" and row.laps[0]==59000))
			print("OFFLINE PASS ",board.people.size()," online ",board.directory.records.size()," records")
			quit()
			return
	print("MISSING ",board.status," ",board.directory.records.size())
	quit(1)
