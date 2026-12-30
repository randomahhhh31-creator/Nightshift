extends SceneTree
# Flying by hand against the mouse: the aim travels with the nose, also in free look and while vectoring. The
# flip goes all the way round, and vectoring locks itself where it would break the g limit.
const Jet=preload("res://flight/jet.gd")
var ok=true
var g
var p
var j
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func deg(a,b): return rad_to_deg(a.angle_to(b))
func key(code,down):
	var e=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	Input.parse_input_event(e)
func steps(n):
	for i in n:
		await physics_frame
		await process_frame
func fresh(id,v):
	if j.frame_id!=id:
		g.airframe=id
		j.set_meta("frame",id)
	g.arena.revive(j)
	j.position=Vector3(0,3000,3000)
	j.linear_velocity=Vector3.FORWARD*v
	j.reset_physics_interpolation()
	p.spawn_reset(j)
	p.light(g,true)
	await steps(3)
# Holds keys until the nose has turned this far. Returns seconds, longest stop and the g reached.
func turn(keys,want,limit):
	for k in keys: key(k,true)
	var was=-j.basis.z
	var sum=0.
	var t=0
	var stop=0.
	var worst=0.
	var pause=0.
	while sum<want and t<limit*60:
		await steps(1)
		t+=1
		var step=was.signed_angle_to(-j.basis.z,j.basis.x)
		was=-j.basis.z
		sum+=step
		if t>40: pause=pause+1./60. if step<.006 else 0.
		stop=maxf(stop,pause)
		worst=maxf(worst,absf(j.gs))
	for k in keys: key(k,false)
	return [t/60.,stop,worst,sum]
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.solo(true)
	g.safe=true
	g.sams=false
	g.arena.active_ai=false
	p=g.pilot
	j=g.player
	# Pull up, let go: the nose stays where it was left.
	for c in [[KEY_W,"up"],[KEY_S,"down"],[KEY_Q,"left"]]:
		await fresh(0,215.)
		key(c[0],true)
		await steps(70)
		key(c[0],false)
		await steps(20)
		var left_at=-j.basis.z
		var turned=deg(left_at,Vector3.FORWARD)
		await steps(100)
		check(turned>(12. if c[0]!=KEY_Q else 4.) and deg(-j.basis.z,left_at)<4.,"nose %s %.0f deg, let go: moved %.1f deg in 1.7 s"%[c[1],turned,deg(-j.basis.z,left_at)])
	# A pull toward an aim that is still ahead does not lose it.
	await fresh(0,215.)
	p.aim=Vector3.FORWARD.rotated(Vector3.UP,-1.1)
	await steps(70)
	var goal=p.aim
	key(KEY_W,true)
	await steps(20)
	key(KEY_W,false)
	await steps(240)
	check(deg(p.aim,goal)<3. and deg(-j.basis.z,goal)<4.,"a pull in a turn keeps the aim, off by %.1f deg"%deg(p.aim,goal))
	# Free look: the aim, and so the view, goes with the aircraft, also when it only rolls.
	await fresh(0,215.)
	key(KEY_ALT,true)
	await steps(2)
	p.aim_motion(Vector2(200,30))
	check(p.free and p.orbit.length()>1. and deg(p.aim,-j.basis.z)<3.,"free look turns the view, not the aim")
	key(KEY_W,true)
	await steps(90)
	check(deg(-j.basis.z,Vector3.FORWARD)>20. and deg(p.aim,-j.basis.z)<4.,"the aim goes with the nose in free look")
	key(KEY_W,false)
	await steps(40)
	var kept=-j.basis.z
	key(KEY_ALT,false)
	await steps(60)
	check(deg(-j.basis.z,kept)<4. and p.orbit.length()<.1,"back from free look without a turn")
	# Several turns of free look, then let go: the view takes the short way, not every turn backwards.
	key(KEY_ALT,true)
	await steps(2)
	for i in 40:
		p.aim_motion(Vector2(110,0))
		await steps(3)
	await steps(60)
	key(KEY_ALT,false)
	var turned=0.
	var last=-p.rig.z
	for i in 120:
		await steps(1)
		turned+=deg(last,-p.rig.z)
		last=-p.rig.z
	check(turned<200. and deg(last,p.aim)<6.,"after many turns of free look the view comes back directly, %.0f deg"%turned)
	# Free look over the top: no jump of the picture.
	await fresh(0,240.)
	key(KEY_ALT,true)
	await steps(2)
	p.aim_motion(Vector2(120,-60))
	key(KEY_W,true)
	await steps(40)
	var look=g.cam.global_basis
	var jump=0.
	for i in 660:
		await steps(1)
		jump=maxf(jump,maxf(deg(look.z,g.cam.global_basis.z),deg(look.y,g.cam.global_basis.y)))
		look=g.cam.global_basis
	key(KEY_W,false)
	key(KEY_ALT,false)
	check(jump<12.,"a loop in free look: the view never jumps more than %.1f deg"%jump)
	# Mouse straight up and over, slow: as quick as with the stick.
	await fresh(0,100.)
	var ways=[]
	for by_mouse in [false,true]:
		await fresh(0,100.)
		j.basis=Basis(Vector3.RIGHT,PI*.5)
		j.linear_velocity=Vector3.UP*100.
		j.reset_physics_interpolation()
		p.spawn_reset(j)
		var was=-j.basis.z
		var sum=0.
		var t=0
		if not by_mouse: key(KEY_W,true)
		while sum<PI*.5 and t<1200:
			if by_mouse: p.aim=(Basis(j.basis.x.normalized(),1.6)*-j.basis.z).normalized()
			await steps(1)
			t+=1
			sum+=was.signed_angle_to(-j.basis.z,j.basis.x)
			was=-j.basis.z
		key(KEY_W,false)
		ways.append(t/60.)
	check(ways[1]<ways[0]*1.25 and ways[1]<7.,"from straight up at 360 km/h over the top: stick %.1f s, mouse %.1f s"%ways)
	# The flip, from level at three speeds, with Space and W held.
	for id in [3,5]:
		for v in [100.,140.,165.]:
			await fresh(id,v)
			var r=await turn([KEY_SPACE,KEY_W],TAU,14)
			await steps(30)
			var there=-j.basis.z
			await steps(60)
			check(r[3]>=TAU and r[0]<7. and r[1]<.1 and r[2]<j.tune.max_g*1.15,"%s flips from %.0f km/h in %.1f s, longest stop %.2f s, %.1f g"%[j.frame.title,v*3.6,r[0],r[1],r[2]])
			check(deg(p.aim,-j.basis.z)<14. and deg(there,-j.basis.z)<14.,"  the aim stayed with it, nose moved %.0f deg afterwards"%deg(there,-j.basis.z))
		# Half of it: stick released, nozzles still held. The nose stays high instead of going back to the mouse.
		await fresh(id,140.)
		key(KEY_SPACE,true)
		await turn([KEY_W],PI*.5,8)
		await steps(60)
		var tip=rad_to_deg(asin(-j.basis.z.y))
		check(tip>45. and deg(p.aim,-j.basis.z)<40.,"  stick released pointing up: nose %.0f deg high a second later, aim %.0f deg from it"%[tip,deg(p.aim,-j.basis.z)])
		key(KEY_SPACE,false)
		# Too fast: ordinary flying, and the screen says why.
		await fresh(id,280.)
		key(KEY_SPACE,true)
		key(KEY_W,true)
		await steps(30)
		var said=g.arena.alerts.any(func(s): return s.begins_with("TVC LOCKED"))
		var steep=0.
		var g_top=0.
		for i in 40:
			await steps(1)
			steep=maxf(steep,rad_to_deg(j.aoa))
			g_top=maxf(g_top,j.gs)
		check(j.hand_locked() and said and steep<j.frame.stall and g_top<j.tune.max_g*1.06,"  %.0f km/h: locked, %.1f g, aoa %.0f, says %s"%[j.speed*3.6,g_top,steep,g.arena.alerts.slice(0,1)])
		var unlock=j.hand_speed()
		check(unlock<j.speed and unlock>120. and unlock<230.,"  opens below %.0f km/h"%(unlock*3.6))
		p.light(g,false)
		p.dry=0.
		var t=0
		while j.hand_locked() and t<1500:
			await steps(1)
			t+=1
		check(absf(j.speed/unlock-1.)<.16 and not g.arena.alerts.any(func(s): return s.begins_with("TVC LOCKED")) or t<1500,"  opened at %.0f km/h"%(j.speed*3.6))
		key(KEY_SPACE,false)
		key(KEY_W,false)
	for x in g.audio.get_children(): x.stop()
	print("HANDS ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
