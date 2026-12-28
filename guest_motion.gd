extends RefCounted
# The host stamps all cars with one physics clock. Never infer elapsed
# time from input acknowledgements: held inputs are sent less frequently.
const DT=1./60.
# Slow relays limit how far a phone should replay. Direct rooms raise both.
var max_replay=12
var max_age=.35
var correction=0.
var last_stamp=-1.
var history=[]
var errors=[]
var prior=[]
var yaw_errors=[]
var since_packet=0.

func reset(sim):
	last_stamp=-1.
	since_packet=0.
	history.clear()
	errors.clear()
	yaw_errors.clear()
	for c in sim.cars:
		c.predicted=true
		errors.append(Vector2.ZERO)
		yaw_errors.append(0.)

func before_snapshot(sim):
	prior.clear()
	for c in sim.cars:
		prior.append(Vector3(c.x,c.d,sim.heading(c)+yaw_errors[c.id]))

func reconcile(sim,stamp,final):
	# Correct the whole pack to the same tick, even when packets arrive
	# together. Bound catch-up work on slow phones and during relay stalls.
	var age=clampf(sim.clock-stamp,0.,max_age)
	var steps=clampi(roundi(age/DT),0,mini(history.size(),max_replay))
	correction=0.
	last_stamp=stamp
	since_packet=0.
	sim.clock=stamp
	if final: return
	var lead=maxf(0.,age-steps*DT)
	if lead>0.:
		for c in sim.cars:
			if not c.place: shift(sim,c,clampf(c.x+c.lateral*lead,-7.3,7.3),c.d+c.v*lead)
		sim.clock+=lead
	for i in range(history.size()-steps,history.size()):
		advance(sim,history[i],false)
	for c in sim.cars:
		var old=prior[c.id]
		var delta=Vector2(c.x-old.x,c.d-old.y)
		errors[c.id]=Vector2.ZERO
		yaw_errors[c.id]=0.
		# Explicit recovery and major resyncs must not sweep across the grid.
		correction=maxf(correction,delta.length())
		if c.place or delta.length()>80.: continue
		errors[c.id]=delta
		shift(sim,c,old.x,old.y)
		yaw_errors[c.id]=wrapf(old.z-sim.heading(c),-PI,PI)

func shift(sim,c,x,d):
	# Keep suspension stroke relative to the road when correcting on hills.
	if c==sim.player:
		c.motor.height+=sim.road.frame(d,x).origin.y-sim.road.frame(c.d,c.x).origin.y
	c.x=x
	c.d=d

func tick(sim,keys):
	history.append(keys)
	if history.size()>max_replay: history.pop_front()
	since_packet+=DT
	advance(sim,keys,true)

func advance(sim,keys,correct):
	sim.clock+=DT
	var p=sim.player
	if not p.place:
		sim.slipstream(p,DT)
		p.braking=keys.y<0. or keys.z>.5
		p.jolt=maxf(0.,p.jolt-2.6*DT)
		for i in 3: sim.chassis.step(p,sim.road,DT/3.,keys)
	for c in sim.cars:
		if c.place: continue
		if c!=p and (not correct or since_packet<1.5):
			# Humans follow the curve radius. Bot speed includes lateral travel.
			if c.motor:
				c.d+=DT*c.v/maxf(.65,1.-sim.road.bend(c.d)*c.x)
				c.motor.yaw+=DT*c.motor.rate
			else:
				c.d+=DT*sqrt(maxf(0.,c.v*c.v-c.lateral*c.lateral))
				c.twist*=exp(-3.*DT)
			c.x=clampf(c.x+DT*c.lateral,-7.3,7.3)
		if correct:
			var step=errors[c.id]*(1.-exp(-DT*11.))
			step.x=clampf(step.x,-.12,.12)
			var limit=clampf(absf(errors[c.id].y)*.045,.32,.82)
			step.y=clampf(step.y,-limit,limit)
			shift(sim,c,clampf(c.x+step.x,-7.3,7.3),c.d+step.y)
			errors[c.id]-=step
			yaw_errors[c.id]*=exp(-DT*16.)
	# Run the same oriented body solver after corrections, so the guest
	# can't coast through the AI while waiting for an authoritative hit.
	sim.contacts()
