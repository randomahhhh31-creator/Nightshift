extends SceneTree
# A shot-down player is told who did it and with what, and the camera stays with the wreck.
# death.gd -- shots saves pictures when there is a window.
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.solo(false)
	g.sams=false
	var a=g.arena
	a.active_ai=false
	var j=g.player
	var foe=g.actors[1]
	for i in 5: await physics_frame
	foe.show()
	foe.freeze=true
	j.freeze=false
	g.safe=false
	j.position=Vector3(0,2500,0)
	j.basis=Basis.IDENTITY
	j.linear_velocity=Vector3.FORWARD*220.
	j.reset_physics_interpolation()
	foe.position=j.position+Vector3(400,100,1800)
	foe.look_at(j.position)
	a.launch(foe,2,j,foe.position.direction_to(j.position))
	for i in 900:
		await physics_frame
		if not j.visible: break
	check(not j.visible,"the missile brought the player down")
	var d=j.get_meta("death",{})
	check(d.get("by",-1)==1 and d.get("weapon","")!="" and d.get("range",0.)>500.,"killer, weapon and range are kept: %s"%str(d))
	check(a.cooldown.get(j,0.)>6.,"long enough to watch, %.1f s"%a.cooldown.get(j,0.))
	var seen=[]
	var near=0.
	var shots="shots" in OS.get_cmdline_user_args()
	for i in 440:
		await process_frame
		await physics_frame
		if j.visible: break
		var wreck=j.get_meta("wreck")
		if not is_instance_valid(wreck): break
		var to=wreck.main.global_position-g.cam.global_position
		if i>2: near=maxf(near,(-g.cam.global_basis.z).angle_to(to))
		if i%110==60:
			seen.append(to.normalized())
			if shots:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg("res://logs/death_%d.jpg"%seen.size())
	check(near<.3,"the wreck stays in the picture, at most %d deg off"%int(rad_to_deg(near)))
	check(seen.size()>1 and seen[0].angle_to(seen[1])>.4,"the angle changes")
	for i in 900:
		await physics_frame
		if j.visible: break
	await process_frame
	check(j.visible and not j.has_meta("struck"),"back in a new aircraft")
	print("DEATH ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
