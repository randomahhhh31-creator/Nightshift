extends RigidBody3D
# One aircraft. Forces come from two half wings, a tail, a fin and an engine. The flight computer
# only moves control surfaces, so authority falls with airspeed and with damage by itself.
# See docs/AIR_FLIGHT_MODEL.md for the reasoning and the reference numbers.
const Airframe=preload("res://flight/airframe.gd")
const Hull=preload("res://flight/hull.gd")
const Stores=preload("res://combat/stores.gd")
# The position in this list crosses the network. Add new aircraft at the end.
const NAMES=["raven","warden","gnat","spectre","shrike","boreal","longbow","orca","falchion","mule","dart","sable","bronco","kestrel","wasp","cicada"]
static var FRAMES=NAMES.map(func(n): return load("res://flight/airframes/%s.tres"%n))
static var DEFAULT=FRAMES[0].numbers()
var frame=FRAMES[0]
var frame_id=0
var tune=DEFAULT.duplicate()
var hull=Hull.new()
var stores=Stores.new()
var team=-1 # Same number, same side. -1 fights everyone.
var pace=1. # Slow speeds of this aircraft compared with the Raven
# Pilot demands
var throttle=.73
var aim=Vector3.FORWARD
var manual=Vector3.ZERO
var instructor=true
var limiter=true # Keeps angle of attack and g inside safe limits
var gear=false
var brake=false
var assist=Vector3.ONE
var released=Vector3.ZERO
# Thrust vectoring demands, see steer_nozzles()
enum {COMPUTER,FIXED}
const VECTOR_NAMES=["AUTO","OFF"]
var vectoring=COMPUTER
var hold=false # Vectoring control held: the stick points the nozzles, and the nose may go far past the stall
var nozzle=Vector3.ZERO # Where the nozzles are, as the share of their travel that pitches, yaws and rolls
var reach=0. # How far the airspeed allows the post-stall control to work, 0 to 1
var broadside=0. # Load if the aircraft were turned flat against the air now, as a share of its g limit
# Measured state for the HUD, sound and AI
var speed=0.
var aoa=0.
var slip=0.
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
var pressure=0.
var grounded=0 # Wheels touching
var touchdown=0. # Strongest sink rate at a wheel since it was last read
var gear_out=0.
var clearance=1000.
var surfaces=Vector3.ZERO # Elevator, rudder, aileron, each -1 to 1
var controls=Vector3.ZERO # Rates the flight computer is asking for
var previous_velocity=Vector3.ZERO
var elapsed_us=0
var hp=100.
var damage_fraction:
	get: return clampf(1.-hp*.01,0.,1.)
var callsign="RAVEN"
var kills=0
var deaths=0
var boost=false
var heat=0. # Afterburner heat, 0 cold to 1 overheated
var cooked=false # Overheated. Dry thrust only until it has cooled to REARM.
const CTL=preload("res://tuning/controls.tres")
static var REARM=CTL.burner_rearm_heat
var enabled=true
var terrain
var skin
var accel=Vector3.ZERO # Smoothed acceleration, for leading a turning target
var scrape=0. # Hardest body contact since it was last read, metres per second
var shape_node
var gust=Vector3.ZERO # Air movement inside cloud, set by the weather
var along=1. # 1 flying forward, 0 flat against the air, -1 sliding backward
var sync_error=Vector3.ZERO
var sync_velocity=Vector3.ZERO
var sync_time=0.
var contact_resume_frame=0
func warning_state(angle,limit,speed_mps):
	var fraction=absf(angle)/limit
	stalled=speed_mps>10. and fraction>=(.91 if stalled else 1.)
	buffet=speed_mps>10. and fraction>=(.72 if buffet else .8)
	margin=rad_to_deg(limit-absf(angle))
func clear_impact():
	# Frozen bodies retain contacts until the next physics exchange.
	contact_resume_frame=Engine.get_physics_frames()+3
	if has_meta("momentum"): remove_meta("momentum")
	sync_time=0.
	sync_error=Vector3.ZERO
	sync_velocity=Vector3.ZERO
	controls=Vector3.ZERO
	surfaces=Vector3.ZERO
	nozzle=Vector3.ZERO
	released=Vector3.ZERO
	previous_velocity=linear_velocity
	accel=Vector3.ZERO
	scrape=0.
	stalled=false
	buffet=false
	grounded=0
	touchdown=0.
	gust=Vector3.ZERO
