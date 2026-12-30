extends SceneTree
# Takeoff, a circuit-free approach and landing by aim and throttle only, then repairs.
const Jet=preload("res://flight/jet.gd")
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.from_runway=true
	var only=Array(OS.get_cmdline_user_args()).filter(func(a): return a.is_valid_int()).map(func(a): return int(a))
	for id in Jet.FRAMES.size():
		if only and not id in only: continue
		g.airframe=id
		g.player.set_meta("frame",id)
		g.solo(true)
		var j=g.player
		var p=g.pilot
		var name=j.frame.title
		var calm=j.pace*maxf(1.,j.frame.stall_speed()/58. if not j.frame.propeller else 1.) # Heavier wings land faster, propellers slower
		for i in 90: await physics_frame
		check(j.visible and j.grounded==3 and j.speed<.5 and j.basis.y.y>.99,name+" sits on its wheels, height %.2f"%(j.position.y-149.08))
		var from=j.position.z
		p.dry=1.
		var lift_at=-1.
		for i in 1800:
			p.tilt=.16 if j.speed>62.*j.pace else 0.
			await physics_frame
			if lift_at<0. and not j.grounded and j.clearance>5.: lift_at=from-j.position.z
			if j.clearance>150.: break
		check(j.visible and lift_at>0. and lift_at<1900.,name+" airborne after %.0f m at %.0f m/s"%[lift_at,j.speed])
		for i in 420:
			if i>200 and not j.gear and j.gear_out<.1: break
			await physics_frame
		check(not j.gear and j.gear_out<.1,name+" gear up by itself")
		# Straight-in approach from three kilometres.
		var touch=Vector3(g.terrain.field.x,149.08,g.terrain.field.y+1150.)
		j.position=touch+Vector3(30,150,2300)
		j.rotation=Vector3.ZERO
		j.linear_velocity=Vector3.FORWARD*98.*calm
		j.angular_velocity=Vector3.ZERO
		j.reset_physics_interpolation()
		p.heading=0.
		p.tilt=-.05
		var sink=0.
		var down=-1
		var was=0.
		for i in 5400:
			var gap=touch-j.position
			var high=j.position.y-151.5
			p.heading=clampf((j.position.x-touch.x)*.0016+j.linear_velocity.x*.004,-.2,.2)
			if down<0:
				var want=-clampf(high*.08,1.7,8.)
				p.tilt=clampf(p.tilt+(want-j.linear_velocity.y)*.0003-(j.linear_velocity.y-was)*.012,-.12,.2)
				was=j.linear_velocity.y
				p.dry=clampf(p.dry+(78.*calm-j.speed)*.004,0.02,.9) if high>4. else .02
			else:
				p.tilt=0.
				p.dry=0.
				p.brake_hold=true
			sink=maxf(sink,j.touchdown)
			await physics_frame
			if down<0 and j.grounded>=2: down=i
			if not j.visible or (down>0 and j.speed<1.): break
		p.brake_hold=false
		check(j.visible and down>0 and j.hp>90. and j.speed<4.,name+" lands with hull %.0f, stops at z %.0f, speed %.1f, touched at %.1f s, sink %.1f"%[j.hp,j.position.z-g.terrain.field.y,j.speed,down/60.,sink])
		if j.visible and j.speed<4.:
			j.hp=40.
			j.hull.part[1]=.3
			j.stores.rounds=j.stores.rounds.map(func(n): return mini(n,5))
			for i in 420: await physics_frame
			check(j.hp>99. and j.hull.part[1]>.99 and g.arena.ammo[0]==j.stores.room(0),name+" repaired and rearmed on the runway")
	print("LANDING ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
