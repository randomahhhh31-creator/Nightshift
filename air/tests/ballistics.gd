extends SceneTree
# Shell fall, travel time, the lead mark and the HUD drop marks must all agree with real rounds.
var ok=true
var g
var a
var p
var t
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func clear():
	for s in a.shots: s.node.queue_free()
	a.shots.clear()
func setup():
	clear()
	p.position=Vector3(0,3000,0)
	p.basis=Basis.IDENTITY
	p.linear_velocity=Vector3.FORWARD*200.
# Fires at the lead mark for a target that really flies the given path, and counts the hits.
func volley(gap,velocity,accel,where=null):
	var hits=0
	for n in 24:
		setup()
		a.revive(t)
		t.freeze=true
		t.position=p.position+gap
		t.linear_velocity=velocity
		t.accel=accel
		t.hp=100.
		var aim=a.Shot.aim_point(p,t) if where==null else where.call()
		a.launch(p,0,t,p.position.direction_to(aim))
		var s=a.shots.back()
		s.node.position=p.position
		while s in a.shots:
			t.position+=t.linear_velocity/60.
			t.linear_velocity+=accel/60.
			a.step_shot(s,1./60.)
		if t.hp<100.: hits+=1
	return hits/24.
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.set_physics_process(false)
	a=g.arena
	p=g.player
	t=g.actors[1]
	for j in g.actors: j.freeze=true
	for j in g.actors.slice(2): j.visible=false
	var fall={}
	for far in [450.,900.]:
		setup()
		a.launch(p,0,t,Vector3.FORWARD)
		var s=a.shots.back()
		s.node.position=p.position
		s.v=p.linear_velocity+Vector3.FORWARD*p.stores.main_gun().muzzle_speed
		var shooter=p.position
		t.position=Vector3(0,9000,0)
		while shooter.distance_to(s.node.position)<far:
			a.step_shot(s,1./60.)
			shooter+=p.linear_velocity/60.
		fall[far]=3000.-s.node.position.y
		var mark=.5*a.Shot.FALL*pow(far/p.stores.main_gun().muzzle_speed,2.) # What the HUD draws under the nose cross
		check(absf(fall[far]-mark)<1.1,"round falls %.1f m at %d m in %.2f s, HUD mark %.1f m"%[fall[far],far,s.life,mark])
	check(fall[900.]>10.,"the drop is easy to see")
	for c in [["same course",Vector3(0,0,-600),Vector3(0,0,-200),Vector3.ZERO],["crossing",Vector3(0,30,-600),Vector3(210,0,0),Vector3.ZERO],["climbing away",Vector3(80,60,-800),Vector3(30,120,-190),Vector3.ZERO],["6 g turn",Vector3(-60,0,-500),Vector3(-60,0,-200),Vector3(60,0,0)],["head on",Vector3(20,0,-900),Vector3(0,0,220),Vector3.ZERO]]:
		var share=volley(c[1],c[2],c[3])
		check(share>.8,"lead mark hits, %s: %.0f%%"%[c[0],share*100.])
	check(volley(Vector3(0,30,-600),Vector3(210,0,0),Vector3.ZERO,func(): return t.position)<.05,"aiming at the target itself misses a crossing jet")
	# The pull toward the mark is partial, and gone further out.
	setup()
	t.position=p.position+Vector3(0,0,-600)
	t.linear_velocity=p.linear_velocity
	t.accel=Vector3.ZERO
	var mark=p.position.direction_to(a.Shot.aim_point(p,t))
	for c in [[.015,.0044,.006],[.06,.058,.062]]:
		p.basis=Basis.looking_at(mark.rotated(Vector3.UP,c[0]))
		var left=a.Shot.assist(p,t).angle_to(mark)
		check(left>=c[1] and left<=c[2],"aim error of %.0f mrad leaves %.1f"%[c[0]*1000.,left*1000.])
	clear()
	quit(0 if ok else 1)
