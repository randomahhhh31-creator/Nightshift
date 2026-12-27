extends RefCounted
const NAMES=["Kestrel RS","Mako Turbo","Vela GT","Strada XR"]
const STYLE=["AGILE   /   SHORT WHEELBASE","DRIFT   /   LOOSE REAR","STABLE   /   GRAND TOURER","AERO   /   HIGH SPEED"]
const PAINT=["54e8dc","ff4933","f5f2e9","ffbc17"]
# Maximum m/s, launch acceleration, corner grip, for rival pacing.
const TOP=[68.,72.,75.,77.]
const SPEC=[[57.,12.9,1.13],[64.,11.9,1.00],[69.,9.2,1.04],[77.,12.5,1.015]]
const Chassis=preload('res://chassis.gd')
var grid_keys={}
var remote_input=Vector3.ZERO
var chassis
var road
var cars=[]
var clock=0.
var laps=1
var finished=0
var collisions=true
var player
var rng=RandomNumberGenerator.new()
class Car:
	var model=0
	var d=0.
	var x=0.
	var v=0.
	var lateral=0.
	var steering=0.
	var drift=0.
	var tow=0.
	var braking=false
	var jolt=0.
	var twist=0.
	var residual=0.
	var dents=[]
	var damage_version=0
	var predicted=false
	var crash=0.
	# Engine, steering, rear suspension, body. Contact speeds in m/s.
	var wear=Vector4.ZERO
	var strikes=[]
	var engine_scale=1.
	var suspension=Vector2.ONE
	var wheel_damage=Vector4.ZERO
	var motor
	func dent(local,velocity,normal=Vector2.ZERO,sweep=0.):
		if predicted: return
		if velocity<1.6 and absf(sweep)<12.: return
		if normal.is_zero_approx(): normal=local.normalized()
		crash=maxf(crash,velocity)
		var drag=clampf(absf(sweep)*.025,0.,1.)
		var energy=.5*Chassis.SETUP[model][1]*pow(maxf(0.,velocity-1.6),2.)
		var crush=1.-exp(-energy/174000.)
		var depth=.012+.645*crush
		var front=smoothstep(.5,1.85,-local.y)
		var rear=smoothstep(.5,1.85,local.y)
		var corner=smoothstep(.2,.93,absf(local.x))
		var stress=crush*crush
		wear=(wear+Vector4(front*(1.-corner*.56),front*corner,rear*(.32+.68*corner),.48)*stress).clamp(Vector4.ZERO,Vector4.ONE)
		engine_scale=1.-wear.x*.21-wear.w*.035
		suspension=Vector2(1.-wear.y*.105,1.-wear.z*.078)
		var wheel=(0 if local.y<0 else 2)+(1 if local.x>0 else 0)
		wheel_damage[wheel]=minf(1.,wheel_damage[wheel]+stress*corner*(front+rear))
		var idx=-1
		for i in dents.size():
			var old=dents[i]
			if Vector2(old.x,old.y).distance_to(local)<.64:
				idx=i
				break
		if idx<0 and dents.size()==12:
			idx=0
			for i in dents.size():
				if dents[i].z<dents[idx].z: idx=i
			if dents[idx].z>depth: return
			dents.remove_at(idx)
			strikes.remove_at(idx)
			idx=-1
		var mark=Vector4(normal.x,normal.y,drag,signf(sweep))
		if idx<0:
			dents.append(Vector3(local.x,local.y,depth))
			strikes.append(mark)
		else:
			var prior=dents[idx].z
			dents[idx].z=minf(.68,prior+depth*(1.-prior/.68))
			if depth>=prior*.4: strikes[idx]=mark
			strikes[idx].z=maxf(strikes[idx].z,drag)
		damage_version+=1

	var skill=1.
	var lane=0.

	var finish=0.
	var place=0
	var lap_time=0.
	var split=0.
	var lap=0
	var hit=0.
	var node
	var id=0

