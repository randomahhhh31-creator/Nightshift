extends RefCounted
# Only aim, throttle, brake and the trigger are written. Every maneuver runs through jet.gd, so
# the AI has the same lift, drag, stall and damage as a player.
var skill=2
const LEVELS=["PASSIVE","CADET","REGULAR","ACE"]
const Shot=preload("res://combat/ballistics.gd")
# Per level: aiming error in radians, how close to on-target before firing, burst and pause times.
const WOBBLE=[0.,.030,.013,.0055]
const TRIGGER=[0.,.034,.040,.046]
# How much of the remaining error the gunner takes out, like the player's own cannon assist.
const STEADY=[0.,.2,.42,.8]
const BURST=[0.,.4,.65,1.]
const PAUSE=[9.,2.2,1.2,.6]
const SIGHT=[0.,4600.,6600.,8600.]
var locks={}
var tracking={}
func reset(unit):
	tracking.erase(unit)
	unit.set_meta("decoy0",-1.)
	unit.set_meta("decoy1",-1.)
	unit.set_meta("missiles",4)
	unit.set_meta("defenses",5)
	unit.set_meta("extend_until",0.)
	unit.set_meta("defend_until",0.)
	unit.set_meta("trigger",0.)
	unit.set_meta("gun_wait",0.)
	unit.set_meta("rounds",900)
	unit.set_meta("foe",0)
func nearest(a,owner,limit):
	var best=null
	for j in a.g.actors:
		if not j.visible or j==owner: continue
		var dist=j.position.distance_to(owner.position)
		if dist<limit:
			best=j
			limit=dist
	return best
# Keep the current opponent unless someone else is much closer or already shooting at us.
func choose(a,j,limit):
	var foe=j.get_meta("foe",0)
	var near=nearest(a,j,limit)
	if j.hull.by and is_instance_valid(j.hull.by) and j.hull.by.visible and a.g.scenario-j.hull.by_at<4.: near=j.hull.by
	if not foe is RigidBody3D or not foe.visible or j.position.distance_to(foe.position)>limit*1.2: foe=near
	elif near and near!=foe and j.position.distance_to(near.position)<.6*j.position.distance_to(foe.position): foe=near
	j.set_meta("foe",foe if foe else 0)
	return foe
func acquire(a,unit,enemy,dt,sam):
	if not enemy or a.g.scenario<unit.get_meta("next",0.) or (not sam and unit.get_meta("missiles",4)<=0):
		tracking.erase(unit)
		return
	if not tracking.has(unit) or tracking[unit][0]!=enemy: tracking[unit]=[enemy,0.]
	tracking[unit][1]+=dt
	locks[enemy]=2 if sam else 1
	if tracking[unit][1]<(1.8 if sam else [0.,2.4,1.65,1.15][skill]): return
	a.launch(unit,2 if sam else 1,enemy,Vector3.UP if sam else -unit.basis.z)
	unit.set_meta("next",a.g.scenario+(a.sam_interval if sam else [0.,22.,16.,12.][skill]))
	if not sam: unit.set_meta("missiles",unit.get_meta("missiles",4)-1)
	tracking.erase(unit)
# Highest ground along the current path, and how long until the jet would reach it.
func ahead(g,j):
	var worst=INF
	for t in [0.,1.5,3.,4.5,6.]:
		var p=j.position+j.linear_velocity*t
		worst=minf(worst,p.y-g.terrain.ground(p.x,p.z)-t*12.)
	return worst
