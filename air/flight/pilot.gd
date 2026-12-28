extends RefCounted
var heading=0.
var tilt=0.
var orbit=Vector2.ZERO
var free=false
var locked=false
var tracked=null
var pad_manual=false
var touch_manual=false
var using_pad=false
var manual_mode=false
var view_yaw=0.
var view_pitch=0.
var distance_now=16.
var height_now=3.25
var view_notice=0.
var last_look_press=-1
var pending_drag={}
var zoom=false
const ZOOM_RECT=Rect2(1159,68,106,55)
var mouse_gain=1.0
const DISTANCES=[13.,16.,24.,34.]
const HEIGHTS=[2.6,3.25,4.4,6.]
const VIEW_NAMES=["CLOSE","CHASE","WIDE","FAR"]
const MODE_RECT=Rect2(40,367,242,53)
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
func align_to(dir):
	if Vector2(dir.x,dir.z).length()>.001: heading=atan2(-dir.x,-dir.z)
	tilt=asin(clampf(dir.y,-1.,1.))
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
	locked=false
	tracked=null
	orbit=Vector2.ZERO
	initialized=false
	j.instructor=not manual_mode
var fov=62.
var chase_distance=16.
var camera_height=3.25
var smoothing=9.
var dry=.73

func reset_camera():
	fov=62.
	chase_distance=16.
	camera_height=3.25
	smoothing=9.
	orbit=Vector2.ZERO
	locked=false
	tracked=null
var controls=preload("res://flight/controls.gd").new()
var sensitivity=1.
var dead=.16
var position=Vector3.ZERO
var initialized=false
var camera_up=Vector3.UP
var look=Vector3.FORWARD
var fingers={}
var stick=Vector2.ZERO

var actions=["fire","target","weapon","flare","chaff","boost","look"]
var spots=[Vector2(1145,555),Vector2(1010,456),Vector2(1140,375),Vector2(877,570),Vector2(977,647),Vector2(761,638),Vector2(1230,211)]
var size=1.
var edit=false
var touch=OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()
var shake=true
var assist=true # Angle of attack and g limits
var auto_gear=true
var brake_hold=false # Touch button and tests
var gear_hold=false # The pilot chose, so leave the gear alone until next in clear air
var jolt=0.
func kick(amount): jolt=minf(1.4,maxf(jolt,amount))
func aim_motion(delta):
	if free or manual_mode:
		orbit+=delta*.006
		orbit.y=clampf(orbit.y,-1.25,1.25)
	else:
		heading=wrapf(heading-delta.x*.00175*sensitivity,-PI,PI)
		tilt=clampf(tilt-delta.y*.00175*sensitivity,-PI*.5,PI*.5)
