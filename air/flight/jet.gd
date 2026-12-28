extends RigidBody3D
const DEFAULT={"thrust":80000.,"area":32.,"lift":4.7,"drag":.023,"induced":.092,"stall":22.,"response":5.,"max_g":9.}
var tune=DEFAULT.duplicate()
var throttle=.73
var aim=Vector3.FORWARD
var manual=Vector3.ZERO
var instructor=true
var assist=Vector3.ONE
var released=Vector3.ZERO
var bank_gain=14.
var vertical_gain=5.
var yaw_gain=2.5
var upstream_drag=false
var speed=0.
var aoa=0.
var gs=1.
var lift=0.
var spool=-1.
var thrust=0.
var drag=0.
var stalled=false
var buffet=false
var mach=0.
var turn_rate=0.
var margin=0.
var previous_velocity=Vector3.ZERO
func warning_state(angle,limit,speed_mps):
	var fraction=absf(angle)/limit
	stalled=speed_mps>10. and fraction>=(.91 if stalled else 1.)
	buffet=speed_mps>10. and fraction>=(.72 if buffet else .8)
	margin=rad_to_deg(limit-absf(angle))
var controls=Vector3.ZERO
var elapsed_us=0
var hp=100.
var damage_fraction:
	get: return clampf(1.-hp*.01,0.,1.)
var callsign="RAVEN"
var kills=0
var deaths=0
var boost=false
var enabled=true
var sync_error=Vector3.ZERO
var sync_velocity=Vector3.ZERO
var sync_time=0.
var contact_resume_frame=0
func clear_impact():
	# Frozen bodies retain contacts until the next physics exchange.
	contact_resume_frame=Engine.get_physics_frames()+3
	if has_meta("momentum"): remove_meta("momentum")
	sync_time=0.
	sync_error=Vector3.ZERO
	sync_velocity=Vector3.ZERO
	controls=Vector3.ZERO
	released=Vector3.ZERO
	previous_velocity=linear_velocity
	stalled=false
	buffet=false
func _ready():
	mass=11500.
	inertia=Vector3(91000,110000,24000)
	linear_damp_mode=DAMP_MODE_REPLACE
	angular_damp_mode=DAMP_MODE_REPLACE
	linear_damp=0.
	angular_damp=0.
	can_sleep=false
	continuous_cd=true
	contact_monitor=true
	max_contacts_reported=4
	var col=CollisionShape3D.new()
	var shape=ConvexPolygonShape3D.new()
	var hull=PackedVector3Array()
	for pt in preload("res://assets/hull.json").data: hull.append(Vector3(pt[0],pt[1],pt[2]))
	var reduced=PackedVector3Array()
	for direction in [Vector3.LEFT,Vector3.RIGHT,Vector3.UP,Vector3.DOWN,Vector3.FORWARD,Vector3.BACK,Vector3(-1,0,1.2),Vector3(1,0,1.2)]:
		var point=hull[0]
		for v in hull:
			if v.dot(direction)>point.dot(direction): point=v
		if not reduced.has(point): reduced.append(point)
	shape.points=reduced
	col.shape=shape
	add_child(col)
