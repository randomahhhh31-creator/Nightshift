extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var h=preload("res://main.tscn").instantiate()
	var g=preload("res://main.tscn").instantiate()
	root.add_child(h)
	var other=SubViewport.new()
	other.own_world_3d=true
	root.add_child(other)
	other.add_child(g)
	h.net.open(h,true,false)
	g.net.open(g,false,false,h.net.code)
	for i in 80: await physics_frame
	if not g.net.joined: quit(1); return
	var a=h.arena
	var guest=h.actors[1]
	var site=a.sites[0]
	site.position=guest.position+Vector3(1100,-250,-1800)
	site.set_meta("next",0.)
	for s in a.sites.slice(1): s.hide()
	var found=false
	var warning=false
	var locked=false
	var decoy=false
	for i in 270:
		await physics_frame
		if g.arena.get("targeted"): locked=true
		for shot in a.shots:
			if shot.owner==site and shot.target==guest: found=true
			if shot.owner==site and shot.target==null: decoy=true
		if g.arena.danger and not warning:
			warning=true
			g.action("chaff")
	var radar=g.arena.contacts().any(func(c): return c.node==g.actors[0] and c.air)
	var ok=radar and found and warning and locked and decoy and g.arena.decoys[1]==9 and guest.visible and not h.arena.danger
	print("Guest SAM target ",found," warning ",warning," lock ",locked," chaff ",decoy," pass ",ok)
	quit(0 if ok else 1)
