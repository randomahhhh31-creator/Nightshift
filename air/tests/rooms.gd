extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var host=preload("res://main.tscn").instantiate()
	var guest=preload("res://main.tscn").instantiate()
	root.add_child(host)
	var second=SubViewport.new()
	second.own_world_3d=true
	root.add_child(second)
	second.add_child(guest)
	var online="--relay" in OS.get_cmdline_user_args()
	host.net.open(host,true,online)
	guest.net.open(guest,false,online,host.net.code)
	host.sams=false
	var joined_at=-1
	var peak=0.
	var respawned=false
	for i in 2100:
		await physics_frame
		if not guest.net.joined: continue
		if joined_at<0: joined_at=i
		var age=i-joined_at
		var j=host.actors[1]
		if age==10:
			var attempts=PackedFloat32Array([0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.])
			host.net.receive(host.net.slots.keys()[0],7,attempts)
			if j.kills!=0 or host.player.kills!=0: break
		if age==15: guest.pilot.heading=.12
		if age>35 and age<66: guest.action("fire")
		if age==100: guest.action("chaff")
		if age==220:
			print("ROOM ",guest.net.status," shots ",host.net.remote_fire," ammo ",guest.arena.ammo," chaff ",guest.arena.decoys," peak ",peak)
			if host.net.remote_fire<2 or guest.arena.decoys[1]!=9 or guest.arena.ammo[0]>=guest.player.stores.room(0) or j.aim.x>=-.08: break
			host.arena.damage(j,120.,host.player)
		if age>60 and age<190: peak=maxf(peak,j.position.distance_to(guest.player.position))
		if age==290 and (guest.player.visible or guest.actors[0].kills!=1): break
		if age>790: # A player watches the wreck for tuning/camera.tres death_seconds
			respawned=guest.player.visible and guest.player.deaths==1 and guest.actors[0].kills==1
			break
	var passed=respawned and peak<32.
	print("ROOM TEST ",passed," joined ",joined_at," max error ",peak)
	quit(0 if passed else 1)
