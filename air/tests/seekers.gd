extends SceneTree
# Countermeasures give chances, never certainty, and the same rules hold for the AI.
var ok=true
var g
var a
var p
var ai
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func shot(kind,offset,owner=null):
	for s in a.shots: s.node.queue_free()
	a.shots.clear()
	a.launch(owner if owner else ai,kind,p,offset.normalized()*-1.)
	var s=a.shots.back()
	s.node.position=p.position+offset
	s.v=-offset.normalized()*560.
	s.life=1.
	return s
# Share of missiles fooled by one decoy
func rate(kind,what,offset,owner=null):
	var n=0
	for i in 400:
		var s=shot(kind,offset,owner)
		a.seekers.pop(p,what)
		if s.target==null: n+=1
	return n/400.
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.set_physics_process(false)
	g.sams=false
	a=g.arena
	a.seekers.dice.seed=11
	p=g.player
	ai=g.actors[1]
	p.freeze=true
	p.position=Vector3(0,3000,0)
	p.linear_velocity=Vector3.FORWARD*210.
	p.spool=.9
	p.boost=false
	var behind=Vector3(0,0,1200)
	var beam=Vector3(1200,0,0)
	var dry=rate(1,0,behind)
	check(dry>.25 and dry<.65,"flare against heat fools %.0f%%"%(dry*100.))
	p.spool=1.49
	var hot=rate(1,0,behind)
	check(hot<dry*.45,"with the afterburner lit only %.0f%%"%(hot*100.))
	p.spool=.9
	check(rate(1,1,behind)<.06 and rate(2,0,beam)<.06,"the wrong decoy does almost nothing")
	var tail=rate(2,1,behind)
	var side=rate(2,1,beam)
	check(side>tail*1.4 and side<.85,"chaff works %.0f%% from the side, %.0f%% from behind"%[side*100.,tail*100.])
	var ground=rate(2,1,beam,a.sites[0])
	check(absf(ground-side)>.03,"ground missile differs, %.0f%%"%(ground*100.))
	check(rate(1,0,Vector3(0,0,170))<dry*.75,"too late works worse")
	# A fooled missile flies at the decoy, then sometimes finds the target again.
	var again=0
	var lost=0
	for i in 200:
		var s=shot(1,behind)
		s.mark=p
		s.target=null
		s.lure={"what":0,"p":p.position,"v":Vector3(0,-30,-100),"until":s.life+.5}
		for k in 40:
			a.seekers.guide(s,1./60.)
			s.life+=1./60.
		if s.target==p: again+=1
		elif s.lure==null: lost+=1
	check(again>40 and lost>60 and again+lost==200,"after a decoy %d found the target again, %d did not"%[again,lost])
	# Flying out of the seeker's view
	var s=shot(1,Vector3(900,0,100))
	s.v=Vector3.FORWARD*500.
	a.seekers.guide(s,1./60.)
	check(s.target==null and a.notice.contains("LOST TRACK"),"loses a target far off its nose and says so")
	# Ammunition and pace
	g.set_physics_process(false)
	a.refill()
	a.signal_time=[0.,0.]
	for i in 5: a.handle("flare")
	check(a.decoys[0]==9,"one drop at a time")
	a.decoys[0]=0
	a.signal_time[0]=0.
	a.handle("flare")
	check(a.decoys[0]==0,"runs out")
	# End to end: a player who only drops one flare does not always survive.
	var survived=0
	p.freeze=false
	a.active_ai=false
	ai.position=Vector3(0,9000,9000)
	ai.freeze=true
	for i in 16:
		a.revive(p)
		p.position=Vector3(0,3000,0)
		p.linear_velocity=Vector3.FORWARD*210.
		p.throttle=.9
		p.instructor=true
		var m=shot(1,behind)
		a.signal_time[0]=0.
		a.decoys[0]=5
		for k in 260:
			if k==40: a.handle("flare")
			p.aim=Vector3.FORWARD
			g.scenario+=1./60.
			a.tick(1./60.)
			await physics_frame
			if not p.visible or not m in a.shots: break
		if p.visible and p.hp>90.: survived+=1
	check(survived>1 and survived<14,"one flare in straight flight saves %d of 16"%survived)
	quit(0 if ok else 1)
