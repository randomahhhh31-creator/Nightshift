extends RefCounted
# Mouse, keyboard, controller and touch flying, and the chase camera.
# The aim is a free direction in the world. The mouse turns it, the camera follows it and the
# aircraft flies after it. Nothing ties it to the nose or to the edges of the screen.
const CAM=preload("res://tuning/camera.tres")
const CTL=preload("res://tuning/controls.tres")
var aim=Vector3.FORWARD
var heading: # The same direction as compass angle and climb angle
	get: return atan2(-aim.x,-aim.z)
	set(v): point_aim(v,tilt)
var tilt:
	get: return asin(clampf(aim.y,-1.,1.))
	set(v): point_aim(heading,v)
var way=Vector3.ZERO # Which way round the aircraft is turning while the aim is far behind it
var orbit=Vector2.ZERO
var free=false
var locked=false
var tracked=null
# Tracking only marks the target and follows it. The camera turns to it while fire is held down.
var holding:=0. # Seconds fire has been held
var watching:
	get: return locked and not free and holding>=CAM.look_hold_seconds
var pad_manual=true # Direct flight. The other mode moves the aim and lets the instructor fly.
var touch_manual=false
var using_pad=false
var manual_mode=false
var distance_now=16.
var height_now=3.25
var view_notice=0.
var last_look_press=-1
var weapon_press=-1 # Holding the weapon button of a controller changes the guns
var pending_drag={}
var zoom=false
const ZOOM_RECT=Rect2(1159,68,106,55)
var mouse_gain=CTL.mouse_gain
var mouse_from=0 # Mouse movement counts from this time on
var DISTANCES=CAM.view_distances
var HEIGHTS=CAM.view_heights
const VIEW_NAMES=["CLOSE","CHASE","WIDE","FAR"]
const MODE_RECT=Rect2(40,367,242,53)
const GUN_RECT=Rect2(396,676,82,42) # The gun box of the weapon row
const VIEW_RECT=Rect2(934,68,215,55)
const LOCK_RECT=Rect2(934,130,215,55)
func view_name():
	var i=DISTANCES.find(chase_distance)
	return VIEW_NAMES[i] if i>=0 else "%.1f M"%chase_distance
func cycle_view():
	var i=0
	while i<DISTANCES.size() and DISTANCES[i]<=chase_distance: i+=1
	i%=DISTANCES.size()
	chase_distance=DISTANCES[i]
	camera_height=HEIGHTS[i]
	view_notice=1.8
func toggle_lock(g):
	locked=not locked and is_instance_valid(g.arena.selected) and g.arena.selected.visible
	tracked=g.arena.selected if locked else null
	orbit=Vector2.ZERO
func point_aim(yaw,climb): aim=Vector3.FORWARD.rotated(Vector3.RIGHT,climb).rotated(Vector3.UP,yaw)
func align_to(dir):
	aim=dir.normalized()
	way=Vector3.ZERO
	carried=0.
func set_manual(g,value):
	if value==manual_mode: return
	align_to(-g.player.basis.z)
	manual_mode=value
	g.player.instructor=not value
	orbit=Vector2.ZERO
	stick=Vector2.ZERO
func switch_mode(g,controller):
	if controller: pad_manual=not pad_manual
	else: touch_manual=not touch_manual
	using_pad=controller
	set_manual(g,pad_manual if controller else touch_manual)
func spawn_reset(j):
	align_to(-j.basis.z)
	burner=false
	locked=false
	tracked=null
	orbit=Vector2.ZERO
	initialized=false
	j.instructor=not manual_mode