# Jets work as in War Thunder: the afterburner never overheats, and what limits it is fuel. For a jet
# `heat` is the share of the tank used up, and `cooked` means it is dry and the engine has stopped.
# Propeller aircraft keep the old rule: emergency power overheats the engine and has to cool.
func demand():
	if not cooked: return throttle
	return minf(throttle,1.) if frame.propeller else 0.
# Share of a tank burned each second. Thin air at height lets less fuel through.
func burn_rate():
	var full=1./(frame.tank*60.)*pow(exp(-maxf(0.,position.y)/8800.),.6)
	return full if demand()>1. else full*lerpf(.06,.27,clampf(demand(),0.,1.))
# Seconds left: of fuel at the present throttle for a jet; for a propeller aircraft of emergency
# power, or until it can be used again.
func burner_left():
	if not frame.propeller: return (1.-heat)/burn_rate()
	return (heat-REARM)*frame.burner_cool if cooked else (1.-heat)*frame.burner_time
func warm(dt):
	boost=demand()>1. and hull.power()>0.
	if not frame.propeller:
		if hull.power()>0.: heat=minf(1.,heat+burn_rate()*dt)
		cooked=heat>=1.
		return
	if boost:
		heat=minf(1.,heat+dt/frame.burner_time)
		if heat>=1.: cooked=true
	elif spool<1.06:
		heat=maxf(0.,heat-dt/frame.burner_cool)
		if heat<=REARM: cooked=false
func fit(id):
	frame_id=clampi(id,0,FRAMES.size()-1)
	frame=FRAMES[frame_id]
	tune=frame.numbers()
	mass=frame.mass
	inertia=frame.inertia
	pace=frame.pace()
	stores.fit(frame,hull,stores.kit)
	shape()
func _init(): stores.fit(frame,hull)
func _ready():
	mass=frame.mass
	inertia=frame.inertia
	center_of_mass_mode=CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass=Vector3.ZERO
	linear_damp_mode=DAMP_MODE_REPLACE
	angular_damp_mode=DAMP_MODE_REPLACE
	linear_damp=0.
	angular_damp=0.
	can_sleep=false
	continuous_cd=true
	contact_monitor=true
	max_contacts_reported=4
	physics_material_override=PhysicsMaterial.new()
	physics_material_override.friction=.35
	shape_node=CollisionShape3D.new()
	add_child(shape_node)
	shape()
# A small convex body: nose, belly, spine, tail and the tips of the wings.
func shape():
	if not shape_node: return
	var points=PackedVector3Array()
	var body=frame.boxes[0]
	var low=body.position.y
	var nose=body.position.z
	points.append(Vector3(0,low+body.size.y*.45,nose))
	points.append(Vector3(0,low,nose*.3))
	points.append(Vector3(0,low+body.size.y*.34,frame.tail())) # Tails sweep up, or every landing would scrape
	points.append(Vector3(0,body.end.y,nose*.45))
	points.append(Vector3(0,frame.boxes[5].end.y,frame.boxes[5].end.z))
	for i in [1,2,3,4]:
		var box=frame.boxes[i]
		var tip=box.position.x if i%2==1 else box.end.x
		points.append(Vector3(tip,box.get_center().y,box.end.z))
		if i<3: points.append(Vector3(tip,box.get_center().y,box.end.z-1.6))
	var solid=ConvexPolygonShape3D.new()
	solid.points=points
	shape_node.shape=solid
# Lift coefficient over any angle: a straight line, a rounded top, then a flat plate.
func lift_curve(angle,limit):
	var sep=smoothstep(limit*.86,limit*1.5,absf(angle))
	var attached=clampf(frame.lift_zero+tune.lift*angle,-frame.lift_max,frame.lift_max)
	return Vector2(lerpf(attached,1.05*sin(2.*angle),sep),sep)
