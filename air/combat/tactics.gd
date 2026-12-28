extends RefCounted
# The AI pilot. Several times a second it scores every state from the situation and takes the
# best one. The chosen state then flies the aircraft every tick. Only aim, throttle, brake,
# trigger and decoys are written, so it has the lift, drag, stall, damage, afterburner heat,
# ammunition and missile rules of a player. Levels differ in how well it thinks and aims.
enum {SEARCH,APPROACH,PURSUE,GUNS,MISSILE,DEFEND,REPOSITION,ENERGY,DISENGAGE,RETURN,STALL,DAMAGED,TERRAIN}
const LABEL=["SEARCHING","APPROACHING","PURSUING","GUN ATTACK","MISSILE ATTACK","DEFENSIVE","REPOSITIONING","ENERGY RECOVERY","DISENGAGING","RETURNING","STALL RECOVERY","DAMAGED RECOVERY","TERRAIN AVOIDANCE"]
const BEAR=[99.,6.,4.,3.] # Seconds with an enemy behind before it tries to shake them off
const BREAK=5.5 # Seconds that takes
const URGENT=[DEFEND,STALL,TERRAIN]
var skill=2
const LEVELS=["PASSIVE","CADET","REGULAR","ACE"]
const Shot=preload("res://combat/ballistics.gd")
const Hull=preload("res://flight/hull.gd")
# Per level, passive first.
const THINK=[1.,.5,.25,.12] # Seconds between decisions
const REACT=[9.,1.4,.7,.3] # Seconds before a new threat is noticed
const WOBBLE=[0.,.026,.010,.0045] # Aiming error in radians
const TRIGGER=[0.,.034,.040,.046] # How close to on target before firing
const RANGE=[0.,750.,1000.,1250.] # Longest cannon shot
const STEADY=[0.,.2,.42,.7] # Share of the remaining error taken out, like the player's own cannon help
const BURST=[0.,.45,.8,1.2]
const PAUSE=[9.,1.9,.8,.35]
const SIGHT=[0.,7000.,10000.,15000.]
const RELOAD=[99.,17.,10.,6.5] # Seconds between missile launches
const SLOW=[9.,1.7,1.25,1.] # Lock time compared with a player
const GRIT=[0.,38.,26.,16.] # Hull at which it gives up the attack
const TEMPER=[0.,.8,1.,1.15] # Weight on attacking
var locks={}
var tracking={}
func label(j): return LABEL[clampi(j.get_meta("state",0),0,LABEL.size()-1)]
func reset(unit):
	tracking.erase(unit)
	if not unit is RigidBody3D: return
	unit.set_meta("mind",{"state":SEARCH,"since":0.,"think":0.,"why":"","scores":[],"way":Vector3.ZERO,"lit":false,"noticed":-1.,"quit":0.,"launch":0.,"foe":null,"side":0.,"tailed":0.,"broke":-99.})
	unit.set_meta("state",SEARCH)
	unit.set_meta("arms",[unit.frame.rounds,unit.frame.heat,unit.frame.radar])
	unit.set_meta("decoys",[10,10])
	unit.set_meta("decoy_wait",0.)
	unit.set_meta("trigger",0.)
	unit.set_meta("gun_wait",0.)
# Ground launchers are on the AI side. They only look for players.
func nearest(a,owner,limit,players=false):
	var best=null
	for j in a.g.actors:
		if not j.visible or j==owner or (players and j.get_meta("ai",false)): continue
		var dist=j.position.distance_to(owner.position)
		if dist<limit:
			best=j
			limit=dist
	return best
# Keep the current opponent unless someone else is much closer or already shooting at us.
func choose(a,j,m,limit):
	var foe=m.foe
	var near=nearest(a,j,limit)
	if j.hull.by and is_instance_valid(j.hull.by) and j.hull.by.visible and j.hull.by!=j and a.g.scenario-j.hull.by_at<3.: near=j.hull.by
	if not is_instance_valid(foe) or not foe.visible or j.position.distance_to(foe.position)>limit*1.2: foe=near
	elif near and near!=foe and j.position.distance_to(near.position)<.6*j.position.distance_to(foe.position): foe=near
	m.foe=foe
	return foe
# Ground launchers. Aircraft use arm() below.
func acquire(a,site,enemy,dt):
	if not enemy or a.g.scenario<site.get_meta("next",0.):
		tracking.erase(site)
		return
	if not tracking.has(site) or tracking[site][0]!=enemy: tracking[site]=[enemy,0.]
	tracking[site][1]+=dt
	locks[enemy]=2
	if tracking[site][1]<1.8: return
	a.launch(site,2,enemy,Vector3.UP)
	site.set_meta("next",a.g.scenario+a.sam_interval)
	tracking.erase(site)