var fov=CAM.fov
var chase_distance=CAM.chase_distance
var camera_height=CAM.camera_height
var smoothing=CAM.smoothing
var dry=.73
var burner=false # Latched afterburner. A second press of throttle up at 100 percent lights it.
var push=0. # Seconds throttle up has been held at 100 percent
var held=Vector3.ZERO # Smoothed controller pitch, yaw and roll
var carried=0. # Seconds the aim still travels with the nose, see carry()
var pull=Vector3.ZERO # The last pitch, yaw and roll given by hand
var whole=false # Whether that was in free look or with the vectoring control
var seat=Basis.IDENTITY # Where free look is measured from
var looking=false
var returning=false # The camera is on a tracked target or on its way back from it

func reset_camera():
	fov=CAM.fov
	chase_distance=CAM.chase_distance
	camera_height=CAM.camera_height
	smoothing=CAM.smoothing
	orbit=Vector2.ZERO
	locked=false
	tracked=null
var controls=preload("res://flight/controls.gd").new()
var sensitivity=CTL.sensitivity
var dead=CTL.dead_zone
var curve=CTL.response_curve # Controller response. 1 is linear, higher is finer near the centre.
var pad_gain=CTL.stick_gain
var pad_smooth=CTL.stick_smoothing # Seconds
var separation=CTL.axis_separation # Extra dead zone on one stick axis while the other is pushed far
var position=Vector3.ZERO
var initialized=false
var stroke=0. # How far the mouse has lately been pulling one way up or down the screen, in radians
var over=0. # Which way the pull went that turned the view upside down
var rig=Basis.IDENTITY # Chase camera direction without shake or framing
var camera_up:
	get: return rig.y
var fingers={}
var stick=Vector2.ZERO

# Touch rectangles and buttons are on the 1280 by 720 grid. ui/layout.gd moves each group to its own corner.
var actions=["fire","target","weapon","flare","chaff","boost","look","nose"]
const NOSE=7 # The vectoring button, only on aircraft with thrust vectoring
var spots=[Vector2(1145,555),Vector2(1010,456),Vector2(1140,375),Vector2(877,570),Vector2(977,647),Vector2(761,638),Vector2(1230,211),Vector2(880,440)]
func shows(i,j): return i!=NOSE or edit or j.vectored()
var size=1.
var edit=false
var touch=OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()
var shake=CAM.shake_enabled
var assist=CTL.limiter # Angle of attack and g limits
var auto_gear=CTL.auto_gear
var vectoring=0 # Jet.VECTOR_NAMES index
var brake_hold=false # Touch button and tests
var gear_hold=false # The pilot chose, so leave the gear alone until next in clear air
var jolt=0.
func kick(amount): jolt=minf(1.4,maxf(jolt,amount))
# Turn the aim up, down and sideways as seen on the screen.
func aim_motion(delta):
	if game and not game.player.visible: # Dead: the hand walks the camera round the wreck
		death_turn+=delta*.006
		death_turn.y=clampf(death_turn.y,-1.3,.2)
		return
	if free or manual_mode:
		orbit+=delta*.006
		orbit.y=clampf(orbit.y,-1.25,1.25)
		return
	stroke+=-delta.y*.00175*sensitivity
	if absf(delta.x)>absf(delta.y)*1.5: stroke*=.8
	hand=swing(hand if initialized else rig,aim,1.)
	# While the camera watches a target, right and up are those of the picture, so the ring goes where
	# the hand goes.
	var frame=game.cam.global_basis if watching and game and (-game.cam.global_basis.z).angle_to(aim)<.9 else hand
	aim=(Basis(frame.y,-delta.x*.00175*sensitivity)*Basis(frame.x,-delta.y*.00175*sensitivity)*aim).normalized()
