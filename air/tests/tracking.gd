extends SceneTree
# The aim ring while the camera tracks a target, and when tracking ends: it glides, never jumps and never
# lands in a corner of the screen. The mouse keeps its directions meanwhile.
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.solo(false)
	g.safe=true
	g.sams=false
	var a=g.arena
	a.active_ai=false
	var p=g.pilot
	var j=g.player
	for i in 5: await physics_frame
	g.set_physics_process(false)
	for x in g.actors: x.freeze=true
	j.position=Vector3(0,2500,0)
	j.basis=Basis.IDENTITY
	j.reset_physics_interpolation()
	var foe=g.actors[1]
	foe.show()
	foe.position=j.position+Vector3(0,0,-1500)
	foe.reset_physics_interpolation()
	await process_frame
	g.set_process(false)
	a.selected=foe
	var full=g.layout.canvas
	var dt=1./60.
	# A target circling right around, over the top and close by, against aims in every direction, on and off.
	var jump=0.
	var corner=0
	var whip=0.
	var axis=0.
	p.holding=1. # Fire held: the camera is on the target
	var frames=0
	for climb in [0.,.5,-.9,1.3]:
		for ahead in 6:
			p.spawn_reset(j)
			p.point_aim(ahead*TAU/6.,climb)
			for i in 40: p.camera(g,dt)
			var was=null
			var cam=g.cam.global_basis
			var hand=p.hand
			for i in 400:
				if i in [20,150,200,330]: p.toggle_lock(g)
				var t=i*.035
				foe.position=j.position+Vector3(sin(t),.9*sin(t*1.7),cos(t)).normalized()*600.
				foe.reset_physics_interpolation()
				p.aim=p.aim.rotated(Vector3.UP,.006)
				p.camera(g,dt)
				var spot=p.mark_at[0]
				var off=((spot-full*.5)/(full*.5)).abs()
				if off.x>.85 and off.y>.8: corner+=1
				if was!=null: jump=maxf(jump,spot.distance_to(was))
				whip=maxf(whip,(-cam.z).angle_to(-g.cam.global_basis.z)/dt)
				axis=maxf(axis,hand.y.angle_to(p.swing(p.hand,-hand.z,1.).y)/dt)
				was=spot
				cam=g.cam.global_basis
				hand=p.hand
				frames+=1
	check(corner==0,"%d frames, never in a corner"%frames)
	check(jump<75.,"largest step of the ring in one frame %.0f px"%jump)
	check(whip<5.5,"camera never faster than %.0f deg/s"%rad_to_deg(whip))
	check(axis<9.5,"mouse directions turn at most %.0f deg/s"%rad_to_deg(axis))
	# Mouse to the right moves the aim right on the screen while the camera is on a target.
	p.spawn_reset(j)
	foe.position=j.position+Vector3(100,50,-900)
	foe.reset_physics_interpolation()
	p.camera(g,dt)
	p.toggle_lock(g)
	for i in 90: p.camera(g,dt)
	var right_of=func():
		var at=g.cam.global_basis.transposed()*p.aim
		return (at.x/-at.z)/(tan(deg_to_rad(g.cam.fov)*.5)*g.view.size.x/g.view.size.y)
	var from=right_of.call()
	for i in 30:
		p.aim_motion(Vector2(12,0))
		p.camera(g,dt)
	var seen_at=g.cam.global_basis.transposed()*p.aim
	var in_view=(seen_at.x/(-seen_at.z))/(tan(deg_to_rad(g.cam.fov)*.5)*g.view.size.x/g.view.size.y)
	check(seen_at.z<0. and in_view>from+.2,"mouse right moves the aim right on the screen, with no limit, from %.2f to %.2f"%[from,in_view])
	# Coming back from the menu or another window.
	var before=p.aim
	p.mouse_from=Time.get_ticks_msec()+60
	var e=InputEventMouseMotion.new()
	e.relative=Vector2(900,-500)
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	p.event(g,e)
	check(p.aim==before,"a jump of the mouse on coming back is ignored")
	print("TRACKING ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
