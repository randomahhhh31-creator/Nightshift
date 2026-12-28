extends SceneTree
func _initialize(): call_deferred("run")
func run():
	if not "/logs/" in OS.get_user_data_dir().replace("\\","/") or not "--friends-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	var host=preload("res://main.tscn").instantiate()
	var guest=preload("res://main.tscn").instantiate()
	root.add_child(host)
	var second=SubViewport.new()
	second.own_world_3d=true
	root.add_child(second)
	second.add_child(guest)
	for game in [host,guest]:
		game.toggle()
		game.sams=false
		var p=game.pilots
		p.nick="QA"+str(randi_range(10000,99999))
		p.http.timeout=10
		p.http.request_completed.connect(p.received)
		p.online=p.identity.start("user://qa"+str(game.get_instance_id()))
	var a=host.pilots.friends
	var b=guest.pilots.friends
	var stage=0
	var joined=0
	for i in 850:
		await create_timer(.1).timeout
		if stage==0 and a.owner and b.owner:
			a.action(b.owner,"add")
			stage=1
		if stage==1 and b.contacts.get(a.owner)=="incoming":
			b.action(a.owner,"add")
			stage=2
		if stage==2 and a.contacts.get(b.owner)=="friend" and b.contacts.get(a.owner)=="friend" and a.people.has(b.owner):
			a.send_invite(b.owner)
			stage=3
		if stage==3 and b.invite:
			b.accept()
			stage=4
		if stage==4 and guest.net.joined and host.net.joined:
			joined+=1
			if joined>62:
				print("Direct ",host.net.metrics()," / ",guest.net.metrics())
				stage=5
				break
		if i%100==10: print("stage ",stage," ",host.net.status," ",guest.net.status," ",a.notice)
	print("Invite stages ",stage)
	if a.owner and b.owner:
		a.action(b.owner,"remove")
		await create_timer(3.).timeout
	quit(0 if stage==5 else 1)