# Which way right and up are for the mouse. Normally as seen on the screen. While the camera looks elsewhere,
# at a tracked target or on its way back, they stay with the aim and level out slowly. Taken from the camera
# or from the horizon at once, they would turn over in the middle of a movement.
var hand=Basis.IDENTITY
func steady(dt):
	hand=swing(hand,aim,1.)
	if not watching and not free and (-rig.z).angle_to(aim)<.9:
		var roll=hand.y.signed_angle_to(swing(rig,aim,1.).y,aim)
		hand=(Basis(aim,clampf(roll,-9.*dt,9.*dt))*hand).orthonormalized()
		return
	var flat=smoothstep(.1,.4,Vector2(aim.x,aim.z).length())
	if flat>0.:
		var lean=hand.y.signed_angle_to(Vector3.UP.slide(aim).normalized(),aim)
		hand=(Basis(aim,clampf(lean,-3.*dt*flat,3.*dt*flat))*hand).orthonormalized()
# The aim ring when it is out of view: the side of the picture it is shown on, and how far out it may go.
# Straight behind the camera every side is as near as the other, so there it keeps the one it had.
var game # Set by the first camera frame
const OVAL=Vector2(.84,.82) # How far from the middle the aim may be, 1 is the edge of the picture
const WIDE=Vector2(.88,.84)
var mark_way=Vector2.DOWN
var mark_room=1.
var mark_at=[Vector2.ZERO,false] # Where the HUD draws it, and whether that is only the side it is on
func mark(g,dt,first):
	var side=g.cam.global_basis.transposed()*aim
	var way=Vector2(side.x,-side.y)
	var far=way.length()
	if far>.0001:
		if side.z<0.: mark_way=way/far
		else:
			var turn=mark_way.angle_to(way)*(1.-exp(-dt*40.*far*far))
			mark_way=mark_way.rotated(clampf(turn,-7.*dt,7.*dt)).normalized()
	mark_room=move_toward(mark_room,0. if watching else 1.,dt*2.)
	var spot=g.hud.aim_spot(g,self)
	# It glides while the view turns to a target and back. Otherwise it is exactly where the mouse put it.
	if (watching or returning) and not first: spot[0]=mark_at[0].move_toward(spot[0],dt*4000.)
	mark_at=spot
# Shortest rotation of a basis that takes its forward axis some of the way to a direction.
static func swing(b,dir,share):
	var from=-b.z
	var gap=from.angle_to(dir)
	if gap<.00001: return b
	var axis=from.cross(dir)
	axis=axis.normalized() if axis.length()>.0001 else b.y
	return (Basis(axis,gap*share)*b).orthonormalized()
# Flying by hand takes the aim along, so nothing pulls the aircraft back when the keys are let go. In free
# look and while vectoring the aim sits on the nose. Otherwise only an aim that the pull has left behind
# comes along: one still ahead is where the pilot is going anyway. It lasts until the turn has died down.
func carry(j,dt):
	if manual_mode: return
	var m=j.manual
	var all=free or j.asks_hand()
	if absf(m.x)>.04 or absf(m.y)>.04 or (all and absf(m.z)>.04):
		carried=CTL.takeover_time
		pull=m
		whole=all
	else: carried-=dt
	if carried<=0.: return
	var here=j.basis.transposed()*aim
	var goal=Vector3.FORWARD
	if not whole:
		goal=here
		if pull.x*here.y<0.: goal.y=0.
		if pull.y*here.x>0.: goal.x=0.
		if goal==here: return
		if here.z>-.05: goal=Vector3.FORWARD
	var to=(j.basis*goal).normalized()
	var axis=aim.cross(to)
	if axis.length_squared()<1.e-10: return
	# A pull by hand over the top keeps the view from rolling upright halfway, like one with the mouse.
	var rise=(to-aim).dot(swing(rig,aim,1.).y)
	if absf(m.x)>.04 and absf(rise)>.0005: stroke=signf(rise)*maxf(absf(stroke),.15)
	aim=aim.rotated(axis.normalized(),aim.angle_to(to)*(1.-exp(-dt*CTL.carry_rate))).normalized()
func planned(j):
	var p=j.plan(aim,way)
	way=p[1]
	return p[0]
func light(g,on):
	if on and g.player.cooked:
		g.arena.say("AFTERBURNER   /   COOLING" if g.player.frame.propeller else "NO FUEL")
		return
	burner=on
	dry=1.
