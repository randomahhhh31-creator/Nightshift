extends SceneTree
# The target key takes the enemy under the pointer, not the next one in a list.
var ok=true
var g
var a
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func at(yaw,climb,far): return g.player.position+Vector3.FORWARD.rotated(Vector3.RIGHT,deg_to_rad(climb)).rotated(Vector3.UP,deg_to_rad(yaw))*far
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.sams=false
	a=g.arena
	a.active_ai=false
	while g.actors.size()<6: a.bot()
	var foes=g.actors.slice(1)
	for i in 3: await physics_frame
	g.set_physics_process(false)
	for j in g.actors: j.freeze=true
	var p=g.pilot
	g.player.position=Vector3(0,2500,0)
	g.player.basis=Basis.IDENTITY
	g.player.reset_physics_interpolation()
	p.spawn_reset(g.player)
	# Spread from left to right, the last two close together, plus one behind.
	var spots=[[-40,3,1500.],[-12,0,3000.],[14,2,2600.],[16.5,2.5,4200.],[175,0,900.]]
	for i in 5:
		foes[i].show()
		foes[i].position=at(spots[i][0],spots[i][1],spots[i][2])
		foes[i].reset_physics_interpolation()
	for i in 5:
		for before in foes:
			a.selected=before
			a.offered_at=-99.
			p.align_to(g.player.position.direction_to(foes[i].position))
			p.initialized=false
			p.camera(g,.016)
			a.handle("target")
			if a.selected!=foes[i]:
				check(false,"pointing at %d from %d gave %s"%[i,foes.find(before),a.tag(a.selected)])
	check(ok,"takes the enemy pointed at, whoever was selected before")
	# Roughly pointed is enough.
	p.align_to(at(-15,6,1000.)-g.player.position)
	a.offered_at=-99.
	a.handle("target")
	check(a.selected==foes[1],"six degrees beside it still takes it")
	# Two in a row: press again for the one behind. Later, or somewhere else, it starts from the pointer.
	p.align_to(g.player.position.direction_to(foes[2].position))
	a.offered_at=-99.
	a.handle("target")
	var first=a.selected
	a.handle("target")
	check(first==foes[2] and a.selected==foes[3],"a second press takes the next nearest")
	g.scenario+=5.
	a.handle("target")
	check(a.selected==foes[2],"a press later on starts at the pointer again")
	p.align_to(g.player.position.direction_to(foes[0].position))
	a.handle("target")
	check(a.selected==foes[0],"pointing elsewhere starts again too")
	a.weapon=1
	a.lock=.5
	g.scenario+=5.
	a.handle("target")
	check(a.selected==foes[0] and a.lock==.5,"taking the same target keeps the lock")
	# Free look points with the middle of the picture.
	p.align_to(Vector3.FORWARD)
	p.free=true
	p.orbit=Vector2(deg_to_rad(175.)*-1.,0.)
	for i in 90: p.camera(g,.05)
	g.scenario+=5.
	a.handle("target")
	check(a.selected==foes[4],"free look takes the one looked at")
	p.free=false
	# An aircraft goes before a launcher on the ground right behind it.
	a.weapon=0
	p.orbit=Vector2.ZERO
	a.sites[0].show()
	a.sites[0].position=at(-12.4,-.4,5000.)
	p.align_to(g.player.position.direction_to(a.sites[0].position))
	p.initialized=false
	p.camera(g,.016)
	g.scenario+=5.
	a.handle("target")
	check(a.selected==foes[1],"aircraft before ground launcher")
	# Friends are never taken.
	g.player.team=0
	for j in foes: j.team=1
	foes[1].team=0
	g.scenario+=5.
	p.align_to(g.player.position.direction_to(foes[1].position))
	a.handle("target")
	check(a.selected!=foes[1],"not a friend")
	print("POINTING ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