func event(g,e):
	if e is InputEventScreenTouch and e.pressed and e.position.x<105 and e.position.y<74:
		g.toggle()
		return
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value)>dead):
		using_pad=true
		controls.device=e.device
	if g.panel.visible and not edit: return
	if e is InputEventJoypadButton and not e.pressed and controls.map.look[2]==controls.token(e) and last_look_press>=0:
		if controls.map.track[2]=="" and Time.get_ticks_msec()-last_look_press<260: toggle_lock(g)
		last_look_press=-1
		return
	var code=controls.detect(e)
	var command=controls.action_for(code)
	if code is int and -code in [4,5,6,7]: controls.wheel[code]=true
	match command:
		"target","weapon","flare","chaff": g.action(command)
		"look":
			if e is InputEventJoypadButton: last_look_press=Time.get_ticks_msec()
		"track": toggle_lock(g)
		"mode": switch_mode(g,true)
		"zoom": zoom=not zoom
		"gear":
			g.player.gear=not g.player.gear
			gear_hold=true
		"view": cycle_view()
		"telemetry": g.debug=not g.debug
		"menu": g.toggle()
		"chat":
			if g.net.joined:
				g.toggle()
				g.panel.page("Chat")
				g.panel.focus_chat()
		"reset":
			if g.arena.ended: g.restart()
			else: g.reset()
		"closer","farther":
			if code is int and -code in [4,5,6,7]:
				chase_distance=clampf(chase_distance+(-1.5 if command=="closer" else 1.5),12.,40.)
				controls.wheel.erase(code)
	if e is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and e.device!=-1 and e.relative.length_squared()>0.:
		using_pad=false
		set_manual(g,false)
		var move=e.screen_relative*720./maxf(1.,g.get_viewport().get_window().size.y) if e.screen_relative!=Vector2.ZERO else e.relative
		if controls.invert_x: move.x=-move.x
		if controls.invert_y: move.y=-move.y
		aim_motion(move*mouse_gain*tan(deg_to_rad(g.cam.fov*.5))/.601)
	if e is InputEventScreenTouch:
		touch=true
		using_pad=false
		set_manual(g,touch_manual)
		if e.pressed and ZOOM_RECT.has_point(e.position):
			zoom=not zoom
			return
		if e.pressed and MODE_RECT.has_point(e.position):
			switch_mode(g,false)
			return
		if e.pressed and LOCK_RECT.has_point(e.position):
			toggle_lock(g)
			return
		if e.pressed and VIEW_RECT.has_point(e.position):
			cycle_view()
			return
		if e.pressed and Rect2(20,664,290,55).has_point(e.position):
			fingers[e.index]=-5 if e.position.x<165 else -6
			return
		if not e.pressed:
			if pending_drag.has(e.index):
				if not free and not locked and not manual_mode:
					var pixel=pending_drag[e.index]*Vector2(g.view.size)/Vector2(1280,720)
					align_to(g.cam.project_ray_normal(pixel))
				pending_drag.erase(e.index)
			if fingers.get(e.index)==-1: stick=Vector2.ZERO
			fingers.erase(e.index)
			return
		var zone=-1 if e.position.x<320 and e.position.y>417 else (-2 if absf(e.position.x-365)<45 and e.position.y>380 else -3)
		for i in spots.size():
			if e.position.distance_to(spots[i])<53.*size:
				zone=i
				if not edit: g.action(actions[i])
				break
		fingers[e.index]=zone
		if zone==-3 and not edit: pending_drag[e.index]=e.position
	if e is InputEventScreenDrag:
		var zone=fingers.get(e.index,-4)
		if edit and zone>=0: spots[zone]=e.position.clamp(Vector2(54,80),Vector2(1226,666))
		elif zone==-1: stick=((e.position-Vector2(165,550))/105.).limit_length()
		elif zone==-2: dry=clampf((653.-e.position.y)/205.,0.,1.)
		elif zone==-3:
			if pending_drag.has(e.index) and e.position.distance_to(pending_drag[e.index])>5.: pending_drag.erase(e.index)
			if not pending_drag.has(e.index): aim_motion(e.relative)
func tick(g,dt):
	var pads=Input.get_connected_joypads()
	if not pads.has(controls.device): controls.device=pads[0] if pads else -1
	controls.dead=dead
	controls.touch=touch
	var left=Vector2(controls.strength("roll_right")-controls.strength("roll_left"),controls.strength("pitch_up")-controls.strength("pitch_down"))
	var right=Vector2(controls.strength("aim_right")-controls.strength("aim_left"),controls.strength("aim_down")-controls.strength("aim_up"))
	steer_frame(g,dt,left,right)
	controls.wheel.clear()
func steer_frame(g,dt,left,right):
	var j=g.player
	set_manual(g,pad_manual if using_pad else (touch and touch_manual))
	free=controls.strength("look")>.4 or fingers.values().has(6) or (manual_mode and fingers.values().has(-3))
	var axes=left
	if manual_mode: axes+=stick
	if not free: orbit=orbit.lerp(Vector2.ZERO,1.-exp(-dt*9.))
	if free or manual_mode:
		if right.length()>.03: orbit=right*Vector2(2.9,1.18)
	else:
		var steer=right*(.45+.55*right.length()) if using_pad or right.length()>.01 else stick
		aim_motion(steer.limit_length()*dt*925.)
	chase_distance=clampf(chase_distance+dt*12.*(controls.strength("farther")-controls.strength("closer")),12.,40.)
	if manual_mode: align_to(-j.basis.z)
	j.aim=Vector3.FORWARD.rotated(Vector3.RIGHT,tilt).rotated(Vector3.UP,heading)
	# Keep continuous stick deflection on the commanded side of the aircraft.
	# Otherwise the aim loops behind the tail and the instructor reverses its turn.
	var nose=-j.basis.z
	if not manual_mode and nose.dot(j.aim)<0.:
		var tangent=j.aim.slide(nose)
		if tangent.length_squared()<.00001: tangent=j.basis.x
		j.aim=tangent.normalized()
		align_to(j.aim)
	var yaw=controls.strength("yaw_left")-controls.strength("yaw_right")
	yaw+=float(fingers.values().has(-5))-float(fingers.values().has(-6))
	j.manual=Vector3(axes.y,yaw,-axes.x).clamp(-Vector3.ONE,Vector3.ONE)
	var throttle=controls.strength("throttle_up")-controls.strength("throttle_down")
	dry=clampf(dry+dt*throttle*.65,0.,1.)
	j.throttle=dry
	if controls.strength("boost")>.4 or fingers.values().has(5): j.throttle=1.3
	undercarriage(g,j,throttle)
	if controls.strength("fire")>.4 or fingers.values().has(0): g.action("fire")
