extends SceneTree
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	var a=g.arena
	var j=g.actors[1]
	var p=g.player
	var ai=a.tactics
	var site=a.sites[0]
	var prev=a.contacts()[0].dir
	for i in 120: await physics_frame
	check(a.contacts().any(func(c): return c.node==site and not c.air),"ground radar")
	check(a.contacts()[0].node==j and prev!=a.contacts()[0].dir,"moving contact")
	a.weapon=2
	a.lock=1.25
	check(a.contacts()[0].locked,"selected lock")
	p.hp=40.
	a.ammo[2]=0
	p.stalled=true
	p.position.y=g.terrain.ground(p.position.x,p.position.z)+50.
	a.update_alerts(.01)
	check(a.alerts.size()==4 and a.warnings>0,"warning dispatch")
	p.position=Vector3(0,1600,0)
	j.position=Vector3(0,1600,1300)
	j.linear_velocity=Vector3.FORWARD*200.
	j.rotation=Vector3.ZERO
	j.speed=200.
	j.stalled=false
	j.set_meta("next",0.)
	ai.skill=0
	ai.step(a,j,.1)
	check(j.get_meta("mode")=="PATROL","passive")
	ai.skill=3
	for i in 14: ai.step(a,j,.1)
	check(a.shots.any(func(s): return s.owner==j and s.target==p),"acquire and launch")
	j.position.z=200.
	ai.step(a,j,.1)
	check(j.get_meta("mode")=="GUNS" and a.shots.any(func(s): return s.owner==j and s.kind==0),"gun attack "+j.get_meta("mode"))
	j.linear_velocity=Vector3.FORWARD*120.
	j.speed=120.
	j.position.z=700.
	ai.step(a,j,.1)
	check(j.get_meta("mode")=="EXTEND","regain speed")
	j.linear_velocity=Vector3.FORWARD*200.
	j.speed=200.
	g.scenario+=5.
	j.position.z=1300.
	ai.step(a,j,.1)
	check(j.get_meta("mode")=="ACQUIRE","reengage")
	a.launch(p,2,j,Vector3.BACK)
	a.shots.back().life=2.
	ai.step(a,j,.1)
	check(j.get_meta("mode")=="EVADE" and j.get_meta("defenses")<5,"countermeasures")
	j.stalled=true
	ai.step(a,j,.1)
	check(j.get_meta("mode")=="RECOVER","recovery")
	j.position.y=g.terrain.ground(j.position.x,j.position.z)+65.
	ai.step(a,j,.1)
	check(j.get_meta("mode")=="CLIMB","avoidance")
	quit(0 if ok else 1)
