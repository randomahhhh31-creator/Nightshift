extends SceneTree
# Mouse aim: no limit from the nose or the screen, a camera that follows, a turn that does not
# reverse, loops over the top, and keys that take over without a fight.
var ok=true
var g
var p
var j
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func fresh():
	g.arena.revive(j)
	j.position=Vector3(0,2600,3000)
	j.linear_velocity=Vector3.FORWARD*215.
	j.reset_physics_interpolation()
	p.spawn_reset(j)
	p.initialized=false
	p.dry=1.
	await process_frame
	await process_frame
func deg(a,b): return rad_to_deg(a.angle_to(b))
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.safe=true
	g.sams=false
	g.arena.active_ai=false
	p=g.pilot
	j=g.player
	p.sensitivity=1.
	for i in 5: await physics_frame
	# One quick swipe: 170 degrees at once. The old aim stopped at 90.
	await fresh()
	var px=deg_to_rad(1.)/.00175
	p.aim_motion(Vector2(170.*px,0))
	var want=Vector3.FORWARD.rotated(Vector3.UP,-deg_to_rad(170.))
	check(deg(p.aim,want)<.5,"aim turns 170 deg from the nose, off by %.2f"%deg(p.aim,want))
	var seen=0
	for i in 60:
		await process_frame
		seen+=1
		if deg(-g.cam.global_basis.z,p.aim)<12.: break
	check(seen<50,"camera faces the aim after %d frames"%seen)
	var left=0
	var far=0
	var took=0
	for i in 1500:
		await physics_frame
		far=maxf(far,rad_to_deg(j.turn_rate)*0.+j.turn_rate)
		took=i
		if (j.basis.transposed()*p.aim).x<-.2 and deg(-j.basis.z,p.aim)>25.: left+=1
		if deg(-j.basis.z,p.aim)<4.: break
	check(took<1000 and left==0,"aircraft comes round in %.1f s the way it was asked, peak %.0f deg/s"%[took/60.,far])
	# A steady swipe past a whole turn. The nose must keep going the same way.
	await fresh()
	var last=p.heading
	var spun=0.
	var body=0.
	var before=atan2(j.basis.z.x,j.basis.z.z)
	var back=0.
	for i in 1500:
		if i<900: p.aim_motion(Vector2(.42*px,0))
		await physics_frame
		spun-=wrapf(p.heading-last,-PI,PI)
		last=p.heading
		var now=atan2(j.basis.z.x,j.basis.z.z)
		var turn=-wrapf(now-before,-PI,PI)
		body+=turn
		back=minf(back,turn)
		before=now
	check(rad_to_deg(spun)>370.,"aim swept %d deg"%int(rad_to_deg(spun)))
	check(rad_to_deg(body)>355. and back>-.012,"aircraft followed %d deg without turning back"%int(rad_to_deg(body)))
	# Jitter of the aim right behind the tail does not make it waver.
	await fresh()
	p.aim_motion(Vector2(176.*px,0))
	var flips=0
	var side=0.
	for i in 150:
		p.aim_motion(Vector2(sin(i*.9)*9.*px,0))
		await physics_frame
		var s=signf(j.basis.x.y) if absf(j.basis.x.y)>.15 else side
		if side!=0. and s!=side: flips+=1
		side=s
	check(flips==0,"steady turn while the aim wanders behind")
	# A loop: pull the aim up and over. The horizon rights itself later, without a jump.
	await fresh()
	j.linear_velocity=Vector3.FORWARD*285.
	var jump=0.
	var up=g.cam.global_basis.y
	for i in 1100:
		if i<760: p.aim_motion(Vector2(0,-.475*px))
		await physics_frame
		await process_frame
		jump=maxf(jump,deg(up,g.cam.global_basis.y))
		up=g.cam.global_basis.y
	check(deg(p.aim,Vector3.FORWARD)<20. and jump<12.,"loop with the mouse, view never jumps more than %.1f deg in a frame"%jump)
	check(up.y>.95,"horizon level again")
	# Straight down, past it, then a shaking hand, a swipe back or sideways: the view never stays upside down.
	for c in [["then a shaking hand",0],["then back up",1],["then sideways",2]]:
		await fresh()
		var upside=0
		for i in 160:
			var move=Vector2(0,3.25)
			if i>=40: move=[Vector2(sin(i*1.3),cos(i*1.7))*.5,Vector2(0,-2.) if i<70 else Vector2.ZERO,Vector2(1.2,sin(i*.7)*.2)][c[1]]
			p.aim_motion(move*px)
			await physics_frame
			await process_frame
			if g.cam.global_basis.y.y<0.: upside+=1
		check(upside<70 and g.cam.global_basis.y.y>.2,"mouse 130 deg down %s: upside down for %.2f s"%[c[0],upside/60.])
	# Settling: no swinging round the mark.
	await fresh()
	p.aim_motion(Vector2(35.*px,-8.*px))
	var crossings=0
	var sign_was=0.
	var worst=0.
	for i in 420:
		await physics_frame
		var off=(j.basis.transposed()*p.aim)
		if i>150: worst=maxf(worst,deg(-j.basis.z,p.aim))
		if absf(off.x)>.006:
			var s=signf(off.x)
			if sign_was!=0. and s!=sign_was: crossings+=1
			sign_was=s
	check(deg(-j.basis.z,p.aim)<1.6 and crossings<=1,"settles on a 35 deg aim, %d overshoots, %.1f deg after 2.5 s"%[crossings,worst])
	# Keys take over one axis. The instructor must not work against them, and takes back gently. A roll leaves
	# the aim where it was. A pull or rudder takes it along, so the nose stays where it was left (hands.gd).
	for key in [[KEY_W,0,1.],[KEY_A,2,1.],[KEY_Q,1,1.]]:
		await fresh()
		for i in 30: await physics_frame
		var e=InputEventKey.new()
		e.keycode=key[0]
		e.pressed=true
		Input.parse_input_event(e)
		var bank=0.
		var rate=0.
		for i in 60:
			await physics_frame
			rate=maxf(rate,(j.basis.transposed()*j.angular_velocity)[key[1]]*key[2])
			if key[1]==0: bank=maxf(bank,absf(j.basis.x.y))
		var free=p.aim
		var left_at=-j.basis.z
		e=e.duplicate()
		e.pressed=false
		Input.parse_input_event(e)
		var kick=0.
		var old=j.angular_velocity
		for i in 420:
			await physics_frame
			if i<12: kick=maxf(kick,(j.angular_velocity-old).length()*60.)
			old=j.angular_velocity
		check(rate>[.2,.1,1.2][key[1]] and bank<.12,"key %s turns its axis at %.2f rad/s, bank stays %.2f"%[OS.get_keycode_string(key[0]),rate,bank])
		check((p.aim==free if key[1]==2 else deg(-j.basis.z,left_at)<12.) and deg(-j.basis.z,p.aim)<4. and kick<26.,"instructor takes back, %.1f deg from the aim, %.1f from where the key left it, strongest kick %.1f rad/s2"%[deg(-j.basis.z,p.aim),deg(-j.basis.z,left_at),kick])
	quit(0 if ok else 1)
