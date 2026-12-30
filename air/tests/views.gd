extends SceneTree
var ok=true
func check(cond,title):
	print("PASS " if cond else "FAIL ",title)
	ok=ok and cond
func _initialize(): call_deferred("run")
func run():
	root.size=Vector2i(1280,720) # A headless window starts square
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	var p=g.pilot
	var j=g.player
	j.freeze=true
	p.reset_camera()
	p.camera(g,.016)
	var dt=1./60.
	var e=InputEventJoypadButton.new()
	e.button_index=JOY_BUTTON_LEFT_STICK
	e.pressed=true
	p.using_pad=true
	p.pad_manual=false
	for i in 20: p.steer_frame(g,dt,Vector3.ZERO,Vector2(.7,-.35))
	check(j.aim.x>.2 and j.aim.y>.08 and j.manual==Vector3.ZERO,"assisted pad moves the aim")
	p.steer_frame(g,dt,Vector3(.5,0,0),Vector2.ZERO)
	check(j.instructor and j.manual.x==.5 and j.manual.y==0.,"assisted pad still takes over one axis")
	p.event(g,e)
	p.steer_frame(g,dt,Vector3(.4,0.,-.7),Vector2(.6,.2))
	check(not j.instructor and j.manual.z<-.5 and j.manual.x>.3 and j.manual.y==0. and p.orbit.x>1.,"direct pad plus look around")
	p.event(g,e)
	p.steer_frame(g,dt,Vector3.ZERO,Vector2.ZERO)
	check(j.instructor and j.aim.dot(-j.basis.z)>.999,"mode release aligns to nose")
	var horizon=0.
	p.manual_mode=true
	p.camera_height=8.
	p.chase_distance=24.
	p.initialized=false
	for i in 720:
		j.rotation=Vector3(sin(i*.012)*1.1,i*.006,i*.05)
		j.reset_physics_interpolation()
		p.camera(g,dt)
		horizon=maxf(horizon,absf(g.cam.global_basis.x.y))
		ok=ok and g.cam.global_basis.y.y>0. and g.cam.global_transform.is_finite()
	print("maximum horizon roll component ",horizon)
	check(horizon<.04 and ok,"upright through rolls and steep dives")
	j.rotation=Vector3.ZERO
	j.reset_physics_interpolation()
	p.manual_mode=false
	p.reset_camera()
	p.spawn_reset(j)
	p.camera(g,dt)
	var seen=[]
	for i in 4:
		p.cycle_view()
		for n in 70: p.camera(g,dt)
		seen.append(roundi(p.distance_now))
	check(seen==[24,34,13,16],"four chase presets")
	p.aim_motion(Vector2(180,-50))
	p.steer_frame(g,dt,Vector3.ZERO,Vector2.ZERO)
	var before=j.aim
	check(before.x>.26 and before.y>.06,"mouse right and up")
	var t=g.arena.selected
	t.position=j.position+Vector3(-900,100,600)
	e.button_index=JOY_BUTTON_RIGHT_STICK
	p.event(g,e)
	e.pressed=false
	p.event(g,e)
	for i in 85: p.camera(g,dt)
	check(p.locked and (-g.cam.global_basis.z).dot(g.cam.position.direction_to(t.position))>.99 and j.aim==before,"track behind without steering")
	var full=Vector2(1280,720)
	var ok_oval=true
	for i in 24:
		p.aim=g.cam.global_basis*Vector3(sin(i*TAU/24.),cos(i*TAU/24.),.3).normalized()
		for n in 90: p.mark(g,dt,false)
		ok_oval=ok_oval and p.mark_at[1] and Rect2(Vector2.ZERO,full).grow(-110.).has_point(p.mark_at[0])
	p.aim=before
	check(ok_oval,"the aim ring stays off the screen edges while tracking")
	t.hide()
	p.camera(g,dt)
	check(not p.locked,"loss of target")
	for i in 80: p.camera(g,dt)
	var finger=InputEventScreenTouch.new()
	finger.position=Vector2(882,267)
	finger.pressed=true
	p.event(g,finger)
	finger.pressed=false
	p.event(g,finger)
	p.steer_frame(g,dt,Vector3.ZERO,Vector2.ZERO)
	var expected=g.cam.project_ray_normal(finger.position*Vector2(g.view.size)/Vector2(1280,720))
	print("tap ",before," -> ",j.aim," ray ",expected)
	check(j.aim.dot(expected)>.99999 and j.aim.x>0. and j.aim.y>0. and not j.aim.is_equal_approx(before),"touch tap projects world ray")
	finger.pressed=true
	finger.position=p.MODE_RECT.get_center()
	p.event(g,finger)
	p.stick=Vector2(-.8,.5)
	p.steer_frame(g,dt,Vector3.ZERO,Vector2.ZERO)
	check(p.touch_manual and not j.instructor and j.manual.z>.7 and j.manual.x>.4,"touch manual")
	g.panel.save_preset()
	p.touch_manual=false
	p.pad_manual=true
	g.panel.load_preset()
	check(p.touch_manual and not p.pad_manual,"independent saved inputs")
	p.touch_manual=false
	p.pad_manual=true
	g.panel.save_preset()
	quit(0 if ok else 1)