func next_vectoring(g):
	vectoring=(vectoring+1)%2
	g.arena.say("THRUST VECTORING   /   "+g.player.VECTOR_NAMES[vectoring] if g.player.vectored() else "THIS AIRCRAFT HAS FIXED NOZZLES")
func event(g,e):
	var place=g.layout
	if e is InputEventScreenTouch and e.pressed and (e.position-place.off(0,0)).x<105 and e.position.y<74:
		g.toggle()
		return
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value)>(dead if using_pad else .5)):
		using_pad=true
		controls.device=e.device
	if g.panel.visible and not edit: return
	if e is InputEventJoypadButton and not e.pressed and controls.map.weapon[2]==controls.token(e): weapon_press=-1
	if e is InputEventJoypadButton and not e.pressed and controls.map.look[2]==controls.token(e) and last_look_press>=0:
		if controls.map.track[2]=="" and Time.get_ticks_msec()-last_look_press<260: toggle_lock(g)
		last_look_press=-1
		return
	# While an invite is on the screen, the D-pad answers it.
	if e is InputEventJoypadButton and e.pressed and g.comms.asking() and e.button_index in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
		g.comms.answer(e.button_index==JOY_BUTTON_DPAD_UP)
		return
	var code=controls.detect(e)
	var command=controls.action_for(code)
	if code is int and -code in [4,5,6,7]: controls.wheel[code]=true
	match command:
		"target","weapon","guns","flare","chaff":
			g.action(command)
			if command=="weapon" and e is InputEventJoypadButton: weapon_press=Time.get_ticks_msec()
		"boost": light(g,not burner)
		"throttle_up":
			if dry>=.995 and not burner: light(g,true)
		"throttle_down":
			if burner: light(g,false)
		"look":
			if e is InputEventJoypadButton: last_look_press=Time.get_ticks_msec()
		"track": toggle_lock(g)
		"mode": switch_mode(g,true)
		"zoom": zoom=not zoom
		"vectoring": next_vectoring(g)
		"vector":
			if not g.player.vectored(): g.arena.say("THIS AIRCRAFT HAS FIXED NOZZLES   /   %s FIRES"%controls.hint("fire"))
			elif vectoring==1: g.arena.say("THRUST VECTORING IS OFF   /   %s"%controls.hint("vectoring"))
		"gear":
			g.player.gear=not g.player.gear
			gear_hold=true
		"view": cycle_view()
		"telemetry": g.debug=not g.debug
		"minds": g.minds=not g.minds
		"menu": g.toggle()
		"chat": g.comms.write()
		"accept": g.comms.answer(true)
		"decline": g.comms.answer(false)
		"reset":
			if g.arena.ended: g.restart()
			else: g.reset()
		"again": g.restart()
		"next_jet": g.swap(1,false)
		"last_jet": g.swap(-1,false)
		"next_kit": g.swap(0,true)
		"closer","farther":
			if code is int and -code in [4,5,6,7]:
				chase_distance=clampf(chase_distance+(-1.5 if command=="closer" else 1.5),12.,40.)
				controls.wheel.erase(code)
	# Catching the mouse again, after the menu or another window, can report one big movement that nobody made.
	if e is InputEventMouseMotion and Time.get_ticks_msec()<mouse_from: return
	if e is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and e.device!=-1 and e.relative.length_squared()>(16. if using_pad else 0.):
		using_pad=false
		set_manual(g,false)
		var move=e.screen_relative*720./maxf(1.,g.get_viewport().get_window().size.y) if e.screen_relative!=Vector2.ZERO else e.relative
		if controls.invert_x: move.x=-move.x
		if controls.invert_y: move.y=-move.y
		aim_motion(move*mouse_gain*tan(deg_to_rad(g.cam.fov*.5))/.601)
	if e is InputEventKey and command!="": using_pad=false
	if e is InputEventScreenTouch:
		touch=true
		using_pad=false
		set_manual(g,touch_manual)
		var left=e.position-place.off(0,1)
		var top=e.position-place.off(1,0)
		var right=e.position-place.off(1,1)
		if e.pressed and g.net.joined and not g.comms.typing() and g.comms.TALK_RECT.has_point(e.position-place.off(0,0)):
			g.comms.write()
			return
		if e.pressed and ZOOM_RECT.has_point(top):
			zoom=not zoom
			return
		if e.pressed and MODE_RECT.has_point(left):
			switch_mode(g,false)
			return
		if e.pressed and LOCK_RECT.has_point(top):
			toggle_lock(g)
			return
		if e.pressed and VIEW_RECT.has_point(top):
			cycle_view()
			return
		if e.pressed and GUN_RECT.has_point(e.position-place.off(.5,1)):
			g.action("guns")
			return
		if e.pressed and Rect2(20,664,290,55).has_point(left):
			fingers[e.index]=-5 if left.x<165 else -6
			return
		if not e.pressed:
			if pending_drag.has(e.index):
				if not free and not watching and not manual_mode:
					var pixel=pending_drag[e.index]*Vector2(g.view.size)/place.canvas
					align_to(g.cam.project_ray_normal(pixel))
				pending_drag.erase(e.index)
			if fingers.get(e.index)==-1: stick=Vector2.ZERO
			fingers.erase(e.index)
			return
		var zone=-1 if left.x<320 and left.y>417 else (-2 if absf(left.x-365)<45 and left.y>380 else -3)
		for i in spots.size():
			if shows(i,g.player) and right.distance_to(spots[i])<53.*size:
				zone=i
				if not edit:
					if actions[i]=="boost": light(g,not burner)
					elif i!=NOSE: g.action(actions[i])
				break
		fingers[e.index]=zone
		if zone==-3 and not edit: pending_drag[e.index]=e.position
	if e is InputEventScreenDrag:
		var zone=fingers.get(e.index,-4)
		if edit and zone>=0: spots[zone]=(e.position-place.off(1,1)).clamp(Vector2(54,80),Vector2(1226,666))
		elif zone==-1: stick=((e.position-place.off(0,1)-Vector2(165,550))/105.).limit_length()
		elif zone==-2: dry=clampf((653.-e.position.y+place.off(0,1).y)/205.,0.,1.)
		elif zone==-3:
			if pending_drag.has(e.index) and e.position.distance_to(pending_drag[e.index])>5.: pending_drag.erase(e.index)
			if not pending_drag.has(e.index): aim_motion(e.relative)