func _integrate_forces(s):
	if not enabled: return
	var begin=Time.get_ticks_usec()
	var dt=s.step
	var b=s.transform.basis.orthonormalized()
	var inv=b.transposed()
	var height=s.transform.origin.y
	var vel=inv*(s.linear_velocity-gust)
	var omega=inv*s.angular_velocity
	speed=vel.length()
	var v=maxf(speed,1.)
	aoa=atan2(-vel.y,maxf(1.,-vel.z)) if vel.z<=0. else atan2(-vel.y,-vel.z)
	slip=asin(clampf(vel.x/v,-1.,1.))
	var rho=1.225*exp(-maxf(0.,height)/8800.)
	pressure=.5*rho*speed*speed*tune.area
	var limit=deg_to_rad(tune.stall)
	warning_state(aoa,limit,speed)
	mach=speed/sqrt(401.87*(288.15-clampf(height,0.,11000.)*.0065))
	if previous_velocity.length_squared()>100. and speed>10.:
		turn_rate=lerpf(turn_rate,rad_to_deg(s.linear_velocity.angle_to(previous_velocity))/dt,1.-exp(-dt*5.))
	if s.get_contact_count()>0:
		for i in s.get_contact_count(): scrape=maxf(scrape,(s.get_contact_collider_velocity_at_position(i)-previous_velocity).dot(s.get_contact_local_normal(i)))
	else: accel=accel.lerp((s.linear_velocity-previous_velocity)/dt,1.-exp(-dt*9.))
	previous_velocity=s.linear_velocity
	clearance=height-terrain.ground(s.transform.origin.x,s.transform.origin.z) if terrain else 1000.
	# Within one wingspan of the ground the wing leaks less lift around its tips.
	var cushion=clampf(1.-clearance/frame.span,0.,1.) if clearance<frame.span else 0.
	# Half wings. Each sees its own angle of attack, so roll damping, wing drop near the stall and
	# the pull toward a shot-up wing all follow from the geometry.
	var arm=frame.span*.21
	var left=lift_curve(atan2(-(vel.y-omega.z*arm),maxf(1.,absf(vel.z)))*(1. if vel.z<=0. else -1.),limit)
	var right=lift_curve(atan2(-(vel.y+omega.z*arm),maxf(1.,absf(vel.z)))*(1. if vel.z<=0. else -1.),limit)
	if vel.z>0.:
		left.y=1.
		right.y=1.
	var cl_left=left.x*hull.wing(1)
	var cl_right=right.x*hull.wing(2)
	var cl=(cl_left+cl_right)*.5
	var separation=(left.y+right.y)*.5
	lift=pressure*cl*(1.+.12*cushion)
	# Lift drag is set so that, with the real thrust, turns match published F-16 specific excess power at 4.6 km.
	var band=lerpf(.47,1.,smoothstep(2000.,4550.,clampf(height,0.,11000.)))*smoothstep(.23,.55,mach)*(1.-smoothstep(.93,1.26,mach))
	var cd=tune.drag+(.010*smoothstep(.82,1.12,mach)-.007*smoothstep(1.15,1.95,mach))+(frame.wave-1.)*.05*smoothstep(.8,1.05,mach)
	cd+=tune.induced*cl*cl*(1.+(1.16-.76*smoothstep(.60,.90,mach))*band)*(1.-.42*cushion)
	cd+=tune.induced*cl*cl*.9*smoothstep(.95,1.3,mach) # Lift costs about twice as much above the speed of sound
	cd+=1.9*separation*pow(sin(aoa),2.)+.34*pow(vel.x/v,2.)+hull.rough()
	cd+=.022*gear_out+(frame.brake if brake else 0.)+stores.burden()
	drag=pressure*cd
	gs=lift/(mass*9.81)
	warm(dt)
	var asked=demand()
	var commanded=minf(asked,1.)+maxf(0.,asked-1.)*frame.afterburner
	spool=commanded if spool<0. else lerpf(spool,commanded,1.-exp(-dt*(frame.spool_up if commanded>spool else frame.spool_down)))
	if frame.propeller:
		# A propeller turns power into thrust, so it pulls hard when slow and fades as speed rises.
		# The tips lose their grip near the speed of sound.
		# Superchargers keep most of the power up to about 6 km.
		thrust=minf(tune.thrust,frame.power*.84/maxf(speed,20.))*spool*pow(rho/1.225,.22)*(1.-.75*smoothstep(.55,.78,mach))
	else:
		thrust=dash(tune.thrust*pow(rho/1.225,.65)*Airframe.ram(spool,mach),height)
	thrust*=hull.power()
	var normal=Vector3(0,-vel.z,vel.y).normalized()
	var force=normal*lift-vel/v*drag+Vector3.FORWARD*thrust
	var push=swing() if vectored() else Vector3.ZERO
	if push!=Vector3.ZERO: force+=Vector3(push.y,-push.x,0.)/maxf(.1,nozzle_arm)-Vector3.FORWARD*thrust*(1.-sqrt(maxf(0.,1.-(push.x*push.x+push.y*push.y)/pow(maxf(1.,thrust*nozzle_arm),2.))))
	force.x-=pressure*1.18*vel.x/v*(.45+.55*hull.tail(5))
	along=clampf(-vel.z/v*3.,-1.,1.)
	s.apply_central_force(b*force)
	if sync_time>0.:
		var correction=sync_error*17.+(sync_velocity-s.linear_velocity)*6.
		s.apply_central_force(correction.limit_length(95.)*mass)
		sync_time-=dt
	# Moments the air applies on its own: stability, damping and uneven wings.
	var tail=(hull.tail(3)+hull.tail(4))*.5
	var fin=hull.tail(5)
	var span=frame.span
	var chord=frame.chord
	var air=Vector3(
		pressure*chord*(-frame.pitch_stability*sin(aoa)*(.35+.65*tail)-(1.2+4.3*tail)*omega.x*chord*.5/v),
		pressure*span*(-frame.yaw_stability*sin(slip)*(fin-.12)-(.1+.34*fin)*omega.y*span*.5/v),
		pressure*.5*(cl_right-cl_left)*arm+pressure*span*.06*sin(slip)*clampf(aoa*4.,-1.,1.)*fin)
	var rates=command(b,s.linear_velocity,rho,limit,dt)
	controls=rates
	# Flight computer: find the surface deflections that would produce the wanted rates.
	var ailerons=(hull.aileron(1)+hull.aileron(2))*.5
	var stick=1.-.72*separation
	var power=Vector3(pressure*chord*frame.pitch_power*tail,pressure*span*frame.yaw_power*fin*(1.-.5*separation),pressure*span*frame.roll_power*(ailerons*.8*stick+tail*.2)*(.5 if hull.lost(1) or hull.lost(2) else 1.))
	var need=inertia*((rates-omega)*Vector3(tune.response,tune.response,8.))-air
	var quiet=smoothstep(12.,45.*pace,speed) if grounded else 1.
	if vectored():
		steer_nozzles(need,power,omega,dt)
		# The surfaces do whatever the nozzles leave undone.
		need-=swing()
	for i in 3:
		var goal=clampf(need[i]/maxf(power[i],1.),-1.,1.)*quiet
		surfaces[i]=move_toward(surfaces[i],goal,dt*13.)
	var torque=air+power*surfaces
	if vectored(): torque+=swing()
	s.apply_torque(b*torque)
	if gear_out>.9 and clearance<14.: roll_wheels(s,b,dt)
	else: grounded=0
	gear_out=move_toward(gear_out,1. if gear and not hull.gear_broken() else 0.,dt*.8)
	elapsed_us=Time.get_ticks_usec()-begin
