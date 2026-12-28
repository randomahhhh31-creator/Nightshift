extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var jets=[]
	for bank in [4.5,7.,10.,14.,18.]:
		for level in [1.5,3.,5.]:
			for yaw in [2.5,4.]:
				for drag in [false,true]:
					var j=preload("res://flight/jet.gd").new()
					j.position=Vector3(0,2200,0)
					j.linear_velocity=Vector3.FORWARD*182.
					j.throttle=.68
					j.bank_gain=bank
					j.vertical_gain=level
					j.yaw_gain=yaw
					j.upstream_drag=drag
					j.collision_mask=0
					j.collision_layer=0
					root.add_child(j)
					jets.append(j)
	for i in 720:
		for j in jets: j.aim=Vector3.FORWARD.rotated(Vector3.UP,-i*.21/60.)
		await physics_frame
	for j in jets:
		var err=rad_to_deg((-j.basis.z).angle_to(j.aim))
		print("TURN %.3f %.1f %.1f %.1f %s err %.2f dh %.1f climb %.1f v %.1f"%[err+absf(j.position.y-2200.)*.05+absf(j.linear_velocity.y)*.3,j.bank_gain,j.vertical_gain,j.yaw_gain,j.upstream_drag,err,j.position.y-2200.,j.linear_velocity.y,j.speed])
	quit()