func step(a,j,dt):
	var g=a.g
	var time=g.scenario
	var pos=j.position
	var nose=-j.basis.z
	var phase=maxf(0.,time-8.)*.034+g.actors.find(j)*.5
	var patrol=Vector3(4830.*(1.-cos(phase)),1550.+sin(phase*3.)*185.,4010.-sin(phase)*4830.)
	var direction=pos.direction_to(patrol)
	var throttle=.65
	var brake=false
	var mode="PATROL"
	var enemy=choose(a,j,SIGHT[skill]) if skill>0 else null
	var target=null
	var shoot=false
	var h=j.hull
	if enemy and (j.hp<34. or h.fire() or h.fuel<.35 or h.part[1]<.3 or h.part[2]<.3 or h.part[6]<.35):
		# Badly hurt: break off toward home and keep the speed up. A fast dive also puts out fires.
		mode="WITHDRAW"
		direction=pos.direction_to(j.get_meta("home",Vector3(0,1500,6000))+Vector3(0,0,6000))
		if h.fire() and pos.y>1500.: direction.y=-.4
		throttle=1.3
	elif enemy:
		var gap=enemy.position-pos
		var dist=gap.length()
		var to=gap/dist
		var closing=(j.linear_velocity-enemy.linear_velocity).dot(to)
		var off=nose.angle_to(to)
		var tail=(-enemy.basis.z).dot(to) # 1 when we sit behind the enemy
		var threat=(-enemy.basis.z).dot(-to)>.955 and dist<1300. and off>1.3
		var speed_goal=clampf(enemy.linear_velocity.length()+(dist-380.)*.10,175.,330.)
		if threat and skill>1:
			# Someone is behind and pointing at us. Turn hard across their nose, trading height for speed.
			mode="BREAK"
			var side=signf(to.dot(j.basis.x))
			if side==0.: side=1.
			direction=(nose*.35+j.basis.x.slide(Vector3.UP).normalized()*side+Vector3.UP*(.12 if j.speed>170. else -.3)).normalized()
			throttle=1.3
		elif time<j.get_meta("extend_until",0.):
			mode="EXTEND"
			direction=(j.linear_velocity.normalized()*Vector3(1,0,1)+Vector3.UP*(-.12 if j.speed<175. else .08)).normalized()
			throttle=1.3
		elif j.speed<128. and dist>350.:
			# Out of energy. Unload and run downhill before turning again.
			j.set_meta("extend_until",time+3.5)
			mode="EXTEND"
			direction=(nose*Vector3(1,0,1)+Vector3.DOWN*.2).normalized()
			throttle=1.3
		elif dist<240. and closing>55. and off<1.:
			# About to overshoot or collide: pull up and over (high yo-yo).
			mode="YOYO"
			direction=(to+Vector3.UP*1.1).normalized()
			throttle=.4
			brake=closing>90.
		elif dist<1700. and off<1.9:
			mode="GUNS"
			var mark=Shot.aim_point(j,enemy)
			var ideal=pos.direction_to(mark)
			var id=g.actors.find(j)
			var wobble=WOBBLE[skill]*(1.+j.speed*.0015)
			var aim=(ideal+j.basis.x*sin(time*1.7+id)*wobble+j.basis.y*cos(time*2.3+id*2.)*wobble).normalized()
			# Far off the nose, chase the turn circle instead of the lead point to save speed.
			# Hold extra lead while the nose lags behind a turning target.
			var carry=j.get_meta("carry",Vector3.ZERO)
			if off<.3: carry=(carry+(ideal-nose)*dt*[0.,.5,1.1,1.8][skill]).limit_length(.09)
			else: carry=Vector3.ZERO
			j.set_meta("carry",carry)
			direction=(aim+carry).normalized() if off<.6 else pos.direction_to(enemy.position-enemy.linear_velocity*.5)
			throttle=1.3 if j.speed<200. or off>.35 else clampf(.75+(speed_goal-j.speed)*.02,.3,1.3)
			brake=j.speed-speed_goal>45. and closing>60.
			shoot=dist<1250. and nose.angle_to(aim)<TRIGGER[skill]*(1.+400./dist)
			if off<.4 and dist>650. and tail>.2:
				target=enemy
				if not shoot: mode="ACQUIRE"
		else:
			mode="PURSUIT"
			direction=pos.direction_to(enemy.position+enemy.linear_velocity*minf(3.,dist/700.))
			# Keep some height in hand while closing.
			if dist>2600.: direction=(direction+Vector3.UP*clampf((enemy.position.y+350.-pos.y)*.0004,-.2,.2)).normalized()
			throttle=1.3 if dist>2200. or j.speed<190. else 1.
			if dist<2900. and off<.42:
				target=enemy
				mode="ACQUIRE"
	if skill>0:
		for shot in a.shots:
			if shot.target!=j or shot.kind not in [1,2]: continue
			var reach=pos.distance_to(shot.node.position)
			if reach>[0.,900.,1700.,2600.][skill] or shot.life<[0.,2.6,1.6,.9][skill]: continue
			mode="EVADE"
			var line=shot.node.position.direction_to(pos)
			var across=line.cross(Vector3.UP).normalized()
			if across.dot(nose)<0.: across=-across
			direction=(across+Vector3.UP*(-.25 if pos.y>1500. and j.speed<220. else .1)).normalized()
			throttle=1.3
			shoot=false
			if j.get_meta("defenses",5)>0 and time>j.get_meta("defend_until",0.) and reach<1500.+skill*300.:
				if fmod(shot.id*.618034+j.get_meta("defenses",5)*.37,1.)<.62: j.set_meta("decoy"+str(shot.kind-1),time+1.5)
				j.set_meta("defenses",j.get_meta("defenses",5)-1)
				j.set_meta("defend_until",time+3.)
				a.spill(j,shot.kind-1)
		if g.evasive and mode!="EVADE":
			mode="EVADE"
			direction=(nose+j.basis.x*signf(sin(time*.7))*.95+Vector3.UP*.12).normalized()
			throttle=1.3
	if j.stalled or j.speed<95.:
		mode="RECOVER"
		direction=(j.linear_velocity.normalized()+Vector3.DOWN*.25).normalized()
		throttle=1.3
		shoot=false
	var room=ahead(g,j)
	if room<250.:
		mode="CLIMB"
		direction=(nose*Vector3(1,0,1)+Vector3.UP*lerpf(1.2,.45,clampf(room/250.,0.,1.))).normalized()
		throttle=1.3
		shoot=false
	elif maxf(absf(pos.x),absf(pos.z))>12800.:
		mode="RETURN"
		direction=pos.direction_to(Vector3(0,2100,0))
		shoot=false
	# Beginners steer gently. They never ask for a hard turn.
	if skill==1 and mode in ["GUNS","PURSUIT","ACQUIRE"]:
		var angle=nose.angle_to(direction)
		if angle>.32: direction=nose.slerp(direction,.32/angle)
	j.set_meta("mode",mode)
	if direction.dot(nose)<-.2: # Never aim behind the tail: pick the side it is on.
		var tangent=direction.slide(nose)
		direction=(tangent.normalized() if tangent.length()>.05 else j.basis.y)
	j.aim=direction
	j.throttle=throttle
	j.brake=brake
	j.gear=false
	trigger(a,j,enemy if shoot else null,dt)
	acquire(a,j,target if mode in ["ACQUIRE","GUNS"] else null,dt,false)
func trigger(a,j,enemy,dt):
	var held=j.get_meta("trigger",0.)
	var wait=j.get_meta("gun_wait",0.)-dt
	if enemy and wait<=0. and j.get_meta("rounds",900)>0:
		held+=dt
		var id=a.g.actors.find(j)
		var time=a.g.scenario
		var mark=j.position.direction_to(Shot.aim_point(j,enemy))+(j.basis.x*sin(time*1.7+id)+j.basis.y*cos(time*2.3+id*2.))*WOBBLE[skill]
		a.launch(j,0,enemy,(-j.basis.z).lerp(mark,STEADY[skill]).normalized())
		j.set_meta("rounds",j.get_meta("rounds",900)-1)
		wait=a.DELAY[0]
		if held>BURST[skill]:
			held=0.
			wait=PAUSE[skill]
	j.set_meta("trigger",held)
	j.set_meta("gun_wait",wait)
func ground(a,dt):
	for site in a.sites:
		var t=nearest(a,site,5200.) if a.g.sams and site.visible and skill>0 else null
		acquire(a,site,t,dt,true)
