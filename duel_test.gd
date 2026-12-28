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
	link.test_loopback=OS.get_cmdline_user_args().has("localudp")
	link.panel=true
	link.username="Atlas" if host else "Echo"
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
	var chatted=false
	var second=false
	var timeout_trial="deadline" in OS.get_cmdline_user_args()
	for i in 3400:
		await physics_frame
		if i%180==0: print(game.mode," ",link.message," ",link.ack)
		if not link.peer and not link.relay: break
		if link.active and not chatted:
			chatted=true
			link.rename_driver("NightOwl" if host else "Slipstream")
			link.post("Hello "+link.username)
		if link.active and game.mode=="menu" and host and link.messages.size()==2:
			link.bots=12
			link.advertise()
			link.launch()
		if game.mode=="count" and game.countdown<2. and not driven:
			driven=true
			accelerate()
		if game.mode=="race":
			assert(game.track_id==(2 if link.round_id==2 else 6) and game.sim.cars[1].model==3 and game.sim.cars[0].model==1)
			if not driven:
				driven=true
				accelerate()
			if game.sim.clock>.8:
				assert(game.sim.cars[1].node.get_node("DriverTag").text=="Slipstream")
			if host and game.sim.clock>.8 and not damaged:
				game.sim.player.dent(Vector2(.8,-1.8),22.)
				damaged=true
			if host and game.sim.clock>3.:
				assert(game.sim.cars[1].v>7.)
				if timeout_trial and second:
					if not game.sim.player.place: game.sim.player.d=game.road.LENGTH-.05
					elif game.sim.clock>game.sim.player.finish+1. and link.finish_remaining()>1.:
						game.sim.clock=game.sim.player.finish+89.7
				else:
					for c in game.sim.cars.slice(0,2): c.d=game.road.LENGTH-.05
		if game.mode=="finish" and not second:
			if link.names!=["NightOwl","Slipstream"] or link.messages.size()!=2 or game.sim.cars.size()!=14 or game.sim.cars[3].v<1.:
				print("ROOM FAILED ",link.names,link.messages,game.sim.cars.size())
				quit(1)
				return
			print("ROUTE ",link.stats.summary()," ",link.stats.diagnosis)
			if link.test_loopback and not link.relay.direct.ready:
				print("DIRECT FAILED ",link.relay.direct.remote!=""," ",link.relay.direct.last_seq," ",link.relay.direct.seq)
				quit(1)
				return
			print("ROOM PASS ",link.names," 12 AI ",game.sim.cars[3].v," chat ",link.messages)
			if online and OS.get_cmdline_user_args().has("fallback"):
				link.relay.direct.close()
				link.relay.direct.ready=false
			second=true
			driven=false
			damaged=false
			if host:
				if online:
					for wait_tick in 450:
						if link.final_received: break
						await physics_frame
					if not link.final_received:
						print("NO RESULT ACK")
						quit(1)
						return
				await create_timer(.4).timeout
				link.circuit=2
				link.bots=3
				link.advertise()
				link.launch()
				link.handle(5,[9999,0,0,0,1])
				assert(link.ack==0)
			continue
		if game.mode=="finish" and link.round_id==2:
			# LAN guest may acknowledge finish before the host observes its own finish frame.
			var early_ack=host and not online and link.messages.size()==3 and link.messages[-1][1]=="Results received"
			if game.sim.cars.size()!=5 or game.track_id!=2 or (link.messages.size()!=2 and not early_ack):
				print("REMATCH FAILED ",game.sim.cars.size()," ",game.track_id," ",link.messages)
				quit(1)
				return
			if early_ack: print("Early LAN result ack")
			if timeout_trial:
				var elapsed=game.sim.clock-game.sim.cars[0].finish
				print("Deadline ",elapsed," DNF ",game.sim.cars[1].place==0)
				if absf(elapsed-90.)>.05 or game.sim.cars[1].place!=0:
					quit(1)
					return
			elif game.sim.player.place<=0 or game.sim.cars[0].wear.length()<.1 or game.sim.player.v<10.:
				print("SYNC FAILED ", game.sim.player.place," ",game.sim.player.v," ",game.sim.cars[0].wear)
				quit(1)
				return
			print("REMATCH ROUTE ",link.stats.summary())
			print("DUEL PASS touch=",game.touch.enabled," host=",host," ",game.sim.player.id," place ",game.sim.player.place," speed ",game.sim.player.v," wear ",game.sim.cars[0].wear)
			assert(timeout_trial or game.sim.player.place>0 and game.sim.cars[0].wear.length()>.1)
			if host:
				for wait_tick in 600:
					if (online and link.final_received) or (not online and link.messages.size()>2): break
					await physics_frame
				if (online and not link.final_received) or (not online and link.messages.size()<3):
					print("RESULT CONFIRMATION TIMEOUT")
					quit(1)
					return
			else:
				if not online: link.post("Results received")
				await create_timer(2.).timeout
			link.shutdown()
			for p in game.sound.get_children(): p.stop()
			await create_timer(.18).timeout
			quit()
			return
	print("TIMEOUT ",game.mode," ",link.message)
	quit(1)
