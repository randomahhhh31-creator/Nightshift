extends SceneTree
var game
func _initialize(): call_deferred("run")
func accelerate():
	if game.touch.enabled:
		var finger=InputEventScreenTouch.new()
		finger.index=1
		finger.pressed=true
		finger.position=game.touch.controls.gas.get_center()
		game._input(finger)
	else:
		var key=InputEventKey.new()
		key.keycode=KEY_W
		key.pressed=true
		Input.parse_input_event(key)
func run():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	var link=game.link
	var host=OS.get_cmdline_user_args().has("host")
	link.panel=true
	var online=OS.get_cmdline_user_args().has("online")
	if host:
		game.choice=1
		game.switch_track(6)
		if online: link.connect_room(true)
		else: link.host()
		if not link.peer and not link.relay:
			print("bind error ",link.message)
			quit(1)
			return
		var f=FileAccess.open("user://.testinvite",FileAccess.WRITE)
		f.store_string(link.code if online else link.invite("127.0.0.1"))
		f.close()
	else:
		link.code=FileAccess.get_file_as_string("user://.testinvite")
		link.join()
	var damaged=false
	var driven=false
	for i in 2400:
		await physics_frame
		if i%180==0: print(game.mode," ",link.message," ",link.ack)
		if not link.peer and not link.relay: break
		if game.mode=="count" and game.countdown<2. and not driven:
			driven=true
			accelerate()
		if game.mode=="race":
			assert(game.track_id==6 and game.sim.cars[1].model==3 and game.sim.cars[0].model==1)
			if not driven:
				driven=true
				accelerate()
			if host and game.sim.clock>.8 and not damaged:
				game.sim.player.dent(Vector2(.8,-1.8),22.)
				damaged=true
			if host and game.sim.clock>5.:
				assert(game.sim.cars[1].v>7.)
				for c in game.sim.cars: c.d=game.road.LENGTH-.05
		if game.mode=="finish":
			if game.sim.player.place<=0 or game.sim.cars[0].wear.length()<.1 or game.sim.player.v<10.:
				print("SYNC FAILED")
				quit(1)
				return
			print("DUEL PASS touch=",game.touch.enabled," host=",host," ",game.sim.player.id," place ",game.sim.player.place," speed ",game.sim.player.v," wear ",game.sim.cars[0].wear)
			assert(game.sim.player.place>0 and game.sim.cars[0].wear.length()>.1)
			if host: await create_timer(1.6).timeout
			link.shutdown()
			for p in game.sound.get_children(): p.stop()
			await create_timer(.18).timeout
			quit()
			return
	print("TIMEOUT ",game.mode," ",link.message)
	quit(1)