# Lowest clearance along the current path. Weaker pilots start pulling up earlier.
func ahead(g,j,lv):
	var worst=INF
	for k in 5:
		var t=k*[1.5,1.5,1.15,.95][lv]
		var p=j.position+j.linear_velocity*t
		worst=minf(worst,p.y-g.terrain.ground(p.x,p.z)-t*12.)
	return worst
# Speed at which this airframe turns hardest: full lift just reaches the g limit.
func corner(j):
	var rho=1.225*exp(-maxf(0.,j.position.y)/8800.)
	return sqrt(j.tune.max_g*j.mass*9.81/(.5*rho*j.frame.lift_max*j.tune.area))
func level(j): return j.get_meta("skill",skill)

# Everything the decision needs, measured once.
func look(a,j,m,lv):
	var g=a.g
	var s={"nose":-j.basis.z,"corner":corner(j),"room":ahead(g,j,lv),"foe":choose(a,j,m,SIGHT[lv]) if lv>0 else null,"dist":INF,"off":PI,"tail":0.,"closing":0.,"missile":null,"tti":INF}
	var foe=s.foe
	if foe:
		var gap=foe.position-j.position
		s.dist=maxf(1.,gap.length())
		s.to=gap/s.dist
		s.off=s.nose.angle_to(s.to)
		s.tail=(-foe.basis.z).dot(s.to) # 1 when we sit behind it
		s.closing=(j.linear_velocity-foe.linear_velocity).dot(s.to)
		s.aimed=(-foe.basis.z).angle_to(-s.to) # How far its nose is from us
	for shot in a.shots:
		if shot.target!=j or shot.kind not in [1,2]: continue
		var away=j.position-shot.node.position
		var speed=(shot.v-j.linear_velocity).dot(away.normalized())
		var tti=away.length()/maxf(60.,speed)
		if tti<s.tti:
			s.tti=tti
			s.missile=shot
	return s
# Scores for every state, highest wins. The current state gets a small bonus, so close calls do
# not flip back and forth.
func score(a,j,m,s,lv):
	var time=a.g.scenario
	var h=j.hull
	var arms=j.get_meta("arms")
	var v=[]
	v.resize(LABEL.size())
	v.fill(0.)
	v[SEARCH]=.05
	var bite=TEMPER[lv]
	var pace=j.speed/s.corner
	if s.foe:
		v[APPROACH]=.5 if s.dist>2600. else 0.
		v[PURSUE]=.5*bite if s.dist<=2900. else .3
		if s.dist<1500. and s.off<1.1 and arms[0]>0:
			v[GUNS]=(.5+.4*(1.-s.off/1.1)*(1.-s.dist/2200.)+(.1 if s.tail>.3 else 0.))*bite
		if weapon(a,j,s,time,m)>0: v[MISSILE]=(.74 if s.dist>900. else .52)*bite
		if s.off>1.75: v[REPOSITION]=.58*bite
		if pace<.5 and s.dist>420.: v[ENERGY]=.9
		if m.state==ENERGY and pace<.7 and time-m.since<3.: v[ENERGY]=maxf(v[ENERGY],.8)
	# Someone sits behind it. It keeps turning at them first. If that does not help, it dives away
	# once and pulls back up into them. It never just defends.
	if m.tailed>BEAR[lv] and time-m.broke>14.: v[DEFEND]=.95
	if m.state==DEFEND and time-m.broke<BREAK: v[DEFEND]=.95
	if s.missile:
		if m.noticed<0.: m.noticed=time
		if time-m.noticed>REACT[lv] and s.tti<[0.,2.6,3.4,3.][lv]: v[DEFEND]=1.5
	else: m.noticed=-1.
	if a.g.evasive and lv>0: v[DEFEND]=maxf(v[DEFEND],1.2)
	# Real trouble. It breaks off for a while, not for good, unless it has nothing left to shoot.
	var bad=j.hp<GRIT[lv] or h.part[1]<.25 or h.part[2]<.25 or h.fuel<.2
	var dry=arms[0]<=0 and arms[1]+arms[2]<=0
	if s.foe and (dry or (bad and time>m.quit)): v[DISENGAGE]=1.05 if s.dist>500. else .7
	if m.state==DISENGAGE and not dry and (time-m.since>11. or s.dist>5200.):
		m.quit=time+25.
		v[DISENGAGE]=0.
	if h.fire(): v[DAMAGED]=.98 if s.dist>700. or s.off>1.2 else .6
	elif h.part[Hull.ENGINE]<.3: v[DAMAGED]=.72 if s.dist>1200. else .4
	if s.dist>9000. and Vector2(j.position.x,j.position.z).length()>7000.: v[RETURN]=.7
	if maxf(absf(j.position.x),absf(j.position.z))>12600.: v[RETURN]=2.
	if m.state==RETURN and maxf(absf(j.position.x),absf(j.position.z))>11200.: v[RETURN]=2.
	if j.stalled or j.speed<82.: v[STALL]=3.
	elif m.state==STALL and j.speed<118.: v[STALL]=2.4
	if s.room<240.: v[TERRAIN]=2.6
	elif m.state==TERRAIN and s.room<330.: v[TERRAIN]=2.2
	if lv==0:
		for i in [APPROACH,PURSUE,GUNS,MISSILE,DEFEND,REPOSITION,DISENGAGE]: v[i]=0.
	if v[m.state]>0.: v[m.state]+=.07
	return v
