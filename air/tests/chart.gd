extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var jets=[]
	var ok=true
	for test in [[.6,0],[.8,0],[.6,11.6],[.8,13.3],[.9,13.4],[.8,17.]]:
		var j=preload("res://flight/jet.gd").new()
		j.position=Vector3(jets.size()*9000,4572,0)
		j.throttle=1.3
		j.linear_velocity=Vector3.FORWARD*322.25*test[0]
		root.add_child(j)
		jets.append([j,test[1],j.speed,0.,0.])
	for i in 1620:
		for d in jets:
			var j=d[0]
			j.aim=Vector3.FORWARD.rotated(Vector3.UP,-deg_to_rad(d[1])*i/60.)
			if i==419: d[2]=j.speed;d[3]=j.position.y
			if i>=420: d[4]+=j.turn_rate/1200.
		for x in root.get_children(): if "heat" in x: x.heat=0. # These curves are about thrust. burner.gd covers endurance.
		await physics_frame
	for d in jets:
		var j=d[0]
		var acc=(j.speed-d[2])/20.
		var ps=(j.position.y-d[3]+(j.speed*j.speed-d[2]*d[2])/19.62)/6.096
		print("%.1f rate %.2f speed %.1f -> %.1f h %.0f accel %.2f Ps %.0f"%[d[1],d[4],d[2],j.speed,j.position.y,acc,ps])
		if d[1]==0: ok=ok and acc>2
		elif d[1]>16: ok=ok and ps< -60
		else: ok=ok and absf(d[4]-d[1])<1 and absf(ps)<100 and absf(j.position.y-4572)<140
	quit(0 if ok else 1)