func _integrate_forces(s):
	if not enabled: return
	var begin=Time.get_ticks_usec()
	var b=s.transform.basis.orthonormalized()
	var vel=b.transposed()*s.linear_velocity
	var omega=b.transposed()*s.angular_velocity
	speed=vel.length()
	aoa=atan2(-vel.y,maxf(1.,-vel.z))
	var rho=1.225*exp(-maxf(0.,s.transform.origin.y)/8800.)
	var pressure=.5*rho*speed*speed*tune.area
	var limit=deg_to_rad(tune.stall)
	var separation=smoothstep(limit*.81,limit*1.48,absf(aoa))
	warning_state(aoa,limit,speed)
	var height=clampf(s.transform.origin.y,0.,11000.)
	mach=speed/sqrt(401.87*(288.15-height*.0065))
	if previous_velocity.length_squared()>100 and speed>10.:
		turn_rate=lerpf(turn_rate,rad_to_deg(s.linear_velocity.angle_to(previous_velocity))/s.step,1.-exp(-s.step*5.))
	previous_velocity=s.linear_velocity
	var cl=clampf(.085+tune.lift*aoa,-1.7,1.7)*(1.-.81*separation)
	lift=pressure*cl
	var combat_band=lerpf(.47,1.,smoothstep(2000.,4550.,height))*smoothstep(.23,.55,mach)*(1.-smoothstep(.93,1.26,mach))
	drag=pressure*(tune.drag+(.010*smoothstep(.82,1.12,mach)-.007*smoothstep(1.15,1.95,mach))+tune.induced*cl*cl*(1.+(.88-.74*smoothstep(.60,.90,mach))*combat_band)+.58*separation+.34*pow(vel.x/maxf(speed,1.),2))
	gs=lift/(mass*9.81)
	boost=throttle>1.
	var commanded=minf(throttle,1.)+maxf(0.,throttle-1.)*1.65
	spool=commanded if spool<0. else lerpf(spool,commanded,1.-exp(-s.step*(2.6 if commanded>spool else 4.)))
	thrust=tune.thrust*spool*pow(rho/1.225,.65)*clampf(1.-speed/1050.+.54*smoothstep(1.,2.,mach),.48,1.05)
	thrust*=1.+combat_band*(.32+.12*smoothstep(.65,.9,mach))*smoothstep(.85,1.49,spool)
	thrust*=1.-.26*damage_fraction
	drag*=1.+.25*damage_fraction
	var normal=Vector3(0,-vel.z,vel.y).normalized()
	var force=normal*lift-vel.normalized()*drag+Vector3.FORWARD*thrust
	var cross_force=-pressure*1.18*vel.x/maxf(speed,1.)
	if upstream_drag:
		var axis=preload("res://vendor/axis_drag.gd").drag(vel,Vector3(tune.area*4.8,0.,0.),rho/1.225)
		force.x+=lerpf(cross_force,axis.x,.35)
	else: force.x+=cross_force
	s.apply_central_force(b*force)
	if sync_time>0.:
		var correction=sync_error*17.+(sync_velocity-s.linear_velocity)*6.
		s.apply_central_force(correction.limit_length(95.)*mass)
		sync_time-=s.step
	var authority=clampf(sqrt(pressure/260000.),.12,1.15)
	var rates=Vector3(manual.x*.7,manual.y*.46,manual.z*2.6)
	if instructor:
		var demand=aim.normalized()
		# Correct vertical flight-path error while banked, without using camera pose.
		demand.y+=clampf((demand.y-s.linear_velocity.normalized().y)*vertical_gain,-.18,.18)*absf(b.x.y)
		var d=b.transposed()*demand.normalized()
		var pitch=atan2(d.y,maxf(.04,-d.z))
		var turn=atan2(d.x,maxf(.04,-d.z))
		var bank=atan2(b.x.y,b.y.y)
		var horizontal=aim.dot((-b.z).cross(Vector3.UP).normalized())
		var desired_bank=-clampf(horizontal*bank_gain,-1.38,1.38)*smoothstep(.002,.064,absf(horizontal))
		var trim=clampf((mass*9.81*maxf(.1,b.y.y)/maxf(pressure,1.)-.085)/tune.lift,-.04,.14)
		rates.x=(pitch+trim)*2.85
		rates.y=-turn*yaw_gain
		rates.z=wrapf(desired_bank-bank,-PI,PI)*3.1
		if stalled: rates.x=-signf(aoa)*.38
	var max_pitch=minf(.86,tune.max_g*9.81/maxf(speed,30.))
	rates.x=clampf(rates.x,-max_pitch*.62,max_pitch)
	rates.y=clampf(rates.y,-.42,.42)
	rates.z=clampf(rates.z,-2.7,2.7)
	# Per-axis takeover precedes physical damping. Ramp back from the last command.
	var raw=manual*Vector3(.7,.46,2.6)
	raw.x=clampf(raw.x,-max_pitch*.62,max_pitch)
	raw.y=clampf(raw.y,-.42,.42)
	for axis in 3:
		if absf(manual[axis])>.04 or not instructor:
			assist[axis]=0.
			released[axis]=raw[axis]
		else:
			assist[axis]=move_toward(assist[axis],1.,s.step/.55)
		rates[axis]=lerpf(released[axis],rates[axis],smoothstep(0.,1.,assist[axis]))
	rates*=authority
	rates.z*=1.-.42*damage_fraction
	rates.x*=1.-.19*damage_fraction
	rates.x-=aoa*(.25+separation*2.7)
	rates.y-=vel.x/maxf(speed,10.)*1.8
	controls=rates
	var accel=(rates-omega)*Vector3(tune.response,tune.response,8.)
	s.apply_torque(b*(inertia*accel))
	elapsed_us=Time.get_ticks_usec()-begin
