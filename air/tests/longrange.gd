extends SceneTree
# Long range: climb for height, turn partly away after a radar shot, fly across an incoming one early.
var ok=true
var g
var a
var p
var j
var ai
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
# Player at the origin flying north, AI at an offset with a heading and speed.
func place(offset,yaw=0.,speed=200.):
	a.revive(p)
	a.revive(j)
	for s in a.shots: s.node.queue_free()
	a.shots.clear()
	g.scenario+=60.
	p.position=Vector3(0,3000,0)
	p.linear_velocity=Vector3.FORWARD*200.
	p.speed=200.
	j.rotation.y=yaw
	j.position=p.position+offset
	j.linear_velocity=-j.basis.z*speed
	j.speed=speed
	j.set_meta("next",g.scenario)
	j.get_meta("mind").since=g.scenario-9.
func think(n=14):
	for i in n:
		g.scenario+=.1
		ai.step(a,j,.1)
	return ai.label(j)
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.set_physics_process(false)
	a=g.arena
	j=g.actors[1]
	p=g.player
	ai=a.tactics
	for x in [p,j]: x.freeze=true
	ai.skill=3
	place(Vector3(0,0,9000),0.,330.)
	j.stores.empty(1)
	j.stores.empty(2)
	think()
	check(j.aim.y>.05,"climbs on the way in, nose %.2f up"%j.aim.y)
	place(Vector3(0,0,9000))
	think(60)
	var mine=a.shots.filter(func(s): return s.owner==j and s.m and s.m.guidance in [1,2])
	var off=rad_to_deg(j.aim.angle_to(j.position.direction_to(p.position)))
	check(not mine.is_empty(),"fires a radar missile from 9 km")
	check(off>30. and off<60.,"then turns partly away, %d deg off"%int(off))
	for level in [3,2,1]:
		ai.skill=level
		place(Vector3(0,0,9000))
		j.stores.empty(1)
		j.stores.empty(2)
		p.stores.refill()
		var dir=p.position.direction_to(j.position)
		a.launch(p,2,j,dir)
		var shot=a.shots.back()
		shot.v=dir*1100.
		think()
		var across=rad_to_deg(j.aim.angle_to(dir))
		var t=a.seekers.tti(shot,j)
		if level>1: check(ai.label(j)=="DEFENSIVE" and across>65. and across<115.,"level %d flies across a radar missile %.1f s out, %d deg, %s"%[level,t,int(across),ai.label(j)])
		else: check(ai.label(j)!="DEFENSIVE","a cadet does not react yet at %.1f s"%t)
	ai.skill=3
	var mate=a.tactics
	while g.actors.size()<4: a.bot()
	g.scenario+=60.
	for i in g.actors.size(): g.actors[i].team=0 if i<2 else 1
	p.team=0 if p!=g.actors[2] and p!=g.actors[3] else 1
	var side=g.actors.filter(func(x): return x!=j and not a.hostile(j,x))
	var others=g.actors.filter(func(x): return a.hostile(j,x))
	if side.size() and others.size()>1:
		var first=others[0]
		var second=others[1]
		for x in [j,first,second,side[0]]: a.revive(x)
		j.position=Vector3(0,3000,0)
		first.position=Vector3(0,3000,-4000)
		second.position=Vector3(1000,3000,-4600)
		for x in g.actors:
			if x.has_meta("mind"): x.get_meta("mind").foe=null
		check(mate.nearest(a,j,20000.)==first,"takes the nearer enemy when nobody else has it")
		side[0].get_meta("mind").foe=first
		check(mate.nearest(a,j,20000.)==second,"leaves it to the team mate who has it")
	else: print("INFO no team in this mode, sorting not checked")
	quit(0 if ok else 1)