func pads(): return Input.get_connected_joypads()
func tick(g,dt):
	var found=pads()
	if not found.has(controls.device): controls.device=found[0] if found else -1
	controls.dead=dead
	controls.curve=curve
	controls.gain=pad_gain
	controls.separation=separation
	controls.touch=touch
	var keys=Vector3(controls.pitch_keys(),controls.keys("yaw_left")-controls.keys("yaw_right"),controls.keys("roll_left")-controls.keys("roll_right"))
	var pad=Vector3(controls.pitch_pad(),controls.pad("yaw_left")-controls.pad("yaw_right"),controls.pad("roll_left")-controls.pad("roll_right"))
	held=held.lerp(pad,1.-exp(-dt/maxf(.001,pad_smooth)))
	if pad.length()<.001 and held.length()<.02: held=Vector3.ZERO
	var cursor=Vector2(controls.strength("aim_right")-controls.strength("aim_left"),controls.strength("aim_down")-controls.strength("aim_up"))
	steer_frame(g,dt,keys+held,cursor)
	controls.wheel.clear()
# Demand is pitch, yaw and roll, each from -1 to 1. Up, left and left are positive.
func steer_frame(g,dt,demand,cursor):
	var j=g.player
	set_manual(g,pad_manual if using_pad else (touch and touch_manual))
	holding=holding+dt if controls.strength("fire")>.4 or fingers.values().has(0) else 0.
	free=controls.strength("look")>.4 or fingers.values().has(6) or (manual_mode and fingers.values().has(-3))
	if manual_mode: demand+=Vector3(stick.y,0.,-stick.x)
	# Let go after several turns, the view goes back the short way round, never back through every turn.
	if not free:
		orbit.x=wrapf(orbit.x,-PI,PI)
		orbit-=(orbit*(1.-exp(-dt*7.))).limit_length(CAM.look_return_rate*dt)
	if free or manual_mode:
		if cursor.length()>.03: orbit=cursor*Vector2(2.9,1.18)
	else:
		var steer=cursor*(.45+.55*cursor.length()) if using_pad or cursor.length()>.01 else stick
		aim_motion(steer.limit_length()*dt*925.)
	chase_distance=clampf(chase_distance+dt*12.*(controls.strength("farther")-controls.strength("closer")),12.,40.)
	if manual_mode: align_to(-j.basis.z)
	demand.y+=float(fingers.values().has(-5))-float(fingers.values().has(-6))
	j.manual=demand.clamp(-Vector3.ONE,Vector3.ONE)
	steer_nozzles(j)
	carry(j,dt)
	j.aim=planned(j)
	var throttle=controls.strength("throttle_up")-controls.strength("throttle_down")
	dry=clampf(dry+dt*(maxf(0.,throttle) if burner else throttle)*.65,0.,1.)
	# Held past 100 percent it runs straight on into the afterburner, after the shortest of stops.
	push=push+dt if throttle>.5 and dry>=1. and not burner and not j.cooked else 0.
	if push>.12: light(g,true)
	if burner and j.cooked:
		burner=false
		g.arena.say("AFTERBURNER   /   OVERHEATED" if j.frame.propeller else "OUT OF FUEL   /   GLIDE TO THE RUNWAY")
		g.audio.play_fx("overheat")
	j.throttle=1.3 if burner else dry
	if weapon_press>=0 and Time.get_ticks_msec()-weapon_press>420:
		weapon_press=-1
		g.action("guns")
	undercarriage(g,j,throttle)
	if controls.strength("fire")>.4 or fingers.values().has(0): g.action("fire")
