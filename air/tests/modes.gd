extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var ok=true
	var h=preload("res://main.tscn").instantiate()
	var g=preload("res://main.tscn").instantiate()
	root.add_child(h)
	var v=SubViewport.new()
	v.own_world_3d=true
	root.add_child(v)
	v.add_child(g)
	h.toggle()
	h.solo(true)
	h.scenario=305.
	for i in 35: await physics_frame
	ok=ok and not h.arena.ended and h.arena.targets().all(func(t): return t in h.arena.props) and h.actors[1].freeze and h.actors[1].collision_layer==0
	print("Empty flight ",ok)
	h.toggle()
	g.toggle()
	var direct="--relay" in OS.get_cmdline_user_args()
	h.net.open(h,true,direct)
	g.net.open(g,false,direct,h.net.code)
	for i in 1200:
		if g.net.joined: break
		await physics_frame
	for i in 45: await physics_frame
	ok=ok and h.net.waiting and g.net.waiting and h.scenario==0 and g.player.freeze
	print("Lobby ",ok)
	for mode in [0,1,2,3]:
		h.net.waiting=true
		h.host_ai=bool(mode&1)
		h.host_sams=bool(mode&2)
		h.net.begin_match()
		for i in 18: await physics_frame
		for game in [h,g]:
			var count=game.arena.targets().size()
			print("mode ",mode," targets ",count)
			ok=ok and count==1+(mode&1)+(3 if mode&2 else 0) and not game.player.freeze and not game.net.waiting
	print("Modes ",ok)
	quit(0 if ok else 1)