# Thrust vectoring. The nozzles turn the thrust, so their moment depends on the engine alone and not
# on the airspeed. That is what still points the nose when the air no longer can.
func vectored(): return frame.vector_pitch>0.
var nozzle_arm:
	get: return frame.nozzles[0].z
func nozzle_power(): return thrust*nozzle_arm*Vector3(sin(deg_to_rad(frame.vector_pitch)),sin(deg_to_rad(frame.vector_yaw)),sin(deg_to_rad(frame.vector_pitch))*absf(frame.nozzles[0].x)/nozzle_arm)
func swing(): return nozzle*nozzle_power()
# Hands off, the flight computer points them wherever the nose has to go. While the vectoring control is
# held, the pitch and roll controls point them: full stick is full travel, both nozzles together for
# pitch, one up and one down for roll. They ease back only as the turn reaches its fastest safe rate.
# Too fast for that, see by_hand(), the flight computer keeps them and the stick flies the usual way.
func steer_nozzles(need,power,omega,dt):
	var goal=Vector3.ZERO
	var most=nozzle_power()
	var hand=by_hand()
	if vectoring==COMPUTER and not grounded:
		for i in 3:
			if most[i]<=0.: continue
			goal[i]=clampf(need[i]/maxf(1.,power[i]+most[i]),-1.,1.)
			if hand>0. and i!=1 and absf(manual[i])>.04:
				var top=frame.post_stall_rate if i==0 else 2.
				goal[i]=lerpf(goal[i],clampf(manual[i]*clampf((top-omega[i]*signf(manual[i]))/(top*.4),-.5,1.),-1.,1.),hand)
	# Pitch and roll share the same up and down travel.
	goal.z=clampf(goal.z,absf(goal.x)-1.,1.-absf(goal.x))
	var step=Vector3(1./frame.vector_pitch,1./maxf(1.,frame.vector_yaw),1./frame.vector_pitch)*frame.vector_speed*dt
	for i in 3: nozzle[i]=move_toward(nozzle[i],goal[i],step[i])