# Wheels come down by themselves for a slow, low approach, and up again after takeoff.
func undercarriage(g,j,throttle):
	j.limiter=assist
	j.brake=brake_hold or controls.strength("brake")>.4 or (dry<=.01 and (throttle<-.4 or touch))
	if j.clearance>260.: gear_hold=false
	if not auto_gear or gear_hold or j.grounded: return
	if j.gear: j.gear=not (j.speed>112. and j.clearance>14.)
	elif j.speed<106. and j.clearance<150. and j.linear_velocity.y<1.5 and throttle<=0. and j.throttle<.95: j.gear=true
func camera(g,dt):
	var j=g.player
	var t=j.get_global_transform_interpolated()
	var nose=-t.basis.z
	var direction=nose
	if locked:
		if not is_instance_valid(tracked) or not tracked.visible or not j.visible:
			locked=false
			tracked=null
		elif g.arena.selected!=tracked and is_instance_valid(g.arena.selected):
			tracked=g.arena.selected
	if locked and not free:
		direction=t.origin.direction_to(tracked.global_position)
	elif not manual_mode and not free:
		# Lead the aircraft toward the cursor. Keep a small gap to show turn error.
		var aim=j.aim.normalized()
		var gap=aim.angle_to(nose)
		direction=aim.slerp(nose,minf(.48,.21/maxf(.001,gap))) if gap<3.1 else aim
	var yaw=atan2(-direction.x,-direction.z) if Vector2(direction.x,direction.z).length()>.025 else view_yaw
	var pitch=asin(clampf(direction.y,-1.,1.))
	yaw-=orbit.x
	pitch=clampf(pitch-orbit.y,-1.49,1.49)
	if not initialized:
		view_yaw=yaw
		view_pitch=pitch
		distance_now=chase_distance
		height_now=camera_height
	var blend=1.-exp(-dt*smoothing)
	var response=1.-exp(-dt*maxf(smoothing,16.)) if locked else (blend if manual_mode or free else 1.-exp(-dt*smoothing*2.25))
	view_yaw+=clampf(wrapf(yaw-view_yaw,-PI,PI)*response,-dt*6.,dt*6.)
	view_pitch=lerpf(view_pitch,pitch,response)
	# Bigger aircraft sit further away, and full boost pulls the jet ahead a little.
	var body=clampf((j.frame.boxes[6].end.z-j.frame.boxes[0].position.z)/14.6,.86,1.3)
	distance_now=lerpf(distance_now,chase_distance*body+(1.6 if j.boost else 0.),blend if absf(distance_now-chase_distance)>3. else 1.-exp(-dt*3.))
	height_now=lerpf(height_now,camera_height,blend)
	view_notice=maxf(0.,view_notice-dt)
	# Fixed world horizon, even when inverted. No airframe up vector or G bob.
	look=Vector3.FORWARD.rotated(Vector3.RIGHT,view_pitch).rotated(Vector3.UP,view_yaw)
	camera_up=look.cross(Vector3.UP).normalized().cross(look)
	position=t.origin-look*distance_now+camera_up*minf(height_now,distance_now*.38)
	initialized=true
	g.cam.global_position=position
	var elevation=atan2(minf(height_now,distance_now*.38)-.65,distance_now+32.)
	var optical_pitch=clampf(view_pitch-elevation,-1.54,1.54)
	g.cam.global_basis=Basis(Vector3.UP,view_yaw)*Basis(Vector3.RIGHT,optical_pitch)
	# Shake from buffet, guns, hits, cloud and the runway. Never moves the aim.
	jolt=maxf(0.,jolt-dt*2.2)
	if shake and j.visible:
		var rough=jolt*.55+(.10 if j.boost else 0.)+(.34*smoothstep(.78,1.1,absf(j.aoa)/deg_to_rad(j.tune.stall)) if j.speed>40. and not j.grounded else 0.)+j.gust.length()*.05+(minf(.3,j.speed*.004) if j.grounded else 0.)
		var time=Time.get_ticks_msec()*.001
		g.cam.global_basis*=Basis.from_euler(Vector3(sin(time*61.)+sin(time*37.+1.),sin(time*53.+2.),sin(time*47.+4.)*1.5)*rough*.0045)
	g.cam.fov=lerpf(g.cam.fov,fov*.38 if zoom else fov+7.*smoothstep(130.,330.,j.speed)+(3. if j.boost else 0.),1.-exp(-dt*(14. if zoom else 4.)))
