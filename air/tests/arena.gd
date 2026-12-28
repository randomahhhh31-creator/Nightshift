extends SceneTree
var failed=false
func check(value,label):
	print("PASS " if value else "FAIL ",label)
	if not value: failed=true
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.sams=false
	g.arena.tactics.skill=0 # A target that does not dodge. dogfight.gd covers the rest.
	var a=g.arena
	var p=g.player
	var ai=g.actors[1]
	g.refit(ai,0) # The heavier Warden survives one missile
	for i in 100: await physics_frame
	check(a.selected==ai,"default selection")
	var mask=PhysicsRayQueryParameters3D.create(Vector3(5630,5000,-6100),Vector3(5630,-50,-6100))
	var hit=g.get_world_3d().direct_space_state.intersect_ray(mask)
	check(hit and absf(hit.position.y-g.terrain.ground(5630,-6100))<100.,"terrain contact")
	g.action("weapon")
	for i in 60: await physics_frame
	print("lock ",a.lock," density ",a.vis)
	g.action("fire")
	check(a.ammo[1]==7,"heat launch")
	for i in 210: await physics_frame
	check(ai.deaths==1 and p.kills==1,"air intercept, hull %.0f shots %s parts %s"%[ai.hp,a.shots.map(func(s): return [s.kind,s.life,s.target!=null,s.node.position.distance_to(ai.position)]),ai.hull.part])
	for i in 240: await physics_frame
	check(ai.visible and ai.hp>0,"air respawn")
	var site=a.sites[0]
	var bomb=a.shots.size()
	a.launch(p,3,null,Vector3.DOWN)
	var s=a.shots[bomb]
	s.node.position=site.position+Vector3.UP*110
	s.v=Vector3.DOWN*80
	for i in 100: await physics_frame
	check(not site.visible,"bomb splash")
	a.launch(ai,2,p,-ai.basis.z)
	var threat=a.shots.back()
	g.action("chaff")
	await physics_frame
	await physics_frame
	check(threat.target==null and a.decoys[1]==9,"chaff")
	a.launch(ai,1,p,-ai.basis.z)
	threat=a.shots.back()
	g.action("flare")
	await physics_frame
	await physics_frame
	check(threat.target==null,"flare")
	a.revive(site)
	for i in 6:
		a.launch(p,0,null,Vector3.FORWARD)
		s=a.shots.back()
		s.node.position=site.position+Vector3.BACK*37
		a.step_shot(s,1./60.)
	check(not site.visible,"cannon sweep")
	a.damage(p,150.,ai)
	for i in 255: await physics_frame
	check(p.visible and p.hp==100. and p.deaths==1,"player respawn")
	g.duration=g.scenario+.02
	for i in 5: await physics_frame
	check(a.ended,"match clock")
	g.restart()
	check(not a.ended and p.kills==0 and p.deaths==0,"restart")
	g.toggle()
	g.panel.save_preset()
	p.tune.lift=1.
	g.panel.load_preset()
	check(p.tune.lift==4.7,"preset reload")
	g.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