# 0 with the normal limits, 1 with the post-stall limits. Held, or so slow that only the engines still
# point the nose. Then it needs no control: the aircraft simply keeps obeying.
func loose():
	if not vectored() or vectoring==FIXED or grounded: return 0.
	return maxf(by_hand(),reach*smoothstep(92.,66.,speed))
# Vectoring by hand can turn the aircraft flat against the air. Where that would break the g limit it is
# locked, and the HUD says so. 0 locked, 1 fully free.
const LOCKED=.25
func asks_hand(): return hold and vectored() and vectoring!=FIXED and not grounded
func by_hand(): return smoothstep(LOCKED,.8,reach) if asks_hand() else 0.
func hand_locked(): return asks_hand() and reach<=LOCKED
# Metres per second at which it unlocks, at this height and weight.
func hand_speed(): return speed*sqrt(1.036/maxf(broadside,.01))
# For the network: vectoring off, vectoring held and the choice of guns in one byte.
func switches(): return vectoring|(int(hold)<<1)|(stores.gun_mode<<2)
func take_switches(bits):
	vectoring=bits&1
	hold=bool(bits&2)
	stores.gun_mode=mini((bits>>2)&3,2)
# Past the speed of sound the engine makes up for the drag of the bare aircraft and adds a steady push
# that fades out toward the top speed of the type, and in hard turns. Nothing changes below Mach 0.88.
func velocity_direction(): return linear_velocity.normalized() if speed>1. else -basis.z
func dash(push,height):
	if frame.dash<=0. or mach<.88: return push
	var high=clampf(height/9000.,0.,1.)
	var lit=smoothstep(1.02,1.4,spool)
	var top=lerpf(minf(frame.dash_low,1.02),lerpf(1.,frame.cruise,high),high)
	top=lerpf(top,lerpf(frame.dash_low,frame.dash,high),lit)
	var bare=pressure*(tune.drag+.010*smoothstep(.82,1.12,mach)-.007*smoothstep(1.15,1.95,mach)+(frame.wave-1.)*.05*smoothstep(.8,1.05,mach))
	var load=(accel.slide(velocity_direction())+Vector3.UP*9.81).length()/9.81
	var want=bare+mass*frame.surge*(1.-smoothstep(2.,5.,load))*lerpf(.45,1.,lit)*clampf((top-mach)/.3,-1.,1.)
	want*=smoothstep(.55,1.,spool) # Only with the throttle up. Pulled back, it slows down like anything else.
	var own=push*(1.-smoothstep(top,top+.1,mach))
	var helped=maxf(own,want) if mach>.98 else lerpf(push,maxf(push,want),smoothstep(.88,.98,mach))
	# The added push is stronger than gravity, so it is for level flight and dives only. Climbing, the
	# engine is on its own: without this a supersonic jet gained speed straight up for ever.
	return lerpf(helped,own if mach>.98 else push,smoothstep(.06,.4,velocity_direction().y))