# Held on its key, on the touch button, or with both yaw buttons of a controller. Meanwhile the usual
# pitch and roll controls point the nozzles, and with those left alone the nose follows the mouse.
func steer_nozzles(j):
	var both=controls.pad("yaw_left")>.4 and controls.pad("yaw_right")>.4
	j.hold=j.vectored() and (controls.strength("vector")>.4 or both or fingers.values().has(NOSE))
	j.vectoring=vectoring
# Wheels come down by themselves for a slow, low approach, and up again after takeoff.
func undercarriage(g,j,throttle):
	j.limiter=assist
	j.brake=brake_hold or controls.strength("brake")>.4 or (dry<=.01 and (throttle<-.4 or touch))
	if j.clearance>260.: gear_hold=false
	if not auto_gear or gear_hold or j.grounded: return
	# Up when fast enough, or as soon as it climbs away with power.
	if j.gear: j.gear=not ((j.speed>112.*j.pace and j.clearance>14.) or (j.clearance>30. and j.linear_velocity.y>4. and j.throttle>.9))
	elif j.speed<106.*j.pace and j.clearance<150. and j.linear_velocity.y<1.5 and throttle<=0. and j.throttle<.95: j.gear=true
# After death the camera stays with the wreck and changes its angle every few seconds: from behind,
# circling, standing by as it goes past, and from the far side of whoever fired. Moving the mouse takes over.
var death_turn=Vector2.ZERO
var death_stand=Vector3.ZERO
var death_shot=-1
var death_way=Vector3.FORWARD
func death_view(g,dt,wreck):
	var at=wreck.main.global_position
	var age=wreck.age
	for d in wreck.debris:
		if d[0]==wreck.main and d[1].length()>8.: death_way=d[1].normalized()
	var flat=(death_way*Vector3(1,0,1)).normalized() if absf(death_way.y)<.98 else Vector3.FORWARD
	var far=lerpf(70.,30.,smoothstep(0.,1.8,age)) # Outside the fireball at first
	var shot=int(age/2.4)%4
	if shot!=death_shot:
		death_shot=shot
		death_stand=at+death_way*70.+flat.cross(Vector3.UP)*28.+Vector3.UP*6.
	var from=at-flat*far+Vector3.UP*far*.24
	if death_turn!=Vector2.ZERO: from=at+(Basis(Vector3.UP,-death_turn.x)*Basis(Vector3.RIGHT,death_turn.y-.2)*Vector3.BACK)*far
	elif shot==1: from=at+flat.rotated(Vector3.UP,age*.8)*far+Vector3.UP*far*.3
	elif shot==2: from=death_stand
	elif shot==3:
		var d=g.player.get_meta("death",{})
		if d.get("by",-1)>=0 and d.by<g.actors.size(): from=at+g.actors[d.by].position.direction_to(at)*far+Vector3.UP*far*.3
		else: from=at+Vector3.UP*far*1.3-flat*far*.45
	from.y=maxf(from.y,g.terrain.ground(from.x,from.z)+3.)
	position=from
	g.cam.global_position=from
	var look=from.direction_to(at)
	g.cam.global_basis=Basis.looking_at(look,Vector3.UP if absf(look.y)<.99 else flat)
	g.cam.fov=lerpf(g.cam.fov,CAM.fov,1.-exp(-dt*4.))
