extends RefCounted
const VIEWS=["CHASE","WIDE","HOOD","BUMPER"]
var view=0
var zoom=0.
var orbit=0.
var elevation=0.
var drag=-1
var rear_finger=-1
var pressed_at=0
var profile_path="user://touring.cfg"
var label_until=0
func reset():
	drag=-1
	rear_finger=-1
	orbit=0.
	elevation=0.
func cycle(g):
	reset()
	view=(view+1)%VIEWS.size()
	label_until=Time.get_ticks_msec()+1550
	g.store.set_value("camera","view",view)
	g.store.save(profile_path)
func event(g,e):
	if g.mode not in ["count","race"] or g.social.blocked() or g.touch.editing:
		reset()
		return false
	var delta=Vector2.ZERO
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT:
			drag=-2 if e.pressed else -1
			return true
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom+(.45 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -.45),-1.2,3.)
			return true
	elif e is InputEventMouseMotion and drag==-2: delta=e.relative
	elif e is InputEventScreenTouch:
		if e.index==rear_finger and not e.pressed:
			rear_finger=-1
			if not e.canceled and Time.get_ticks_msec()-pressed_at<270: cycle(g)
			return true
		if e.pressed and g.touch.enabled and g.touch.controls.camera.has_point(e.position):
			rear_finger=e.index
			pressed_at=Time.get_ticks_msec()
			return true
		if e.index==drag and not e.pressed:
			drag=-1
			return true
		if drag!=-1 or not e.pressed or e.position.y<165 or e.position.y>600: return false
		for rect in g.touch.controls.values():
			if rect.has_point(e.position): return false
		drag=e.index
		return true
	elif e is InputEventScreenDrag and e.index==drag: delta=e.relative
	else: return false
	orbit=wrapf(orbit-delta.x*.009,-PI,PI)
	elevation=clampf(elevation+delta.y*.006,-.2,.9)
	return true
func apply(g,dt,base,direction,up,look):
	if drag==-1:
		var stick=Vector2(g.pad.axis(JOY_AXIS_RIGHT_X,.18),g.pad.axis(JOY_AXIS_RIGHT_Y,.18)) if not g.social.blocked() else Vector2.ZERO
		orbit=lerp_angle(orbit,-stick.x*2.65,1.-exp(-dt*10.))
		elevation=lerpf(elevation,clampf(stick.y*.72,-.2,.72),1.-exp(-dt*10.))
	var t=g.sim.player.node.transform
	if (g.pad.rear() or Input.is_key_pressed(KEY_Z) or (rear_finger!=-1 and Time.get_ticks_msec()-pressed_at>=270)) and not g.social.blocked():
		g.cam.position=base.origin+up*1.65+direction*2.7
		return base.origin-direction*16.+up*.72
	if drag!=-1 or absf(orbit)>.012 or absf(elevation)>.012:
		var radius=(8.8 if view==1 else 6.5)+zoom
		var axis=direction.rotated(up,orbit)
		g.cam.position=base.origin-axis*radius*cos(elevation)+up*maxf(.65,2.25+radius*sin(elevation))
		return base.origin+up*.7+direction*4.5*maxf(0.,cos(orbit))
	if view==2 or view==3:
		g.cam.position=t*Vector3(0,1.34,-.75) if view==2 else t*Vector3(0,.58,-2.38)
		return t*Vector3(0,.74,-18)
	g.cam.position-=direction*(zoom+(2.5 if view==1 else 0.))
	g.cam.position+=up*(zoom*.23+(1.27 if view==1 else 0.))
	return look