# Turns the pilot's wish into body rates. The instructor plans one acceleration for the flight
# path, rolls the wings to point lift along it, then pulls.
func command(b,velocity,rho,limit,dt):
	var v=maxf(speed,30.)
	var weight=mass*9.81
	# Rate at which the flight path itself is curving upward in the aircraft's own frame.
	var path=(lift/mass-9.81*b.y.y)/v
	var top=limit*CTL.limiter_aoa
	var by_g=(tune.max_g*weight/maxf(pressure,1.)-frame.lift_zero)/tune.lift
	var high=minf(top,by_g)
	var low=-minf(limit*.55,(tune.max_g*.4*weight/maxf(pressure,1.)+frame.lift_zero)/tune.lift)
	var max_pitch=minf(.95,tune.max_g*9.81/v*1.12)
	# Broadside to the air at high speed would tear the wings off. The slower, the more is allowed.
	broadside=1.9*pressure/(tune.max_g*weight)
	reach=smoothstep(1.15,.8,broadside)
	var free=loose()
	if free>0.:
		high=lerpf(high,maxf(high,deg_to_rad(frame.post_stall)),free)
		max_pitch=lerpf(max_pitch,frame.post_stall_rate,free)
	var full=Vector3(lerpf(minf(.78,max_pitch),max_pitch,free),.46,frame.roll_rate*(.55+.45*smoothstep(60.*pace,170.*pace,speed)))
	var raw=manual*full
	var rates=raw
	if instructor:
		# What the wing can turn it by. Steep or upside down it uses all the lift, up to the limiter, like a
		# pilot who holds the stick back. Gravity helps over the top.
		var steep=maxf(smoothstep(.2,.7,absf(b.z.y)),smoothstep(0.,.4,-b.y.y))
		var able=pressure*frame.lift_max*lerpf(.92,1.,steep)/(mass*v)+9.81*maxf(0.,-b.y.y)/v+steep*maxf(0.,top-aoa)*1.6
		rates=instruct(b,v,minf(max_pitch,lerpf(clampf(able,.05,.95),frame.post_stall_rate,free)),full)
		# While the pilot holds pitch or yaw, do not roll or yaw back toward the aim against it.
		var quiet=smoothstep(0.,1.,minf(assist.x,assist.y))
		rates.z*=quiet
		rates.y*=smoothstep(0.,1.,assist.x)
		if stalled and not grounded and free<.2: rates.x=-signf(aoa)*.4
	# Per-axis takeover. Ramp back from the last command so letting go never kicks.
	for axis in 3:
		if absf(manual[axis])>.04 or not instructor:
			assist[axis]=0.
			released[axis]=raw[axis]
		else: assist[axis]=move_toward(assist[axis],1.,dt/CTL.takeover_time)
		rates[axis]=lerpf(released[axis],rates[axis],smoothstep(0.,1.,assist[axis]))
	if (limiter or instructor) and not grounded and speed>25.:
		var kept=clampf(rates.x,path-(aoa-low)*4.5,path+(high-aoa)*4.5) if low<high else 0.
		# Pitching by hand with the nozzles has no such limit: held long enough, the nose goes all the way
		# round. With one it stood still at the top of a flip until the flight path had caught up.
		rates.x=lerpf(kept,rates.x,smoothstep(0.,.4,by_hand())) if absf(manual.x)>.04 else kept
	# Far past the stall, roll about the flight path and not about the nose. Otherwise a roll turns
	# straight into sideslip.
	if free>0. and aoa>0.:
		rates.y+=rates.z*sin(aoa)*free
		rates.z*=lerpf(1.,cos(aoa),free)
	rates.y+=slip*-1.8*along if absf(manual.y)<.04 else 0. # Turned the other way round while it slides backward
	return rates
# The direction to hand the instructor for a wish that may lie far behind, and the side it turns to.
# Beyond 137 degrees the aircraft keeps turning the way it already goes, so a wish that wanders
# around the tail cannot make it reverse. Pilots and the AI both pass their aim through this.
func plan(wish,way):
	var nose=-basis.z
	var gap=nose.angle_to(wish)
	var side=wish.slide(nose)
	if gap<2.4 or way==Vector3.ZERO:
		if side.length()>.05: way=side.normalized()
		elif way==Vector3.ZERO: way=basis.x
	else:
		way=way.slide(nose)
		way=way.normalized() if way.length()>.05 else basis.x
	return [wish if gap<1.75 else (nose*cos(1.75)+way*sin(1.75)).normalized(),way]