func reason(s,j,state):
	match state:
		SEARCH: return "no contact"
		APPROACH: return "contact %.1f km"%(s.dist*.001)
		PURSUE: return "closing, %d deg off"%int(rad_to_deg(s.off))
		GUNS: return "in gun range, %d deg off"%int(rad_to_deg(s.off))
		MISSILE: return "missile ready, %.1f km"%(s.dist*.001)
		DEFEND: return "missile %.1f s out"%s.tti if s.missile else "shaking off a pursuer"
		REPOSITION: return "turning at the enemy"
		ENERGY: return "slow, %d%% of turning speed"%int(100.*j.speed/s.corner)
		DISENGAGE: return "hull %d"%int(j.hp)
		RETURN: return "far from the area"
		STALL: return "stalled"
		DAMAGED: return "on fire" if j.hull.fire() else "engine failing"
	return "ground ahead"
# Which missile fits now: 1 heat, 2 radar, 0 neither.
func weapon(a,j,s,time,m):
	if time<j.get_meta("next",0.) or time<m.launch or not s.foe or s.off>.48: return 0
	var arms=j.get_meta("arms")
	if a.shots.any(func(x): return x.owner==j and x.kind in [1,2] and x.target==s.foe): return 0
	if arms[1]>0 and s.dist>320. and s.dist<2600. and a.g.weather.bank(j.position,a.g.scenario)<.7: return 1
	if arms[2]>0 and s.dist>1100. and s.dist<6200.: return 2
	return 0
func step(a,j,dt):
	var g=a.g
	var time=g.scenario
	var lv=level(j)
	var m=j.get_meta("mind")
	var s=look(a,j,m,lv)
	var tailed=s.foe and s.off>1.5 and s.dist<1300. and s.aimed<.6
	m.tailed=m.tailed+dt if tailed else maxf(0.,m.tailed-dt*2.)
	m.think-=dt
	if m.think<=0. or (not s.foe and m.state not in [SEARCH,RETURN,STALL,TERRAIN,DAMAGED,DEFEND]) or (s.room<240. and m.state!=TERRAIN) or (j.stalled and m.state!=STALL):
		m.think=THINK[lv]
		var v=score(a,j,m,s,lv)
		m.scores=v
		var best=m.state if v[m.state]>0. else SEARCH
		for i in v.size():
			if v[i]>v[best]: best=i
		# Hold a new plan for a moment unless something urgent comes up.
		if best!=m.state and (not s.foe or time-m.since>.7 or best in URGENT or v[m.state]<.1):
			if best==DEFEND and not s.missile: m.broke=time
			m.state=best
			m.since=time
			m.side=0.
			m.why=reason(s,j,best)
			j.set_meta("state",best)
	var o={"aim":s.nose,"throttle":.8,"burn":false,"brake":false,"shoot":s.foe!=null}
	fly(a,j,m,s,lv,o,time,dt)
	# Beginners steer gently. They never ask for a hard turn.
	if lv==1 and m.state not in [STALL,TERRAIN,DEFEND]:
		var angle=s.nose.angle_to(o.aim)
		if angle>.36: o.aim=s.nose.slerp(o.aim,.36/angle)
	var plan=j.plan(o.aim,m.way)
	m.way=plan[1]
	j.aim=plan[0]
	# Afterburner is rationed: off near the heat limit, and not lit again until it has cooled a bit.
	var reserve=.97 if m.state in [DEFEND,STALL,TERRAIN] else [.6,.7,.82,.9][lv]
	if not o.burn or j.cooked or j.heat>reserve: m.lit=false
	elif j.heat<reserve-.3 or m.state in URGENT: m.lit=true
	j.throttle=1.3 if m.lit else minf(1.,o.throttle if not o.burn else 1.)
	j.brake=o.brake
	j.gear=false
	defend(a,j,m,s,lv,time)
	trigger(a,j,s,lv,o.shoot,dt)
	arm(a,j,m,s,lv,time,dt)