func _init(course,choice,count,rounds,seed_value=42):
	road=course
	rng.seed=seed_value
	laps=rounds
	for i in count+1:
		var c=Car.new()
		c.id=i
		c.model=choice if i==0 else (i-1)%4
		var slot=count-i
		c.d=-slot*5.7
		c.x=(2.55 if slot%2 else -2.55) if count else 0.
		c.lane=c.x
		# The short oval leaves barely half a minute to pass the whole field.
		# Choose pace before the start, independent of the player's position.
		var sprint=rounds==1 and road.LENGTH<2000.
		c.skill=1. if i==0 else (rng.randf_range(.71,.805) if sprint else rng.randf_range(.754,.852))
		cars.append(c)
	player=cars[0]
	chassis=Chassis.new(road,player,TOP[choice])
	player.motor=chassis

func duel(other_model,guest):
	var other=cars[1]
	other.model=other_model
	other.d=player.d
	other.motor=Chassis.new(road,other,TOP[other_model])
	if guest:
		player=other
		chassis=player.motor

func grid(models,autos,seat):
	for i in models.size():
		var c=cars[i]
		c.model=models[i]
		c.motor=Chassis.new(road,c,TOP[c.model])
		c.motor.automatic=bool(autos[i])
	player=cars[seat]
	chassis=player.motor
func recover(c=player):
	c.x=0.
	c.v=0.
	c.lateral=0.
	c.drift=0.
	c.tow=0.
	var auto=c.motor.automatic
	c.motor=Chassis.new(road,c,TOP[c.model])
	c.motor.automatic=auto
	if c==player: chassis=c.motor

func rank(c):
	if c.place: return c.place
	var r=1
	for other in cars:
		if other!=c and (other.place or other.d>c.d): r+=1
	return r

func pilot(c):
	var limit=100.
	var grip=SPEC[c.model][2]
	for j in 12:
		var ahead=6.+j*11.
		var corner=absf(road.bend(c.d+ahead))
		var safe=sqrt(32.*grip/maxf(.0001,corner))*c.skill
		limit=minf(limit,sqrt(safe*safe+2.*17.*maxf(0.,ahead-8.)))
	limit=minf(limit,SPEC[c.model][0]*c.skill)
	var line_goal=clampf(road.bend(c.d+18.)*290.-road.bend(c.d+78.)*160.,-4.,4.)
	if c.id:
		line_goal+=sin(c.id*1.71)*1.4
		var closest=38.
		for o in cars:
			if o==c or o.place: continue
			var gap=fposmod(o.d-c.d,road.LENGTH)
			if gap<closest and absf(o.x-c.x)<2.75:
				closest=gap
				var side=1. if c.x>o.x else -1.
				if absf(o.x+side*3.4)>6.2: side=-side
				line_goal=o.x+side*3.4
				if gap<10.: limit=minf(limit,maxf(12.,o.v-3.))
		if closest==38.:
			for o in cars:
				if not o.place and o!=c and absf(wrapf(o.d-c.d,-road.LENGTH*.5,road.LENGTH*.5))<5. and absf(o.x-c.x)<3.2:
					line_goal=c.x+signf(c.x-o.x)*1.5
	var accel=clampf((limit-c.v)*.62,-1.,1.)
	c.lane=move_toward(c.lane,clampf(line_goal,-6.,6.),.14)
	var anticipate=road.bend(c.d+c.v*.14)
	var turn=(anticipate*c.v*c.v*.48+(c.lane-c.x)*9.-c.lateral*2.)/(44.*grip)
	return Vector3(clampf(turn,-1.,1.),accel,0.)

