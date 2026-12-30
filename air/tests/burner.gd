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
	check(is_equal_approx(j.throttle,1.3) and j.boost,"holding throttle up runs on into the afterburner")
	key(KEY_SHIFT,false)
	await steps(120)
	check(j.boost and j.heat>.003,"stays lit without holding, fuel used %.3f"%j.heat)
	key(KEY_CTRL,true)
	await steps(3)
	check(not j.boost and j.throttle<=1.,"throttle down puts it out at once")
	await steps(70)
	key(KEY_CTRL,false)
	check(j.throttle<.65,"holding it cuts the throttle, now %.2f"%j.throttle)
	await steps(4)
	key(KEY_SHIFT,true)
	await steps(30)
	check(not j.boost,"short of 100% it does not light")
	key(KEY_SHIFT,false)
	# Jets never overheat. The fuel is the limit.
	g.arena.revive(j)
	g.pilot.light(g,true)
	g.set_physics_process(false)
	j.instructor=true
	j.throttle=1.3
	var before=0.
	for i in 60*60:
		j.aim=Vector3.FORWARD
		j.position=Vector3(0,3000,0)
		await physics_frame
	var rate=j.heat/60.
	check(j.boost and not j.cooked and rate>0. and 1./rate>j.frame.tank*60.,"a minute of afterburner uses %.0f%% of the tank, enough for %.1f min at 3 km"%[j.heat*100.,1./rate/60.])
	before=j.heat
	j.throttle=.5
	for i in 60*20:
		j.aim=Vector3.FORWARD
		j.position=Vector3(0,3000,0)
		await physics_frame
	check(j.heat>before and (j.heat-before)/20.<rate*.3 and not j.boost,"cruising uses far less and nothing comes back")
	j.heat=.999
	j.throttle=1.3
	for i in 60*4:
		j.aim=Vector3.FORWARD
		j.position=Vector3(0,3000,0)
		await physics_frame
	check(j.cooked and not j.boost and j.demand()==0. and j.spool<.1,"a dry tank stops the engine, spool %.2f"%j.spool)
	g.pilot.light(g,true)
	check(not g.pilot.burner or j.cooked,"and it cannot be lit")
	g.arena.revive(j)
	check(j.heat==0. and not j.cooked,"a new aircraft is full")
	# Propeller aircraft keep emergency power that overheats and cools.
	g.refit(j,13)
	g.arena.revive(j)
	j.throttle=1.3
	var t=0
	while not j.cooked and t<6000:
		j.aim=Vector3.FORWARD
		j.position=Vector3(0,3000,0)
		j.linear_velocity=j.linear_velocity.limit_length(150.)
		await physics_frame
		t+=1
	check(absf(t/60.-j.frame.burner_time)<.5 and j.demand()==1.,"%s overheats after %.1f s and falls back to 100%%"%[j.frame.title,t/60.])
	t=0
	j.throttle=1.
	while j.cooked and t<6000:
		j.position=Vector3(0,3000,0)
		await physics_frame
		t+=1
	check(absf(t/60.-(1.-j.REARM)*j.frame.burner_cool)<2.,"ready again after %.1f s"%(t/60.))
	quit(0 if ok else 1)