# One maneuver per state.
func fly(a,j,m,s,lv,o,time,dt):
	var g=a.g
	var pos=j.position
	var nose=s.nose
	var foe=s.foe
	var flat=(nose*Vector3(1,0,1)).normalized() if absf(nose.y)<.98 else Vector3.FORWARD
	var pace=j.speed/s.corner
	match m.state:
		SEARCH:
			var phase=maxf(0.,time-8.)*.034+g.actors.find(j)*.5
			o.aim=pos.direction_to(Vector3(4830.*(1.-cos(phase)),1550.+sin(phase*3.)*185.,4010.-sin(phase)*4830.))
			o.throttle=.65
		APPROACH:
			o.aim=pos.direction_to(foe.position+foe.linear_velocity*minf(5.,s.dist/750.))
			# Arrive a little higher than the enemy, and fast.
			if pace>.95 or foe.position.y+300.<pos.y: o.aim=(o.aim+Vector3.UP*clampf((foe.position.y+300.-pos.y)*.0004,-.2,.16)).normalized()
			o.throttle=1.
			o.burn=lv>1 and (s.dist>4200. or pace<1.05)
		PURSUE,MISSILE:
			chase(a,j,s,lv,o,time)
		REPOSITION: chase(a,j,s,lv,o,time)
		GUNS: chase(a,j,s,lv,o,time)
		DEFEND: evade(j,m,s,lv,o,time)
		ENERGY:
			# Unload and run downhill, bending toward the enemy instead of away from it.
			var across=(s.to if foe else flat)*Vector3(1,0,1)
			across=across.normalized() if across.length()>.05 else flat
			var turn=flat.angle_to(across)
			var bend=flat.slerp(across,minf(1.,.22/maxf(.01,turn))) if turn<3. else flat
			o.aim=(bend+Vector3.DOWN*(.24+1.3*maxf(0.,nose.y) if s.room>700. else .03)).normalized()
			o.burn=true
		DISENGAGE:
			o.aim=((pos-foe.position)*Vector3(1,0,1)).normalized()
			if o.aim.angle_to(flat)>1.6: o.aim=pos.direction_to(j.get_meta("home",Vector3(0,1500,6000))+Vector3(0,300,0))
			if Vector2(pos.x,pos.z).length()>9500.: o.aim=pos.direction_to(Vector3(0,1800,0))
			o.aim=(o.aim+Vector3.UP*.06).normalized()
			o.burn=s.dist<3500.
		RETURN:
			o.aim=pos.direction_to(Vector3(0,2000,0))
			o.throttle=1.
		STALL:
			o.aim=(j.linear_velocity.normalized()+Vector3.DOWN*.25).normalized()
			o.burn=true
			o.shoot=false
		DAMAGED:
			# A fast dive puts out a fire. With a sick engine, hold height gently and keep what speed there is.
			var base=s.to if foe and s.off<1.2 else flat
			o.aim=(base*Vector3(1,.3,1)+Vector3.DOWN*(.45 if j.hull.fire() and s.room>800. else 0.)).normalized()
			o.throttle=1.
			o.burn=j.hull.fire() and j.speed<275.
		TERRAIN:
			# Keep turning toward the enemy while climbing out, unless it is really close.
			var over=flat
			if foe and s.room>90.:
				var to=(s.to*Vector3(1,0,1)).normalized()
				var swing=flat.angle_to(to)
				if swing<3.: over=flat.slerp(to,minf(1.,.7/maxf(.01,swing)))
			o.aim=(over+Vector3.UP*lerpf(1.2,.35,clampf(s.room/300.,0.,1.))).normalized()
			o.burn=j.speed<230.
			o.shoot=false
# Turn hard at the enemy and lead it, all the time. Easing off here loses the turning fight.
func chase(a,j,s,lv,o,time):
	var foe=s.foe
	o.aim=j.position.direction_to(Shot.aim_point(j,foe) if s.dist<2000. else foe.position)
	if s.off<.7: o.aim=(o.aim+wobble(a,j,lv,time)).normalized()
	o.throttle=1.
	o.burn=true
	# Close behind it: match its speed instead of flying past.
	if s.dist<700. and s.off<.6 and s.tail>0.:
		var goal=foe.linear_velocity.length()+(s.dist-300.)*.12
		o.throttle=clampf(.7+(goal-j.speed)*.03,.1,1.)
		o.burn=goal>j.speed+5.
		o.brake=s.dist<450. and j.speed>foe.linear_velocity.length()+25.
