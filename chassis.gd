extends RefCounted
# SI units. Power (kW), mass, tyre coefficient, aero load and drag (N per (m/s)^2), driven fraction at front.
const SETUP=[[532.,1010.,2.91,2.04,.98,.48],[628.,1180.,2.48,2.34,1.11,0.],[776.,1440.,2.78,2.88,1.23,.38],[690.,1240.,2.61,3.23,1.22,0.]]
# Launch, steering ratio, rack response, yaw inertia per kg, rear grip, brake strength.
const FEEL=[[10.2,1.11,4.3,2.34,1.12,1.09],[9.45,1.,3.85,2.78,1.085,1.0],[9.85,.94,3.35,3.25,1.155,1.13],[9.35,1.03,4.1,2.86,1.102,1.]]
# Neutral drift angle, added lock, extra lateral acceleration, response.
const DRIFT=[[.19,.16,5.,8.4],[.36,.24,9.,7.6],[.15,.14,4.,6.6],[.29,.21,8.,8.]]
var tune
var feel
var slide_release=0.
var lift_time=0.
var counter_time=0.
var restoring=false
const RATIOS=[2.46,1.95,1.63,1.36,1.15,1.]
const REDLINE=8300.
var mass
var spec
var axle
var track
var final_drive
var automatic=true
var shift_hold=0.
const SPRING=66.
const SAG=9.81/(4.*SPRING)
var stroke_rate=[0.,0.,0.,0.]
var initialized=false
var gear=1
var rpm=1100.
var shift_time=0.
var yaw=0. # Heading relative to road tangent. Positive is clockwise.
var rate=0.
const LOCK=.59
var pedal=0.
var brake_pressure=0.
var tire_force=[0.,0.]
var forward_accel=0.
var corner_accel=0.
var axle_load=[0.,0.]
var reverse_wait=0.
func steering_range(v):
	return feel[1]*(.042+(LOCK-.042)/(1.+pow(v/(15.7 if spec[5]==0. else 14.3),2.)))

var rack=0.
var wheel_input=0.
var height=0.
var heave=0.
var roll=0.
var pitch=0.
var roll_speed=0.
var pitch_speed=0.
var load=[0.,0.,0.,0.]
var travel=[0.,0.,0.,0.]
var spin=[0.,0.,0.,0.]
var skid_amount=[0.,0.,0.,0.]
var wheel_angle=[0.,0.,0.,0.]
var speed=0.
var beta=0.
var aero=0.
var hand=0.
var breakaway=0.
var hand_time=0.
var pull=0.
var sliding_distance=0.
var slide_best=0.
var slide_grace=0.
var contacts=4
var power=0.
var front_slip=0.
var rear_slip=0.

func _init(road,c,top):
	spec=SETUP[c.model]
	feel=FEEL[c.model]
	tune=DRIFT[c.model]
	mass=spec[1]
	axle=[1.92,2.12,2.23,2.24][c.model]*.616
	track=[.94,1.,1.01,1.055][c.model]*.946
	final_drive=REDLINE*TAU*.355/(60.*top)
	var t=road.frame(c.d,c.x)
	height=t.origin.y
	pitch=-t.basis.z.y
	roll=-t.basis.x.y

func shift(direction):
	if shift_time>0.: return
	var next=gear+direction
	if next==0: next=direction
	if (next<1 or gear<0) and speed>1.5: return
	if next< -1 or next>6: return
	gear=next
	shift_time=.102
	shift_hold=.32

