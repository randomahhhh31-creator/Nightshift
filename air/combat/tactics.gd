extends RefCounted
# Only aim and throttle are written. All maneuvers run through jet.gd.
var skill=2
const LEVELS=["PASSIVE","CADET","REGULAR","ACE"]
var locks={}
var tracking={}
func reset(unit):
	tracking.erase(unit)
	unit.set_meta("decoy0",-1.)
	unit.set_meta("decoy1",-1.)
	unit.set_meta("missiles",6)
	unit.set_meta("defenses",5)
	unit.set_meta("extend_until",0.)
	unit.set_meta("defend_until",0.)
func nearest(a,owner,limit):
	var best=null
	for j in a.g.actors:
		if not j.visible or j==owner: continue
		var dist=j.position.distance_to(owner.position)
		if dist<limit:
			best=j
			limit=dist
	return best
func acquire(a,unit,enemy,dt,sam):
	if not enemy or a.g.scenario<unit.get_meta("next",0.) or (not sam and unit.get_meta("missiles",6)<=0):
		tracking.erase(unit)
		return
	if not tracking.has(unit) or tracking[unit][0]!=enemy: tracking[unit]=[enemy,0.]
	tracking[unit][1]+=dt
	locks[enemy]=2 if sam else 1
	if tracking[unit][1]<(1.8 if sam else [0.,2.4,1.65,1.15][skill]): return
	a.launch(unit,2 if sam else 1,enemy,Vector3.UP if sam else -unit.basis.z)
	unit.set_meta("next",a.g.scenario+(a.sam_interval if sam else [0.,16.,11.,8.][skill]))
	if not sam: unit.set_meta("missiles",unit.get_meta("missiles",6)-1)
	tracking.erase(unit)
func step(a,j,dt):
	var g=a.g
	var time=g.scenario
	var pos=j.position
	var lookahead=pos+j.linear_velocity*4.
	var floor_y=maxf(g.terrain.ground(pos.x,pos.z),g.terrain.ground(lookahead.x,lookahead.z))
	var phase=maxf(0.,time-8.)*.034
	var patrol=Vector3(4830.*(1.-cos(phase)),1550.+sin(phase*3.)*185.,4010.-sin(phase)*4830.)
	var direction=pos.direction_to(patrol)
	var throttle=.65
	var mode="PATROL"
	var enemy=nearest(a,j,[0.,4200.,6200.,8200.][skill])
	var target=null
	if enemy:
		var dist=pos.distance_to(enemy.position)
		var lead=enemy.position+enemy.linear_velocity*minf(2.,dist/595.)
		direction=pos.direction_to(lead)
		throttle=1. if dist>1300. else .64
		mode="PURSUIT"
		if dist<430. and time>=j.get_meta("extend_until",0.): j.set_meta("extend_until",time+4.)
		if time<j.get_meta("extend_until",0.):
			mode="EXTEND"
			direction=(-j.basis.z+Vector3.UP*.16).normalized()
			throttle=1.3
		elif dist<2900. and (-j.basis.z).dot(pos.direction_to(enemy.position))>.91:
			target=enemy
			mode="ACQUIRE"
	if skill>0:
		for shot in a.shots:
			if shot.target!=j or shot.kind not in [1,2] or shot.life<[0.,2.95,2.4,1.25][skill]: continue
			if skill<3 and j.basis.z.dot(pos.direction_to(shot.node.position))>.6 and shot.life<3.15: continue
			if j.get_meta("defenses",5)>0 and time>j.get_meta("defend_until",0.):
				j.set_meta("decoy"+str(shot.kind-1),time+1.5)
				j.set_meta("defenses",j.get_meta("defenses",5)-1)
				j.set_meta("defend_until",time+3.)
				a.burst(pos+j.basis.z*8.,6,a.orange if shot.kind==1 else a.white)
		if time<j.get_meta("defend_until",0.) or g.evasive:
			mode="EVADE"
			direction=(-j.basis.z+j.basis.x*signf(sin(time*.7))*.95+Vector3.UP*.12).normalized()
			throttle=1.3
	if j.stalled or j.speed<95.:
		mode="RECOVER"
		direction=(j.linear_velocity.normalized()+Vector3.DOWN*.25).normalized()
		throttle=1.3
	if pos.y-floor_y<360. or lookahead.y-floor_y<240.:
		mode="CLIMB"
		direction=(-j.basis.z*Vector3(1,0,1)+Vector3.UP*.85).normalized()
		throttle=1.3
	elif maxf(absf(pos.x),absf(pos.z))>12800.:
		mode="RETURN"
		direction=pos.direction_to(Vector3(0,2100,0))
	j.set_meta("mode",mode)
	j.aim=direction
	j.throttle=throttle
	acquire(a,j,target if mode=="ACQUIRE" else null,dt,false)
func ground(a,dt):
	for site in a.sites:
		var t=nearest(a,site,5200.) if a.g.sams and site.visible and skill>0 else null
		acquire(a,site,t,dt,true)