func wobble(a,j,lv,time):
	var id=a.g.actors.find(j)
	return (j.basis.x*sin(time*1.7+id)+j.basis.y*cos(time*2.3+id*2.))*WOBBLE[lv]*(1.+j.speed*.0015)
# Fly across the path of a missile. Dive away from a pursuer, then pull up into it.
func evade(j,m,s,lv,o,time):
	var nose=s.nose
	var room=s.room>800.
	if s.missile and s.tti<4.5:
		var line=s.missile.node.position.direction_to(j.position)
		var across=line.cross(Vector3.UP).normalized()
		if m.side==0.: m.side=1. if across.dot(nose)>=0. else -1.
		o.aim=(across*m.side+Vector3.UP*(-.18 if room else .1)).normalized()
		# Last second: pull as hard as it can, the missile has to turn harder.
		if lv>1 and s.tti<1.1: o.aim=(across*m.side*.4+line.cross(across)*(1. if line.cross(across).y>0. else -1.)).normalized()
		# An ace cools the engine before dropping flares. Others just light everything.
		var cool=lv>2 and s.missile.kind==1 and s.tti>.9
		o.burn=not cool
		o.throttle=.6 if cool else 1.
		return
	var age=time-m.since
	var level_nose=(nose*Vector3(1,0,1)).normalized() if absf(nose.y)<.98 else Vector3.FORWARD
	if age<3. or not s.foe: o.aim=(level_nose+Vector3.DOWN*(.8 if s.room>900. else 0.)).normalized()
	else: o.aim=(s.to+Vector3.UP*1.4).normalized()
	o.throttle=1.
	o.burn=true
# Decoys, one at a time and only once the missile is close enough for them to work.
func defend(a,j,m,s,lv,time):
	if not s.missile or m.noticed<0. or time-m.noticed<REACT[lv] or time<j.get_meta("decoy_wait",0.): return
	if s.tti>[0.,2.,3.,2.8][lv] or s.missile.node.position.distance_to(j.position)<140.: return
	var what=s.missile.kind-1
	var left=j.get_meta("decoys")
	if left[what]<=0: return
	left[what]-=1
	j.set_meta("decoy_wait",time+maxf(a.Seekers.WAIT,[9.,1.9,1.1,.75][lv]))
	a.seekers.pop(j,what)
# The gun fires whenever the solution is there, whatever the plan is.
func trigger(a,j,s,lv,allowed,dt):
	var held=j.get_meta("trigger",0.)
	var wait=j.get_meta("gun_wait",0.)-dt
	var arms=j.get_meta("arms")
	if allowed and s.foe and lv>0 and s.dist<RANGE[lv] and wait<=0. and arms[0]>0:
		var mark=(j.position.direction_to(Shot.aim_point(j,s.foe))+wobble(a,j,lv,a.g.scenario)).normalized()
		if s.nose.angle_to(mark)<TRIGGER[lv]*(1.+400./s.dist):
			held+=dt
			a.launch(j,0,s.foe,s.nose.slerp(mark,STEADY[lv]).normalized())
			arms[0]-=1
			wait=a.DELAY[0]
			held+=a.DELAY[0]
			if held>BURST[lv]:
				held=0.
				wait=PAUSE[lv]
	j.set_meta("trigger",held)
	j.set_meta("gun_wait",wait)
# Same lock times, ranges and cone as a player.
func arm(a,j,m,s,lv,time,dt):
	var k=weapon(a,j,s,time,m) if lv>0 and m.state in [APPROACH,PURSUE,GUNS,MISSILE] and not (m.state==GUNS and s.dist<700.) else 0
	if not k:
		tracking.erase(j)
		return
	if not tracking.has(j) or tracking[j][0]!=s.foe or tracking[j][2]!=k: tracking[j]=[s.foe,0.,k]
	tracking[j][1]+=dt
	locks[s.foe]=k
	if tracking[j][1]<a.LOCK[k]*SLOW[lv]: return
	a.launch(j,k,s.foe,s.nose)
	j.get_meta("arms")[k]-=1
	m.launch=time+RELOAD[lv]
	tracking.erase(j)
func ground(a,dt):
	for site in a.sites:
		acquire(a,site,nearest(a,site,5200.,true) if a.g.sams and site.visible and skill>0 else null,dt)
