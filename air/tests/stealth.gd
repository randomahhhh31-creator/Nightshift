extends SceneTree
# Stealth aircraft: no marker, no radar dot, no lock and no AI interest from far away, until a bay opens
# or the distance is short. The same rule for the player, the AI and ground launchers.
var ok=true
var g
var a
var p
var t
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func place(far):
	p.position=Vector3(0,3000,0)
	p.basis=Basis.IDENTITY
	t.position=Vector3(0,3000,-far)
	t.basis=Basis.IDENTITY
	for j in [p,t]:
		j.stores.shown=0.
		j.stores.bay=0.
		j.stores.bay_open=0.
func radar(): return a.contacts().any(func(c): return c.node==t)
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.set_physics_process(false)
	a=g.arena
	p=g.player
	t=g.actors[1]
	for j in g.actors: j.freeze=true
	var ai=a.tactics
	for id in g.Jet.FRAMES.size():
		var f=g.Jet.FRAMES[id]
		g.refit(t,id)
		g.refit(p,0)
		if f.stealth_range<=0.:
			place(7000.)
			if a.hidden(p,t): check(false,f.title+" is an ordinary aircraft")
			continue
		check(f.stealth_range>=3000. and f.stealth_range<=4000. and f.era==4,"%s hides beyond %.1f km"%[f.title,f.stealth_range*.001])
		# Far away: nothing at all.
		place(f.stealth_range+900.)
		a.selected=t
		a.weapon=2
		var why=a.seeker_reason()
		a.keep_target()
		check(a.selected!=t and not radar() and why.begins_with("STEALTH") and ai.nearest(a,p,15000.)==null,"  at %.1f km: target dropped, no radar dot, no lock, the AI knows nothing"%(t.position.distance_to(p.position)*.001))
		var guess=ai.suspect(a,p)
		check(guess!=null and guess.distance_to(t.position)<4000.,"  the AI only has a rough area to search")
		# The bay opens.
		t.stores.bay_open=.55
		for i in 30: t.stores.doors(1./60.)
		a.cycle()
		check(a.selected==t and radar() and ai.nearest(a,p,15000.)==t and a.why(p,2,t)=="","  bay open: on radar and can be locked")
		for i in 60*7: t.stores.doors(1./60.)
		a.keep_target()
		check(a.selected!=t and not radar(),"  gone again a few seconds after it closed")
		# Close by, bay shut.
		place(f.stealth_range-400.)
		a.cycle()
		check(a.selected==t and radar() and a.why(p,2,t)=="","  at %.1f km: seen and locked with the bay shut"%(t.position.distance_to(p.position)*.001))
		a.weapon=1
		place(minf(2200.,a.reach(p,1,t)*.9))
		check(a.why(p,1,t)=="","  heat seekers lock close by")
		# A missile from an outer rail gives it away as well.
		place(f.stealth_range+900.)
		a.launch(t,1,p,Vector3.BACK)
		check(not a.hidden(p,t),"  firing shows it")
		for s in a.shots: s.node.queue_free()
		a.shots.clear()
		t.team=0
		p.team=0
		place(f.stealth_range+900.)
		check(not a.hidden(p,t) and radar(),"  friends always see it")
		t.team=-1
		p.team=-1
	# What the pilot is told.
	g.refit(p,g.Jet.NAMES.find("spectre"))
	for x in g.actors: x.visible=x in [p,t]
	g.sams=false
	p.show()
	t.show()
	p.stores.shown=0.
	p.position=Vector3(0,3000,0)
	t.position=Vector3(0,3000,-6000)
	a.known=null
	a.watch(p)
	var far_off=a.watching.size()
	t.position.z=-2000.
	a.watch(p)
	check(far_off==0 and a.watching==[t] and a.notice.begins_with("DETECTED"),"told when found: %s"%a.notice)
	t.position.z=-6000.
	a.watch(p)
	check(a.watching.is_empty() and a.notice=="UNSEEN AGAIN","and when hidden again")
	p.stores.reveal()
	a.watch(p)
	check(a.watching==[t],"an open bay counts as found")
	print("STEALTH ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
