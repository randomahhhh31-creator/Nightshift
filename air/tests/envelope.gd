extends SceneTree
const Jet=preload("res://flight/jet.gd")
func _initialize(): call_deferred("run")
func run():
	var j=Jet.new()
	var ok=true
	for deg in [0,17,18,23,21,19,15]:
		j.warning_state(deg_to_rad(deg),deg_to_rad(22.),200.)
		print("AOA ",deg," warn ",j.buffet," stall ",j.stalled)
		ok=ok and j.buffet==(deg in [18,23,21,19]) and j.stalled==(deg in [23,21])
	j.position.y=11000.
	j.linear_velocity=Vector3.FORWARD*270.
	j.throttle=1.3
	root.add_child(j)
	# The airframe itself. Weapons on pylons cost a little speed until they are fired.
	var loaded=j.stores.burden()
	j.stores.loaded=0
	print("weapon drag ",loaded," clean ",j.stores.burden())
	ok=ok and loaded>0. and is_zero_approx(j.stores.burden())
	for i in 18000:
		for x in root.get_children(): if "heat" in x: x.heat=0. # Thrust only, burner.gd covers endurance
		await physics_frame
		if i%3600==3599: print("alt %.0f true speed %.1f mach %.2f"%[j.position.y,j.speed,j.mach])
	ok=ok and absf(j.mach-j.frame.dash)<.08
	j.queue_free()
	for x in root.get_children(): if "heat" in x: x.heat=0. # Thrust only, burner.gd covers endurance
	await physics_frame
	for v in [155,205,250]:
		var t=Jet.new()
		t.position.y=2200.
		t.linear_velocity=Vector3.FORWARD*float(v)
		t.throttle=1.3
		root.add_child(t)
		for i in 1200:
			t.aim=Vector3.FORWARD.rotated(Vector3.UP,-.26*i/60.)
			for x in root.get_children(): if "heat" in x: x.heat=0. # Thrust only, burner.gd covers endurance
			await physics_frame
		print("turn entry ",v," final %.1f rate %.2f deg/s height %.0f"%[t.speed,t.turn_rate,t.position.y])
		ok=ok and t.turn_rate>10 and t.position.y>1950.
		t.queue_free()
		for x in root.get_children(): if "heat" in x: x.heat=0. # Thrust only, burner.gd covers endurance
		await physics_frame
	quit(0 if ok else 1)