func instruct(b,v,able,full):
	var nose=-b.z
	var goal=aim.normalized()
	# The nose rides above the flight path. Lift the mark a little so level aim holds height, mostly in turns.
	if not grounded: goal=(goal+Vector3.UP*clampf((goal.y-linear_velocity.normalized().y)*lerpf(.45,2.2,absf(b.x.y)),-.02,.07)).normalized()
	var gap=nose.angle_to(goal)
	# Where the nose is about to be: what is left to turn once its own swing is counted.
	var spin=angular_velocity-b.z*angular_velocity.dot(b.z)
	var soon=nose.rotated(spin.normalized(),spin.length()*CTL.lead_seconds) if spin.length_squared()>.00001 else nose
	var toward=goal-soon*soon.dot(goal)
	toward=toward.normalized() if toward.length_squared()>.0000001 else Vector3.ZERO
	if grounded:
		var steer=toward*gap
		# Light propeller aircraft need more elevator to lift the nose off the wheels, or they never leave the ground in time.
		var heave=3. if frame.propeller else 1.
		return Vector3(clampf(steer.dot(b.y)*2.2*heave,-.1,.3*heave)*smoothstep(48.*pace,66.*pace,speed),clampf(-steer.dot(b.x)*1.6,-.5,.5),clampf(-atan2(b.x.y,b.y.y)*2.,-.5,.5))
	# Fast while far away, slowing in time to stop on the mark.
	var want=minf(gap*CTL.chase_gain,minf(able,sqrt(gap)*CTL.approach_gain))
	# Lift needed to swing the path that way and to carry the aircraft.
	var up=Vector3.UP-nose*nose.y
	var side=toward*want*v*smoothstep(.006,CTL.bank_reach,gap)
	var climb=side.dot(up.normalized()) if up.length()>.05 else 0.
	var need=side+up*9.81
	if up.length()>.05:
		# Push gently for a target just below. Roll over and pull for one far below.
		var total=climb+9.81*up.length()
		var roll_over=smoothstep(.35,.7,gap)
		need+=up.normalized()*(lerpf(maxf(total,3.4),total,roll_over)-total)
	var x=need.dot(b.x)
	var y=need.dot(b.y)
	var turn=atan2(-x,y)*smoothstep(1.,5.,Vector2(x,y).length())
	var roll=signf(turn)*minf(absf(turn)*CTL.roll_gain,sqrt(absf(turn))*3.)-angular_velocity.dot(b.z)*CTL.roll_damping
	var fine=1.-.75*smoothstep(.07,.25,gap)
	# Flying on the nozzles the roll is slow to answer. Chasing the last few degrees with it rocked the
	# aircraft from side to side, so close to the mark the roll is left alone.
	roll*=lerpf(1.,smoothstep(.02,.3,gap),loose())
	return Vector3(clampf(toward.dot(b.y)*want,-full.x*.62,full.x*1.2),clampf(-toward.dot(b.x)*want*fine,-full.y*.9,full.y*.9),clampf(roll,-full.z,full.z))
# Three sprung wheels. Rays find the runway deck, terrain or anything else solid.
func roll_wheels(s,b,dt):
	var space=s.get_space_state()
	var steering=clampf(controls.y,-.5,.5)*lerpf(1.,.12,smoothstep(8.,60.,speed))
	grounded=0
	for i in 3:
		var hub=b*frame.wheels[i]
		var start=s.transform.origin+hub+b.y*1.1
		var ask=PhysicsRayQueryParameters3D.create(start,start-b.y*1.35,1,[get_rid()])
		var hit=space.intersect_ray(ask)
		if not hit: continue
		var squash=1.35-start.distance_to(hit.position)
		var at=hit.position-s.transform.origin
		var v=s.linear_velocity+s.angular_velocity.cross(at)
		var sink=-v.dot(hit.normal)
		grounded+=1
		touchdown=maxf(touchdown,sink)
		var share=mass*(.16 if i==0 else .42)
		var load=maxf(0.,squash*share*62.+sink*share*(9. if sink>0. else 5.))
		var ahead=-b.z.slide(hit.normal).normalized()
		if i==0: ahead=ahead.rotated(hit.normal,steering)
		var across=ahead.cross(hit.normal)
		var grip=clampf(-v.dot(across)*share*.22/dt,-load*.85,load*.85)
		var roll=v.dot(ahead)
		var drag_force=clampf(-roll*share*.3/dt,-load,load)*((.42 if not frame.propeller else .26) if brake else .018)
		s.apply_force(hit.normal*load+across*grip+ahead*drag_force,at)