func step(c,road,dt,input):
	# Store momentum in road coordinates, changing basis only after integration.
	var old=road.frame(c.d,c.x)
	var co=cos(yaw)
	var si=sin(yaw)
	var fwd=-old.basis.z.slide(Vector3.UP).normalized()
	var right=fwd.cross(Vector3.UP)
	var forward_speed=c.v*co+c.lateral*si
	var side_speed=c.lateral*co-c.v*si
	speed=Vector2(c.v,c.lateral).length()
	# Keyboard rack. Travel depends only on speed and input, never the route.
	var slip_amount=absf(beta)
	var rwd=spec[5]==0.
	var ready=smoothstep(9.,19.,forward_speed)*smoothstep(.006,.058,absf(rack)+absf(rate)*.22+absf(input.x)*.031)
	# Positive timer measures a coast, negative a brake tap. A sustained
	# brake or lift stays in grip. Only the return to power commits the car.
	var gas_tap=lift_time>=.065 and lift_time<=.36
	var brake_tap=lift_time<=-.032 and lift_time>=-.19
	var flick=input.y>.5 and (gas_tap or brake_tap) and absf(input.x)>.38 and ready>.35 and breakaway<.12
	var strength=.88 if brake_tap else lerpf(.42,1.,smoothstep(.065,.29,lift_time))
	if input.y<-.8 and (pedal>.4 or lift_time<0.): lift_time=minf(lift_time,0.)-dt
	elif input.y==0. and (pedal>.55 or lift_time!=0.):
		lift_time+=dt if lift_time>0. else (-dt if lift_time<0. else dt)
	else: lift_time=0.
	# Pull stores the entry strength until the rear tyres settle.
	if input.z>.5 and ready>.2:
		pull=1.
		hand_time=.16
	elif flick:
		pull=strength
		hand_time=.18
	else: hand_time=maxf(0.,hand_time-dt)
	var lever=hand_time>0.
	var against=input.x*beta<-.022
	# Negative time measures hands-off steering. Letting the wheel centre
	# should give a short coast through the apex, then unwind by itself.
	if against: counter_time=maxf(0.,counter_time)+dt
	elif absf(input.x)<.08 and not lever: counter_time=minf(0.,counter_time)-dt
	else: counter_time=0.
	if lever and not against:
		restoring=false
		slide_release=0.
	else:
		slide_release=move_toward(slide_release,1. if input.y<=0. else 0.,dt*9.)
		if breakaway>.03 and (slide_release>.58 or counter_time>.16 or counter_time< -1.12 or slip_amount>.74): restoring=true
	var target_slip=ready if lever else smoothstep(.022,.092,slip_amount)*minf(1.,breakaway*2.6)
	if restoring or forward_speed<10. or c.hit>.05 or c.jolt>.48: target_slip=0.
	breakaway=move_toward(breakaway,target_slip,dt*(18. if target_slip>breakaway else (5.8 if restoring else 2.6)))
	if restoring and slip_amount<.032 and breakaway==0.: restoring=false
	var drift_lock=smoothstep(.04,.24,slip_amount)*maxf(breakaway,float(restoring))
	var opposite=wheel_input*beta<0.
	var releasing=absf(input.x)<absf(wheel_input) or wheel_input*input.x<0.
	wheel_input=move_toward(wheel_input,input.x,dt*(9.5+drift_lock*3. if releasing else feel[2]*1.42+drift_lock*2.2))
	var extra=drift_lock*(.115 if opposite else (.062 if rwd else .04))
	var desired=(steering_range(speed)+extra)*wheel_input*(.51+.49*absf(wheel_input))
	rack=lerpf(rack,desired,1.-exp(-dt*36.))
	hand=move_toward(hand,input.z,dt*(6. if input.z>0. else 7.5))
	# In drive, hold the opposite pedal through a stop to change direction.
	var accelerator=input.y
	if automatic:
		if speed<1.4 and input.y*gear<0.:
			reverse_wait+=dt
			if reverse_wait>.16:
				gear=-1 if input.y<0. else 1
				shift_time=.07
				reverse_wait=0.
		else: reverse_wait=0.
		accelerator*=signf(gear)
	pedal=move_toward(pedal,maxf(0.,accelerator),dt*(5.6 if accelerator>0. else 14.))
	brake_pressure=move_toward(brake_pressure,maxf(0.,-accelerator),dt*8.)
	shift_time=maxf(0.,shift_time-dt)
	shift_hold=maxf(0.,shift_hold-dt)
	# Shift on road speed so wheelspin cannot trigger a premature shift.
	if automatic and gear>0 and shift_hold<=0. and hand<.1 and breakaway<.4:
		var coupled=absf(forward_speed)*RATIOS[gear-1]*final_drive*60./(TAU*.355)
		if gear<6 and coupled>7970. and input.y>0.:
			shift(1)
		elif gear>1 and coupled<5550.:
			shift(-1)
	var ratio=(5.1 if gear<0 else RATIOS[gear-1])*final_drive
	var engine_speed=absf(forward_speed)+minf((spin[2]+spin[3])*.5,maxf(0.,.91*REDLINE*TAU*.355/(60.*ratio)-absf(forward_speed)))
	rpm=lerpf(rpm,maxf(1100.,engine_speed*ratio*60./(TAU*.355)),1.-exp(-dt*24.))
	var rev=rpm/REDLINE
	var throttle=pedal*(1.-smoothstep(.97,1.,rev)) if shift_time<=0. else 0.
	var torque=c.engine_scale*spec[0]*1000./(REDLINE*TAU/60.)*(1.045-.64*pow(rev-.79,2.))
	power=torque*rpm*TAU/60000.*throttle
	var drive=signf(gear)*throttle*torque*ratio*.91/.355*(.24 if gear<0 else 1.)
	# Limit launch by driven-axle traction and let power fall off in tall gears.
	if gear>0:
		var launch=feel[0]
		drive=minf(drive*(.77+.09*breakaway),mass*launch*throttle)
		# Excess torque at a spinning rear tyre raises wheel speed instead of road speed.
		drive*=1.-[.06,.23,.11,.0][c.model]*breakaway
	var brake=brake_pressure
	var drag=(spec[4]*speed*(1.-.41*c.tow)+mass*.16/maxf(1.,speed))
	aero=spec[3]*speed*speed
	var lift=-9.81*mass-aero
	var roll_moment=0.
	var pitch_moment=0.
	var yaw_moment=0.
	var fx=0.
	var fy=0.
	contacts=0
	for i in 4:
		var front=i<2
		var x=track*(-1. if i%2==0 else 1.)
		var z=axle*(1. if front else -1.)
		var along=z*co-x*si
		var across=z*si+x*co
		var mount=old.origin+fwd*along+right*across
		mount.y=height+pitch*z-roll*x+.62
		var floor_y=road.cast(c.d+along,mount)
		var stroke=clampf(.62-(mount.y-floor_y),-.115,.115)
		var velocity=(stroke-travel[i])/dt if initialized else 0.
		stroke_rate[i]=lerpf(stroke_rate[i],velocity,1.-exp(-65.*dt))
		travel[i]=stroke
		var normal=0.
		if floor_y!=-INF and stroke>-.11:
			var bump=210.*maxf(0.,stroke-.072)
			normal=clampf(mass*(SPRING*(stroke+SAG)+3.94*stroke_rate[i]+bump),0.,mass*14.)
		load[i]=normal
		if normal>0.: contacts+=1
		lift+=normal
		roll_moment-=x*normal
		pitch_moment+=z*normal
	# Resolve tyres in axle pairs. The suspension still acts at all four
	# corners, but a single compressed wheel cannot wrench the steering.
	for j in 2:
		var front=j==0
		var first=2*j
		var z=axle if front else -axle
		var normal=load[first]+load[first+1]
		var static_load=(mass*9.81+aero)*.5
		var target=lerpf(static_load,normal,.28) if normal>0. else 0.
		axle_load[j]=lerpf(axle_load[j],target,1.-exp(-dt*19.)) if initialized else target
		var angle=rack if front else 0.
		var ca=cos(angle)
		var sa=sin(angle)
		var lat=side_speed+rate*z
		var u=forward_speed*ca+lat*sa
		var v=lat*ca-forward_speed*sa
		var slip=atan2(v,maxf(5.,absf(u)))
		if front: front_slip=slip
		else: rear_slip=slip
		var share=spec[5] if front else 1.-spec[5]
		var grip=c.suspension[j]*spec[2]*(1.02 if front else feel[4])
		var cap=grip*axle_load[j] if normal>0. else 0.
		var lock=0. if front else hand*(1.-.65*breakaway)
		var braking=mass*(brake*feel[5]*(12.4 if front else 8.5)+lock*9.+share*1.55*(1.-pedal))
		var request=drive*share*(1.-lock)-braking*clampf(u/1.4,-1.,1.)
		# Broad grip peak, followed by progressive sliding friction.
		var alpha=absf(slip)
		var corner=-cap*tanh(slip*(7.35 if front else 8.25))
		corner*=1.-.10*smoothstep(.16,.65,alpha)
		# The rear tyres regain lateral bite as the handbrake releases.
		if not front:
			var spin_loss=(.73+.16*pedal)*(1.-.73*smoothstep(.055,.55 if rwd else .46,alpha))
			corner*=1.-maxf(lock*.54,breakaway*spin_loss)
		else:
			corner*=1.-breakaway*(.10 if rwd else .21)*smoothstep(.08,.29,alpha)
		# Sidewall deflection builds over distance, instead of full lateral
		# force the instant the steering changes.
		var relaxation=(.92 if front else 1.16)/maxf(22.,absf(u))
		tire_force[j]=lerpf(tire_force[j],corner,1.-exp(-dt/relaxation)) if normal>0. else 0.
		var force=Vector2(request,tire_force[j]).limit_length(cap)
		var push=force.x*ca-force.y*sa
		var lateral=force.x*sa+force.y*ca
		fx+=push
		fy+=lateral
		yaw_moment+=z*lateral
		for i in [first,first+1]:
			var wheelspin=(0. if front else 8.*breakaway*pedal)
			spin[i]=move_toward(spin[i],wheelspin+clampf((absf(drive)*share-cap)/mass,0.,8.),dt*22.)
			skid_amount[i]=smoothstep(5.,13.,speed)*maxf(lock,smoothstep(.10,.29,alpha)) if load[i]>0. else 0.
			wheel_angle[i]=fmod(wheel_angle[i]+dt*(u+spin[i])*(1.-lock)/.355,TAU)
	initialized=true
	heave+=dt*lift/mass
	height+=dt*heave
	roll_speed+=dt*(roll_moment+.293*fy)/(mass*.57)
	pitch_speed+=dt*(pitch_moment+.308*fx)/(mass*1.62)
	roll+=dt*roll_speed
	pitch+=dt*pitch_speed
	# Use tyre yaw on entry. As the rear slides, damp yaw relative to
	# the actual velocity vector, so grip changes do not whip the tail back.
	var grounded=contacts*.25
	var slide=breakaway*grounded*smoothstep(9.,16.,forward_speed)
	var tail=signf(beta) if slip_amount>.035 else signf(wheel_input)
	var into=wheel_input*tail
	var velocity_scale=1.-.13*smoothstep(43.,72.,speed)
	var angle=velocity_scale*(tune[0]+tune[1]*into)*(.43+.57*pull)*(.08+.92*pedal)*(1.-.85*smoothstep(.67,1.24,-counter_time))
	# Centred steering runs wider. A brief opposite tap trims the radius
	# before sustained opposite lock commits to straightening.
	var open_line=(1.-smoothstep(0.,.9,into))*(1.-smoothstep(35.,55.,speed))
	var arc=slide*(wheel_input*tune[2]-tail*(open_line*6.5+maxf(0.,-into)*4.))
	# Perpendicular to velocity. Steering tightens or opens the line without
	# boosting speed. No curve lookahead or correction toward track centre.
	fx+=mass*arc*sin(beta)
	fy+=mass*arc*cos(beta)
	# Under power, soften the energy lost to sideways tyre scrub at speed.
	# Cancel only part of negative work, never braking, handbrake or drag.
	var scrub=maxf(0.,fy*sin(beta)-fx*cos(beta))
	var saved=scrub*.42*smoothstep(31.,61.,speed)*slide*pedal*(1.-hand)*(1.-brake)
	fx+=saved*cos(beta)
	fy-=saved*sin(beta)
	var turn_rate=(fx*sin(beta)+fy*cos(beta))/(mass*maxf(speed,8.))
	var free_yaw=yaw_moment/(mass*feel[3])-rate*1.05*grounded
	var target_rate=turn_rate+clampf((angle*tail-beta)*tune[3],-1.48,1.48)
	var blend=slide*smoothstep(.008,.085,slip_amount)
	if restoring:
		target_rate=turn_rate-clampf(beta*8.,-1.8,1.8)
		blend=grounded*smoothstep(.01,.09,slip_amount)
	rate+=dt*lerpf(free_yaw,(target_rate-rate)*15.,blend)
	forward_accel=fx/mass
	corner_accel=fy/mass
	c.v+=dt*((fx*co-fy*si-drag*c.v)/mass+9.81*old.basis.z.y)
	c.lateral+=dt*((fx*si+fy*co-drag*c.lateral)/mass-9.81*old.basis.x.y)
	c.d+=dt*c.v/maxf(.65,1.-road.bend(c.d)*c.x)
	c.x+=dt*c.lateral
	var next=road.frame(c.d)
	var turn=-fwd.signed_angle_to((-next.basis.z).slide(Vector3.UP).normalized(),Vector3.UP)
	var vel=Vector2(c.v,c.lateral).rotated(-turn)
	c.v=vel.x
	c.lateral=vel.y
	yaw=wrapf(yaw+dt*rate-turn,-PI,PI)
	c.hit=maxf(0.,c.hit-dt)
	var edge=8.32-track*absf(co)-1.88*absf(si)
	if absf(c.x)>edge:
		var side=signf(c.x)
		c.x=edge*side
		var impact=maxf(0.,c.lateral*side)
		if impact>1. or (c.hit<=0. and impact>.12 and absf(c.v)>14.):
			c.hit=.28
			c.jolt=minf(1.,impact*.11)
			var corner=-signf(side*si)*axle*1.41
			c.dent(Vector2(side*signf(co)*track,corner),impact,Vector2(side*co,-side*si),c.v)
			roll_speed-=side*minf(1.4,impact*.16)
		c.lateral-=1.06*impact*side
		c.v=move_toward(c.v,0.,impact*.36)
		rate-=sin(2.*yaw)*minf(impact*.105,1.2)
		breakaway=0.
	speed=Vector2(c.v,c.lateral).length()
	beta=wrapf(yaw-atan2(c.lateral,c.v),-PI,PI)
	c.drift=smoothstep(.085,.36,absf(beta))*smoothstep(6.,16.,speed) if forward_speed>0. else 0.
	c.steering=rack/LOCK
	if breakaway>.14 and absf(beta)>.145 and speed>12. and c.hit<=0.:
		sliding_distance+=speed*dt
		slide_grace=.55
		slide_best=maxf(slide_best,sliding_distance)
	else:
		slide_grace=maxf(0.,slide_grace-dt)
		if slide_grace==0. or c.hit>0.: sliding_distance=0.