func rival(c,dt,input):
	c.braking=input.y<-.25
	c.twist=clampf(c.twist+c.residual*dt,-.44,.44)*exp(-dt*3.)
	c.residual*=exp(-dt*5.)
	var spec=SPEC[c.model]
	var curve=road.bend(c.d)
	var grip=spec[2]*minf(c.suspension.x,c.suspension.y)
	var load=absf(curve)*c.v*c.v
	c.hit=maxf(0.,c.hit-dt)
	c.steering=lerpf(c.steering,input.x,1.-exp(-10.*dt))
	var maxv=spec[0]
	var power=c.engine_scale*spec[1]*(.92 if laps==1 else 1.)*(1.-.36*pow(c.v/spec[0],2.))
	var force=power*.80*maxf(0.,input.y)+minf(0.,input.y)*26.-.53
	# Same air-resistance model as the player. Pace never depends on race rank.
	var car_spec=Chassis.SETUP[c.model]
	force-=car_spec[4]/car_spec[1]*c.v*c.v*(1.-.41*c.tow)
	if input.y==0.: force-=3.
	var excess=maxf(0.,load-32.*grip-11.*c.drift)
	force-=excess*.39+c.drift*3.3+absf(c.steering)*1.04
	c.v=clampf(c.v+dt*force,0.,maxf(maxv,c.v-10.*dt))
	var pull=curve*c.v*c.v*.48
	var steering=c.steering*(44.*grip+10.*c.drift)*minf(c.v/19.,1.)
	c.lateral+=(steering-pull-c.lateral*(3.45-c.drift*.85))*dt
	c.lateral=clampf(c.lateral,-minf(13.,c.v*.48),minf(13.,c.v*.48))
	c.x+=c.lateral*dt
	if absf(c.x)>7.3:
		if c.hit<=0.:
			c.dent(Vector2(signf(c.x),-1.4),absf(c.lateral),Vector2(signf(c.x),0.),c.v)
			c.v*=.84
			c.hit=.35

		c.x=signf(c.x)*7.27
		c.lateral=-signf(c.x)*2.6
		c.v=maxf(0.,c.v-dt*18.)
	c.d+=sqrt(maxf(0.,c.v*c.v-c.lateral*c.lateral))*dt
func advance(c,dt,input):
	var before=c.d
	if not c.motor:
		rival(c,dt,pilot(c))
	else:
		if c!=player: input=grid_keys.get(c.id,remote_input)
		c.braking=input.y<0. or input.z>.5
		for i in 3: c.motor.step(c,road,dt/3.,input)
	if c.d>=(c.lap+1)*road.LENGTH and not c.place:
		var crossing=clock-dt*(c.d-(c.lap+1)*road.LENGTH)/maxf(c.d-before,.00001)
		c.lap+=1
		c.split=crossing-c.lap_time
		c.lap_time=crossing
		if c.lap==laps:
			finished+=1
			c.place=finished
			c.finish=crossing

# Follow the wake round the circuit, including across the timing line.
func wake_strength(c,other):
	if other==c or other.place or other.v<16. or c.v<=14.: return 0.
	var gap=fposmod(other.d-c.d,road.LENGTH)
	if gap<4. or gap>48.: return 0.
	var alignment=1.-smoothstep(.55,1.9+gap*.023,absf(c.x-other.x))
	return alignment*(1.-smoothstep(7.,48.,gap))*smoothstep(16.,38.,other.v)
func slipstream(c,dt):
	var wake=0.
	if c.v>14.:
		for other in cars: wake=maxf(wake,wake_strength(c,other))
	c.tow=move_toward(c.tow,wake,dt*(2.1 if wake>c.tow else 4.8))

func tick(dt,input):
	clock+=dt
	for c in cars:
		c.jolt=maxf(0.,c.jolt-dt*2.6)
		if not c.place: slipstream(c,dt)
	for c in cars:
		if c.place: continue
		advance(c,dt,input)
	contacts()

func contacts():
	if not collisions: return
	for i in cars.size():
		var a=cars[i]
		if a.place: continue
		for j in range(i):
			var b=cars[j]
			if b.place: continue
			var dz=wrapf(a.d-b.d,-road.LENGTH*.5,road.LENGTH*.5)
			var dx=a.x-b.x
			if absf(dz)<5.3 and absf(dx)<5.3:
				resolve_pair(a,b,Vector2(dx,dz))

