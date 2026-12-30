extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.solo(true)
	var jet=g.player
	for i in 60: await physics_frame
	for attempt in 2:
		jet.position.y=g.terrain.ground(jet.position.x,jet.position.z)+7.
		jet.linear_velocity=Vector3.DOWN*80.
		for i in 60:
			await physics_frame
			if not jet.visible: break
		print("Impact ",jet.deaths," contacts ",jet.get_contact_count())
		if jet.visible or jet.deaths!=attempt+1:
			quit(1)
			return
		for i in 620: await physics_frame
		print("Recovered ",jet.visible," deaths ",jet.deaths," hp ",jet.hp," altitude ",jet.position.y," speed ",jet.speed)
		if not jet.visible or jet.deaths!=attempt+1 or jet.hp!=100 or jet.position.y<900. or jet.speed<130.:
			quit(1)
			return
	quit(0)
