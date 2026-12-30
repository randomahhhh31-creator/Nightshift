extends SceneTree
# Countermeasures are rules, not chances: the same situation always gives the same result, timing
# and flying decide it, and the AI uses the same functions.
var ok=true
var g
var a
var p
var ai
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func clear():
	for s in a.shots: s.node.queue_free()
	a.shots.clear()
# One missile this many seconds from impact, coming from a direction.
func shot(id,seconds,way,owner=null):
	clear()
	owner=owner if owner else ai
	a.launch(owner,a.Arsenal.slot(id),p,-way.normalized(),id)
	var s=a.shots.back()
	s.drop=0.
	s.life=s.m.burn+.1
	s.v=-way.normalized()*600.
	s.node.position=p.position+way.normalized()*10.
	var close=600.-p.linear_velocity.dot(-way.normalized())
	s.node.position=p.position+way.normalized()*close*seconds
	return s
func worth(id,seconds,way,what):
	var s=shot(id,seconds,way)
	a.seekers.pop(p,what)
	return s.press if s.target else 99.
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.set_physics_process(false)
	g.sams=false
	a=g.arena
	p=g.player
	ai=g.actors[1]
	for j in [p,ai]: j.freeze=true
	p.position=Vector3(0,3000,0)
	ai.position=Vector3(0,3000,3000)
	p.linear_velocity=Vector3.FORWARD*210.
	p.spool=.9
	var behind=Vector3(0,0,1)
	var beam=Vector3(1,0,0)
	var A=a.Arsenal
	check(worth(A.ADDER,1.8,behind,0)>90.,"one flare in the window beats an ordinary heat missile")
	check(range(30).all(func(_i): return worth(A.ADDER,1.8,behind,0)>90.),"every time")
	var early=worth(A.ADDER,4.,behind,0)
	var late=worth(A.ADDER,.5,behind,0)
	check(early>.2 and early<.5 and late>.2 and late<.5,"early %.2f and late %.2f are worth less than half"%[early,late])
	check(worth(A.ADDER,7.,behind,0)==0.,"far too early is worth nothing")
	p.spool=1.49
	var hot=worth(A.ADDER,1.8,behind,0)
	check(hot>.1 and hot<.4 and a.judged[1]==a.seekers.HOT,"with the afterburner lit only %.2f, and it says so"%hot)
	p.spool=.4
	check(worth(A.EMBER,3.5,behind,0)<.6 and worth(A.EMBER,2.,behind,0)>90.,"the window belongs to the missile")
	p.spool=.9
	check(worth(A.ADDER,1.8,behind,1)==0. and a.judged[1]==a.seekers.WRONG,"chaff does nothing to a heat seeker")
	check(worth(A.PIKE,2.,beam,0)==0.,"flares do nothing to a radar missile")
	check(worth(A.PIKE,2.,beam,1)>90.,"chaff across its path beats a radar missile")
	var tail=worth(A.PIKE,2.,behind,1)
	check(tail<.8 and a.judged[1]==a.seekers.NOSE_ON,"flying away from it only %.2f"%tail)
	check(worth(A.SCORPION,1.8,behind,0)<1.2 and worth(A.LANCE,2.,beam,1)<1.9,"the tough ones take more than one")
	clear()
	a.seekers.pop(p,0)
	check(a.judged[1]==a.seekers.NOTHING,"a flare without a missile is reported as wasted")
	# A break turn fills the rest, and only in the last moment.
	var s=shot(A.ADDER,1.2,behind)
	s.press=.6
	p.gs=p.tune.max_g*.9
	for i in 60:
		if s.target: a.seekers.guide(s,1./60.)
	check(not s.target and a.judged[1]==a.seekers.BROKEN,"a hard turn finishes it off")
	s=shot(A.ADDER,3.,behind)
	s.press=.6
	for i in 30: a.seekers.guide(s,1./60.)
	check(s.target==p and s.press<.6,"turning too early does not help")
	p.gs=1.
	# Old radar missiles need the launching aircraft.
	ai.basis=Basis.looking_at(ai.position.direction_to(p.position))
	s=shot(A.BEAGLE,4.,behind)
	for i in 90: a.seekers.guide(s,1./60.)
	check(s.target==p,"follows while the launcher points at the target")
	ai.basis=Basis.looking_at(Vector3.BACK)
	for i in 90:
		if s.target: a.seekers.guide(s,1./60.)
	check(not s.target and a.judged[1]==a.seekers.UNLIT,"lost once the launcher turns away")
	s=shot(A.PIKE,4.,behind)
	for i in 90: a.seekers.guide(s,1./60.)
	check(s.target==p,"a missile with its own radar does not care")
	# Heat: a tailpipe is seen from further away than a nose, and burners show from all sides.
	p.spool=.9
	ai.spool=.9
	ai.position=Vector3(0,3000,-2000)
	p.basis=Basis.IDENTITY
	p.stores.kit=p.stores.pack(0,A.ADDER,A.PIKE,A.ANVIL)
	ai.basis=Basis.IDENTITY
	var tail_reach=a.reach(p,1,ai)
	ai.basis=Basis.looking_at(Vector3.BACK)
	var nose_reach=a.reach(p,1,ai)
	ai.spool=1.4
	var lit_reach=a.reach(p,1,ai)
	check(nose_reach<tail_reach*.65 and lit_reach>nose_reach*1.5 and a.reach(p,2,ai)>0.,"heat range %.0f m from behind, %.0f m nose on, %.0f m nose on with burner"%[tail_reach,nose_reach,lit_reach])
	ai.position=Vector3(0,3000,3000)
	# The sun: old seekers go for it, the newest does not care. Never under a sky without sun.
	var sky=g.weather.sky
	g.weather.sky=range(g.weather.SKIES.size()).filter(func(i): return g.weather.SKIES[i].power>.5)[0]
	p.position=Vector3(0,9000,0) # Above every cloud
	var sun=g.weather.sunlight()
	var ends={}
	for id in [A.EMBER,A.ADDER,A.SCORPION]:
		s=shot(id,6.,-sun)
		for i in 170:
			if s.target: a.seekers.guide(s,1./60.)
		ends[id]=s.target==null
	check(ends=={A.EMBER:true,A.ADDER:true,A.SCORPION:false},"flying into the sun shakes off old heat seekers, not the newest %s"%[ends])
	s=shot(A.ADDER,6.,sun)
	for i in 170: a.seekers.guide(s,1./60.)
	check(s.target==p,"with the sun behind the missile nothing happens")
	var dull=range(g.weather.SKIES.size()).filter(func(i): return g.weather.SKIES[i].power<=.5)
	if dull:
		g.weather.sky=dull[0]
		check(not a.seekers.glare(A.LIST[A.EMBER],p.position,p.position+sun*900.),"no sun, no glare")
	g.weather.sky=sky
	# Thick cloud hides a target from heat seekers, not from radar.
	var wet=null
	for i in 6000:
		var at=Vector3(fmod(i*733.,20000.)-10000.,1300.+fmod(i*37.,2400.),fmod(i*1931.,20000.)-10000.)
		if g.weather.bank(at,g.scenario)>.9:
			wet=at
			break
	check(wet!=null,"found a cloud at %s"%wet)
	if wet!=null:
		p.position=wet
		var lost={}
		for id in [A.SCORPION,A.PIKE]:
			s=shot(id,6.,behind)
			for i in 60:
				if s.target: a.seekers.guide(s,1./60.)
			lost[id]=s.target==null
		check(lost=={A.SCORPION:true,A.PIKE:false},"cloud shakes off heat, not radar %s"%[lost])
	p.position=Vector3(0,3000,0)
	clear()
	# Buttons
	p.stores.refill()
	a.handle("flare")
	a.handle("flare")
	check(p.stores.decoys==[9,10],"one drop at a time")
	p.stores.decoys[0]=0
	a.signal_time=[0.,0.]
	a.handle("flare")
	check(p.stores.decoys[0]==0,"runs out")
	# The AI goes through the same door.
	ai.spool=.5 # The Warden runs hot. It has to throttle back for one flare to be enough.
	ai.linear_velocity=Vector3.FORWARD*210.
	clear()
	a.launch(p,1,ai,Vector3.BACK,A.ADDER)
	s=a.shots.back()
	s.life=3.
	s.v=Vector3.FORWARD*600.
	s.node.position=ai.position+Vector3.BACK*700.
	a.seekers.pop(ai,0)
	check(not s.target,"the AI beats a missile by the same rule")
	print("SEEKERS ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
