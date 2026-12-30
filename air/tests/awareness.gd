extends SceneTree
# Each tactical state is reached from the situation it is meant for, with the limits a player has.
var ok=true
var g
var a
var p
var j
var ai
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
# Player at the origin flying north, AI at an offset with a heading and speed.
func place(offset,yaw=0.,speed=200.):
	a.revive(p)
	a.revive(j)
	for s in a.shots: s.node.queue_free()
	a.shots.clear()
	g.scenario+=60.
	p.position=Vector3(0,3000,0)
	p.linear_velocity=Vector3.FORWARD*200.
	p.speed=200.
	j.rotation.y=yaw
	j.position=p.position+offset
	j.linear_velocity=-j.basis.z*speed
	j.speed=speed
	j.set_meta("next",g.scenario)
	j.get_meta("mind").since=g.scenario-9.
func think(n=14):
	for i in n:
		g.scenario+=.1
		ai.step(a,j,.1)
	return ai.label(j)
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.set_physics_process(false)
	a=g.arena
	j=g.actors[1]
	p=g.player
	ai=a.tactics
	for x in [p,j]: x.freeze=true
	var site=a.sites[0]
	check(a.contacts().any(func(c): return c.node==site and not c.air),"ground radar")
	a.weapon=2
	a.lock=1.25
	check(a.contacts()[0].locked,"selected lock")
	p.hp=40.
	a.weapon=0
	p.stores.rounds=[0,0]
	p.stalled=true
	p.position.y=g.terrain.ground(p.position.x,p.position.z)+50.
	a.update_alerts(.01)
	check(a.alerts.size()==4 and a.warnings>0,"warning dispatch")
	p.stalled=false
	ai.skill=0
	place(Vector3(0,0,1300))
	check(think()=="SEARCHING" and a.shots.is_empty(),"passive never attacks")
	ai.skill=3
	place(Vector3(0,0,9000))
	j.stores.loaded=0 # With radar missiles it would fire from here
	var word=think()
	check(word=="APPROACHING","approach from 9 km without missiles, is %s"%word)
	place(Vector3(0,0,2000))
	j.stores.empty(1)
	j.stores.empty(2)
	check(think()=="PURSUING","pursue without missiles")
	place(Vector3(0,0,1700))
	var said=think(4)
	think(12)
	check(said=="MISSILE ATTACK" and a.shots.any(func(s): return s.owner==j and s.kind in [1,2] and s.target==p) and j.stores.count(1)+j.stores.count(2)==j.stores.room(1)+j.stores.room(2)-1,"missile attack, launch uses its own load")
	place(Vector3(0,0,420))
	check(think()=="GUN ATTACK" and a.shots.any(func(s): return s.owner==j and s.kind==0) and j.stores.count(0)<j.stores.room(0),"gun attack from behind")
	place(Vector3(0,0,-500))
	check(think()=="REPOSITIONING" and j.aim.dot(Vector3.FORWARD)<.5,"turns at an enemy on its tail instead of defending")
	check(think(26)=="DEFENSIVE" and j.aim.y<-.3,"dives away when the turn does not shake them off")
	think(60)
	check(think(1)!="DEFENSIVE","and goes back to the attack")
	place(Vector3(0,0,200),0.,330.)
	think(4)
	check(j.brake and j.throttle<.5,"slows down behind a slower enemy instead of flying past")
	place(Vector3(0,0,1800),0.,88.)
	j.stores.empty(1)
	j.stores.empty(2)
	check(think()=="ENERGY RECOVERY" and j.aim.y<0. and j.aim.dot(Vector3.FORWARD)>.5,"very slow, gets speed back while still facing the enemy")
	place(Vector3(0,0,900))
	a.launch(p,2,j,Vector3.BACK)
	a.shots.back().node.position=j.position+Vector3(0,0,-900)
	a.shots.back().v=Vector3.BACK*600.
	var had=j.stores.decoys[1]
	var states=[]
	for i in 11: states.append(think(1))
	var fooled=a.shots.any(func(s): return s.kind==2 and s.lure!=null)
	check((states.has("DEFENSIVE") or fooled) and j.stores.decoys[1]<had and j.stores.decoys[0]==j.frame.flares,"defends against a radar missile with chaff , fooled at once %s, states %s"%[fooled,states])
	place(Vector3(0,0,900))
	j.hp=10.
	check(think()=="DISENGAGING","breaks off when nearly destroyed")
	j.hp=100.
	place(Vector3(0,0,1500))
	j.hull.flags|=j.Hull.FIRE
	check(think()=="DAMAGED RECOVERY","dives to put out a fire")
	j.hull.reset()
	place(Vector3(0,0,900))
	j.stalled=true
	check(think()=="STALL RECOVERY","stall recovery")
	j.stalled=false
	j.position.y=g.terrain.ground(j.position.x,j.position.z)+65.
	check(think()=="TERRAIN AVOIDANCE" and j.aim.y>.3,"terrain avoidance")
	place(Vector3(0,0,900))
	j.position=Vector3(43500,3000,0)
	p.position=Vector3(43500,3000,-5000)
	check(think()=="RETURNING","returns to the area")
	# Ground launchers help the AI. They fire at players only.
	place(Vector3(0,0,900))
	site.show()
	site.position=j.position+Vector3(600,-900,0)
	check(ai.nearest(a,site,5200.,true)==p,"ground launchers ignore the AI")
	# Weaker pilots notice later and shoot worse, with the same aircraft.
	var delay={}
	for level in [1,3]:
		ai.skill=level
		place(Vector3(0,0,-500))
		delay[level]=0
		while ai.label(j)!="DEFENSIVE" and delay[level]<120: think(1); delay[level]+=1
	check(delay[1]>delay[3]+5,"cadet reacts to a pursuer %.1f s later than an ace"%((delay[1]-delay[3])*.1))
	# After a kill it comes back in front of the player, at a distance and facing them.
	for i in 12:
		a.revive(j)
		a.arrive(j)
		var gap=j.position-p.position
		if gap.length()<2800. or (-j.basis.z).angle_to(-gap)>.05 or j.position.y<g.terrain.ground(j.position.x,j.position.z)+700.: ok=false; print("FAIL arrival ",gap)
	# The word shown to a guest is the state on the host.
	var Codec=g.net.Codec
	var b=PackedByteArray()
	b.resize(Codec.JET)
	Codec.put_jet(b,0,j,0.)
	check(int(Codec.get_jet(b,0)[23])&15==j.get_meta("state"),"state crosses the wire")
	quit(0 if ok else 1)
