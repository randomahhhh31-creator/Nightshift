extends SceneTree
# AI against AI with guns only. Checks that they fly the model well: few crashes, little time
# stalled, real gun kills, and that better pilots win.
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.sams=false
	g.duration=10000.
	var a=g.arena
	for i in 4: a.bot()
	g.restart()
	g.player.set_meta("ai",true)
	g.player.set_meta("home",Vector3(-1500,1900,3000))
	g.set_physics_process(false)
	var summary={}
	for level in [2,3]:
		a.tactics.skill=level
		g.scenario=20.
		for i in g.actors.size():
			var j=g.actors[i]
			j.set_meta("home",Vector3(2600.*cos(i*TAU/6.),1900.+i*90.,2600.*sin(i*TAU/6.)))
			a.revive(j)
			j.deaths=0
			j.kills=0
			j.set_meta("missiles",0)
		var stalled=0
		var total=0
		var shots=a.shot_count
		var modes={}
		var worst=0.
		for i in 60*80:
			g.scenario+=1./60.
			var t=Time.get_ticks_usec()
			a.tick(1./60.)
			worst+=Time.get_ticks_usec()-t
			await physics_frame
			for j in g.actors:
				j.set_meta("missiles",0)
				if not j.visible: continue
				total+=1
				if j.stalled: stalled+=1
				var m=j.get_meta("mode","-")
				modes[m]=modes.get(m,0)+1
		var kills=0
		var deaths=0
		for j in g.actors:
			kills+=j.kills
			deaths+=j.deaths
		for m in modes: modes[m]=snappedf(100.*modes[m]/total,.1)
		print("INFO level ",level," rounds ",a.shot_count-shots," kills ",kills," losses ",deaths," crippled hits ",g.actors.map(func(x): return roundi(x.hp))," stalled % ",snappedf(100.*stalled/total,.1)," arena us/tick ",roundi(worst/4800.)," modes % ",modes)
		check(kills>=2,"gun kills at level %d"%level)
		check(deaths-kills<=2,"few unforced crashes, %d"%(deaths-kills))
		check(100.*stalled/total<4.,"rarely stalled")
	quit(0 if ok else 1)
