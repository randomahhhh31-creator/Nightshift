extends SceneTree
# A simulated controller flies the real input path: events, dead zone, curve, flight computer.
class Held extends "res://flight/pilot.gd":
	func pads(): return [0]
var ok=true
var g
var p
var j
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func axis(i,v):
	var e=InputEventJoypadMotion.new()
	e.axis=i
	e.axis_value=v
	Input.parse_input_event(e)
func button(i,on):
	var e=InputEventJoypadButton.new()
	e.button_index=i
	e.pressed=on
	e.pressure=float(on)
	Input.parse_input_event(e)
func still():
	for i in 6: axis(i,0.)
	for i in [9,10,13,14]: button(i,false)
func fresh():
	still()
	g.arena.revive(j)
	j.position=Vector3(0,2600,3000)
	j.linear_velocity=Vector3.FORWARD*215.
	p.spawn_reset(j)
	p.dry=1.
	for i in 40: await physics_frame
# Turn rates seen by the pilot: x nose up, y nose left, z roll left
func rates(): return j.basis.inverse()*j.angular_velocity
func hold(n):
	var top=Vector3.ZERO
	for i in n:
		await physics_frame
		var r=rates()
		for k in 3:
			if absf(r[k])>absf(top[k]): top[k]=r[k]
	return top
func run():
	g=preload("res://main.tscn").instantiate()
	g.pilot=Held.new()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.safe=true
	g.sams=false
	g.arena.active_ai=false
	p=g.pilot
	j=g.player
	await fresh()
	axis(3,-1.) # Right stick up
	var r=await hold(40)
	check(p.using_pad and p.manual_mode,"the stick takes over from the mouse aim")
	check(r.x>.2 and absf(r.y)<.06 and absf(r.z)<.1,"stick up raises the nose only: pitch %.2f yaw %.2f roll %.2f rad/s"%[r.x,r.y,r.z])
	await fresh()
	axis(2,1.) # Right stick right
	r=await hold(40)
	check(r.z<-1.5 and absf(j.manual.x)<.01 and absf(j.manual.y)<.01,"stick right rolls right only: pitch %.2f yaw %.2f roll %.2f rad/s"%[r.x,r.y,r.z])
	await fresh()
	axis(2,.8)
	axis(3,-.8)
	r=await hold(30)
	check(r.z<-.7 and r.x>.12 and j.manual.y==0.,"both together: pitch %.2f roll %.2f, no yaw input"%[r.x,r.z])
	await fresh()
	axis(3,-1.)
	axis(2,.14)
	await hold(20)
	check(j.manual.x>.9 and j.manual.z==0.,"a slightly crooked pull does not roll")
	axis(3,-.09)
	axis(2,.06)
	await hold(30)
	check(j.manual==Vector3.ZERO,"a worn stick at rest does nothing")
	await fresh()
	button(9,true)
	r=await hold(40)
	check(r.y>.05 and j.manual.distance_to(Vector3(0,1,0))<.01,"LB yaws left %.2f rad/s"%r.y)
	button(9,false)
	await hold(40)
	button(10,true)
	r=await hold(40)
	check(r.y<-.05 and j.manual.distance_to(Vector3(0,-1,0))<.01,"RB yaws right %.2f rad/s"%r.y)
	button(10,false)
	var had=g.arena.decoys.duplicate()
	button(13,true)
	await hold(5)
	button(13,false)
	check(g.arena.decoys==[had[0]-1,had[1]],"D-pad left drops a flare")
	button(14,true)
	await hold(5)
	button(14,false)
	check(g.arena.decoys==[had[0]-1,had[1]-1],"D-pad right drops chaff")
	# Pitch inversion
	await fresh()
	p.controls.invert_stick=true
	axis(3,1.)
	r=await hold(30)
	check(r.x>.2,"inverted: stick back raises the nose")
	p.controls.invert_stick=false
	# From stick to mouse in a hard banked pull. The aim starts at the nose, so nothing jumps.
	await fresh()
	axis(2,.7)
	axis(3,-.9)
	await hold(35)
	still()
	await process_frame
	var nose=-j.basis.z
	var view=-p.rig.z
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	p.using_pad=false
	p.set_manual(g,false)
	check(p.aim.angle_to(nose)<.02,"back to mouse: the aim starts at the nose")
	var kick=0.
	var jump=0.
	var last=rates()
	for i in 60:
		await physics_frame
		await process_frame
		kick=maxf(kick,(rates()-last).length()*60.)
		last=rates()
		jump=maxf(jump,view.angle_to(-p.rig.z))
		view=-p.rig.z
	check(jump<.09,"the view turns at most %.1f deg in a frame"%rad_to_deg(jump))
	check(kick<22.,"strongest kick %.1f rad/s2"%kick)
	# Assisted pad: the left stick moves the aim and the right stick still overrides one axis.
	await fresh()
	p.pad_manual=false
	axis(0,1.)
	await hold(60)
	var turned=Vector3.FORWARD.signed_angle_to(p.aim,Vector3.UP)
	check(not p.manual_mode and turned<-.3,"assisted: the left stick moves the aim right %.0f deg"%rad_to_deg(-turned))
	axis(0,0.)
	axis(2,-1.)
	r=await hold(20)
	check(r.z>1.,"assisted: the right stick still rolls, %.1f rad/s"%r.z)
	still()
	await hold(300) # The aim is a quarter turn away
	check((-j.basis.z).angle_to(p.aim)<.25 and j.manual==Vector3.ZERO,"and the instructor comes back to the aim, %.0f deg left"%rad_to_deg((-j.basis.z).angle_to(p.aim)))
	quit(0 if ok else 1)
