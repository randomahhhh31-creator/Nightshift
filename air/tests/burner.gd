extends SceneTree
# Afterburner latch, endurance, cooling, no gain from tapping, and the same rule for the AI.
var ok=true
var g
var j
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func key(code,down):
	var e=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	Input.parse_input_event(e)
func steps(n):
	for i in n: await physics_frame
func _initialize(): call_deferred("run")
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.safe=true
	g.sams=false
	g.arena.active_ai=false
	j=g.player
	g.pilot.dry=.5
	await steps(5)
	key(KEY_SHIFT,true)
	await steps(90)
	check(is_equal_approx(j.throttle,1.) and not j.boost,"holding throttle up stops at 100%")
	key(KEY_SHIFT,false)
	await steps(4)
	key(KEY_SHIFT,true)
	await steps(3)
	check(is_equal_approx(j.throttle,1.3) and j.boost,"second press lights the afterburner at once")
	key(KEY_SHIFT,false)
	await steps(120)
	check(j.boost and j.heat>.05,"stays lit without holding, heat %.2f"%j.heat)
	key(KEY_CTRL,true)
	await steps(3)
	check(is_equal_approx(j.throttle,1.) and not j.boost,"throttle down puts it out, back at 100%")
	key(KEY_CTRL,false)
	await steps(30)
	check(is_equal_approx(j.throttle,1.),"a tap does not cut the throttle")
	key(KEY_CTRL,true)
	await steps(70)
	key(KEY_CTRL,false)
	check(j.throttle<.65,"holding it does, now %.2f"%j.throttle)
	for id in 3:
		g.refit(j,id)
		g.arena.revive(j)
		g.pilot.light(g,true)
		var t=0
		while not j.cooked and t<2400:
			await physics_frame
			t+=1
		await steps(2)
		check(absf(t/60.-j.frame.burner_time)<.3 and not j.boost and is_equal_approx(j.throttle,1.),"%s overheats after %.1f s and falls back to 100%%"%[j.frame.title,t/60.])
		g.pilot.light(g,true)
		await steps(2)
		check(not g.pilot.burner,"cannot be lit while hot")
		t=0
		while j.cooked and t<2400:
			await physics_frame
			t+=1
		check(absf(t/60.-(1.-j.REARM)*j.frame.burner_cool)<1.5,"ready again after %.1f s"%(t/60.))
	# Tapping: half on, half off can never beat the plain rates.
	g.arena.revive(j)
	j.instructor=true
	g.set_physics_process(false)
	var lit=0
	for i in 60*60:
		j.throttle=1.3 if i%20<10 else 1.
		j.aim=Vector3.FORWARD
		j.position=Vector3(0,3000,0)
		await physics_frame
		if j.boost: lit+=1
	check(lit/60.<j.frame.burner_time+(60.-j.frame.burner_time)*j.frame.burner_time/j.frame.burner_cool,"tapping for a minute gives %.1f s of burner"%(lit/60.))
	# AI asks for it like a player and is refused like a player.
	var ai=g.actors[1]
	ai.freeze=false
	ai.throttle=1.3
	ai.instructor=true
	for i in 60*26:
		ai.aim=Vector3.FORWARD
		ai.position=Vector3(500,3000,0)
		await physics_frame
	check(ai.cooked and not ai.boost and ai.demand()==1.,"AI engine overheats too")
	quit(0 if ok else 1)
