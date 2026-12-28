extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.safe=true
	g.sams=false
	var p=g.pilot
	var j=g.player
	p.sensitivity=1.
	for i in 20: await physics_frame
	p.aim_motion(Vector2(340,-50))
	var aim=Vector3.FORWARD.rotated(Vector3.RIGHT,.0875).rotated(Vector3.UP,-.595)
	for i in 300: await physics_frame
	var error=rad_to_deg((-j.basis.z).angle_to(aim))
	print("Mouse flight error at 5 seconds ",error)
	var ok=error<6.
	for i in 360:
		p.aim_motion(Vector2(16.,0.))
		await physics_frame
		if j.aim.dot(-j.basis.z)<-.025: ok=false
	print("Sustained cursor deflection ",ok)
	quit(0 if ok else 1)