func heading(c):
	return (atan2(c.lateral,maxf(c.v,4.))+c.twist) if not c.motor else c.motor.yaw

func half_size(c):
	return Vector2([.94,1.,1.01,1.055][c.model],[1.92,2.12,2.23,2.24][c.model])

func extent(size,axis,right):
	return size.x*absf(axis.dot(right))+size.y*absf(axis.cross(right))

func kick(c,r,impulse,angle,closing,outward,sweep):
	var mass=Chassis.SETUP[c.model][1]
	var delta=impulse/mass
	c.lateral+=delta.x
	c.v+=delta.y
	# Bumper compliance absorbs some angular impulse, especially on glancing taps.
	var spin=.94*tanh(-r.cross(delta)*.62/Chassis.FEEL[c.model][3])
	if not c.motor:
		c.residual+=spin
	else:
		c.motor.rate=clampf(c.motor.rate+spin,-1.9,1.9)
		c.motor.roll_speed+=delta.x*.15
		c.motor.pitch_speed+=delta.y*.08
	c.jolt=maxf(c.jolt,minf(1.,delta.length()*.13))
	var local=r.rotated(angle)
	var face=outward.rotated(angle)
	c.dent(Vector2(local.x,-local.y),delta.length()+closing*.18,Vector2(face.x,-face.y),sweep)

func resolve_pair(a,b,delta):
	# Separating axes of two oriented footprints in the road tangent plane.
	var aa=heading(a)
	var ab=heading(b)
	var ra=Vector2.RIGHT.rotated(-aa)
	var rb=Vector2.RIGHT.rotated(-ab)
	var sa=half_size(a)
	var sb=half_size(b)
	var n=Vector2.ZERO
	var depth=INF
	for axis in [ra,ra.orthogonal(),rb,rb.orthogonal()]:
		var separation=delta.dot(axis)
		var overlap=extent(sa,axis,ra)+extent(sb,axis,rb)-absf(separation)
		if overlap<=0.: return
		if overlap<depth:
			depth=overlap
			n=axis if separation>=0. else -axis
	var ia=1./Chassis.SETUP[a.model][1]
	var ib=1./Chassis.SETUP[b.model][1]
	var correction=n*(depth+.002)/(ia+ib)
	a.x=clampf(a.x+correction.x*ia,-7.27,7.27)
	b.x=clampf(b.x-correction.x*ib,-7.27,7.27)
	a.d+=correction.y*ia
	b.d-=correction.y*ib
	var tangent=n.orthogonal()
	var da=extent(sa,tangent,ra)
	var db=extent(sb,tangent,rb)
	var lateral=delta.dot(tangent)
	var center=(maxf(-db,lateral-da)+minf(db,lateral+da))*.5
	var point=tangent*center+n*(extent(sb,n,rb)-depth*.5)
	var arm_a=point-delta
	var arm_b=point
	var wa=a.residual if not a.motor else a.motor.rate
	var wb=b.residual if not b.motor else b.motor.rate
	var relative=Vector2(a.lateral-b.lateral,a.v-b.v)+arm_a.orthogonal()*wa-arm_b.orthogonal()*wb
	var closing=-relative.dot(n)
	if closing<=0.: return
	var inverse=ia+ib+ia*pow(arm_a.cross(n),2.)/Chassis.FEEL[a.model][3]+ib*pow(arm_b.cross(n),2.)/Chassis.FEEL[b.model][3]
	var normal_impulse=closing*1.12/inverse
	var shear=clampf(-relative.dot(tangent)/(ia+ib),-normal_impulse*.22,normal_impulse*.22)
	var impulse=n*normal_impulse+tangent*shear
	kick(a,arm_a,impulse,aa,closing,-n,relative.dot(tangent))
	kick(b,arm_b,-impulse,ab,closing,n,relative.dot(tangent))
