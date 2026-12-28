extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	var p=g.pilot
	p.reset_camera()
	var event=InputEventMouseButton.new()
	event.pressed=true
	event.button_index=4
	p.event(g,event)
	var ok=p.chase_distance==14.5
	p.camera_height=4.
	p.smoothing=8.
	p.fov=59.
	g.panel.save_preset()
	p.reset_camera()
	g.panel.load_preset()
	ok=ok and p.chase_distance==14.5 and p.camera_height==4. and p.smoothing==8. and p.fov==59.
	p.reset_camera()
	g.panel.save_preset()
	g.player.freeze=true
	var prior=Vector3.UP
	var peak=0.
	for i in 721:
		g.player.rotation=Vector3(i*.01,0.,i*.017)
		g.player.reset_physics_interpolation()
		p.camera(g,1./60.)
		peak=maxf(peak,prior.angle_to(p.camera_up))
		prior=p.camera_up
		ok=ok and g.cam.global_transform.is_finite()
	print("Camera ",ok," peak up delta deg ",rad_to_deg(peak))
	quit(0 if ok and peak<.12 else 1)
