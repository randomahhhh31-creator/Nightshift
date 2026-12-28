extends SceneTree
# Camera settings survive a save. The direct flight camera never jumps, whatever the aircraft does,
# and keeps the horizon level away from the vertical.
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
	p.manual_mode=true
	p.initialized=false
	var prior=Vector3.UP
	var peak=0.
	var tilt=0.
	for i in 1500:
		# Slow loops with quick rolls, then a level turn.
		g.player.rotation=Vector3(i*.01,0.,i*.017) if i<900 else Vector3(.3,-(i-900)*.02,i*.03)
		g.player.reset_physics_interpolation()
		p.camera(g,1./60.)
		if i<900 or i>960: peak=maxf(peak,prior.angle_to(p.camera_up))
		prior=p.camera_up
		if i>1000: tilt=maxf(tilt,absf(g.cam.global_basis.x.y))
		ok=ok and g.cam.global_transform.is_finite()
	print("Camera ",ok," peak up delta deg ",rad_to_deg(peak)," lean in a level turn ",tilt)
	quit(0 if ok and peak<.12 and tilt<.03 else 1)