func camera(g,dt):
	var j=g.player
	if not j.visible:
		var wreck=j.get_meta("wreck") if j.has_meta("wreck") else null
		if is_instance_valid(wreck) and wreck.main:
			game=g
			death_view(g,dt,wreck)
			return
		if wreck!=null: return # The pieces are gone: the last view stays
	death_turn=Vector2.ZERO
	death_shot=-1
	var t=j.get_global_transform_interpolated()
	var nose=-t.basis.z
	if locked:
		if not is_instance_valid(tracked) or not tracked.visible or not j.visible or g.arena.hidden(j,tracked,1.08):
			locked=false
			tracked=null
		elif g.arena.selected!=tracked and is_instance_valid(g.arena.selected):
			tracked=g.arena.selected
	var direction=nose if manual_mode else aim
	if watching: direction=t.origin.direction_to(tracked.global_position)
	if orbit.length()>.002 and not manual_mode and not watching:
		# Measured from a level frame that sits on the aim and goes over the top with it.
		seat=swing(seat if looking else rig,direction,1.)
		looking=true
		var flat_enough=smoothstep(.1,.4,Vector2(direction.x,direction.z).length())
		if flat_enough>0. and (seat.y.y>0. or carried<=0.):
			var tip=seat.y.signed_angle_to(Vector3.UP.slide(direction).normalized(),direction)
			seat=(Basis(direction,tip*(1.-exp(-dt*6.*flat_enough)))*seat).orthonormalized()
		direction=seat*(Basis(Vector3.UP,-orbit.x)*Basis(Vector3.RIGHT,-orbit.y)*Vector3.FORWARD)
	elif orbit.length()>.002:
		var yaw=atan2(-direction.x,-direction.z)-orbit.x
		var climb=clampf(asin(clampf(direction.y,-1.,1.))-orbit.y,-1.45,1.45)
		direction=Vector3.FORWARD.rotated(Vector3.RIGHT,climb).rotated(Vector3.UP,yaw)
	else: looking=false
	var first=not initialized
	if first:
		rig=Basis.looking_at(direction,Vector3.UP if absf(direction.y)<.99 else Vector3.RIGHT)
		distance_now=chase_distance
		height_now=camera_height
	var blend=1.-exp(-dt*smoothing)
	# The view turns onto the aim. The cursor leads it a little during quick movements only.
	# Onto a target, from one to the next and back again it turns at a limited rate, so the picture never whips round.
	var gap=(-rig.z).angle_to(direction)
	if watching: returning=true
	elif gap<.06: returning=false
	var share=1.-exp(-dt*(maxf(smoothing,16.) if watching else smoothing*(1. if manual_mode else 1.2)))
	if returning: share=minf(share,CAM.track_turn_rate*dt/maxf(gap,.001))
	rig=swing(rig,direction,share)
	# Keep the horizon level. Close to straight up or down it is left alone, so a loop passes over
	# the top without a flip. Upside down it waits only while one long pull goes on in the direction that
	# took it there: righting it then would turn the pull into a push. As soon as that pull stops, slows or
	# turns back, the view rolls upright.
	var ahead=-rig.z
	var flat=smoothstep(.1,.4,Vector2(ahead.x,ahead.z).length())
	stroke=clampf(stroke*exp(-dt*5.5),-1.2,1.2)
	if (flat<=0. or rig.y.y>0.) and absf(stroke)>.06: over=signf(stroke)
	var lean=rig.y.signed_angle_to(Vector3.UP.slide(ahead).normalized(),ahead) if flat>0. else 0.
	if absf(lean)>PI*.5 and stroke*over>.06 and not manual_mode: flat=0.
	if flat>0.:
		var fastest=lerpf(3.4,6.5,smoothstep(1.,2.4,absf(lean)))
		rig=(Basis(ahead,clampf(lean*(1.-exp(-dt*16.*flat)),-dt*fastest*flat,dt*fastest*flat))*rig).orthonormalized()
	# Bigger aircraft sit further away, and full boost pulls the jet ahead a little.
	var body=clampf(j.frame.length()/14.6,.72,1.4)
	distance_now=lerpf(distance_now,chase_distance*body+(1.6 if j.boost else 0.),blend if absf(distance_now-chase_distance)>3. else 1.-exp(-dt*3.))
	height_now=lerpf(height_now,camera_height,blend)
	view_notice=maxf(0.,view_notice-dt)
	# No airframe up vector and no G bob.
	position=t.origin+rig.z*distance_now+rig.y*minf(height_now,distance_now*.38)
	initialized=true
	g.cam.global_position=position
	var elevation=atan2(minf(height_now,distance_now*.38)-.65,distance_now+32.)
	g.cam.global_basis=rig*Basis(Vector3.RIGHT,-elevation)
	if first: hand=swing(rig,aim,1.)
	steady(dt)
	game=g
	mark(g,dt,first)
	# Shake from buffet, guns, hits, cloud and the runway. Never moves the aim.
	jolt=maxf(0.,jolt-dt*2.2)
	if shake and j.visible:
		var rough=jolt*.55+(.10 if j.boost else 0.)+(.34*smoothstep(.78,1.1,absf(j.aoa)/deg_to_rad(j.tune.stall)) if j.speed>40. and not j.grounded else 0.)+j.gust.length()*.05+(minf(.3,j.speed*.004) if j.grounded else 0.)
		var time=Time.get_ticks_msec()*.001
		g.cam.global_basis*=Basis.from_euler(Vector3(sin(time*61.)+sin(time*37.+1.),sin(time*53.+2.),sin(time*47.+4.)*1.5)*rough*.0045*CAM.shake_strength)
	g.cam.fov=lerpf(g.cam.fov,fov*CAM.zoom_fov_scale if zoom else fov+CAM.speed_fov_boost*smoothstep(130.,330.,j.speed)+(CAM.burner_fov_boost if j.boost else 0.),1.-exp(-dt*(14. if zoom else 4.)))
