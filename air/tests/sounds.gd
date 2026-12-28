extends SceneTree
# Explosions: one sound per event, changing takes, quieter, duller and later with distance, bounded voices.
var ok=true
var g
var r
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func fresh():
	r.later.clear()
	r.last.clear()
	for p in r.world: p.stream=null
	r.world_turn=0
func used(): return r.world.filter(func(p): return p.stream!=null)
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	r=g.audio
	# A windowless run makes no voices, so give it the same number.
	if r.world.is_empty():
		for i in 18:
			var p=AudioStreamPlayer3D.new()
			r.add_child(p)
			r.world.append(p)
	var ear=g.cam.global_position
	fresh()
	r.at("kill",ear+Vector3(100,0,0))
	r.at("kill",ear+Vector3(110,0,0))
	check(used().size()==1,"two reports of one explosion make one sound")
	check(used()[0].global_position.is_equal_approx(ear+Vector3(100,0,0)),"it comes from where it happened")
	r.at("kill",ear+Vector3(-190,0,0))
	check(used().size()==2,"another explosion elsewhere is heard too")
	var takes={}
	var before=null
	var repeats=0
	for i in 60:
		var s=r.pick("kill")
		if s==before: repeats+=1
		before=s
		takes[s]=true
	check(takes.size()==4 and repeats==0,"four takes, never the same twice in a row")
	var heard={}
	for d in [300.,1200.,4000.]:
		fresh()
		r.at("kill",ear+Vector3(0,0,-d))
		heard[d]={"keys":r.later.map(func(x): return x[1]),"wait":r.later[0][0],"gain":r.later.map(func(x): return x[2]).max()}
	print("INFO ",heard)
	check(heard[300.].keys==["kill"] and heard[1200.].keys==["kill","far"] and heard[4000.].keys==["far"],"crack close by, rumble far away, both between")
	check(heard[300.].gain>heard[1200.].gain and heard[1200.].gain>heard[4000.].gain,"quieter with distance")
	check(heard[4000.].wait>heard[300.].wait+3.,"later with distance")
	fresh()
	r.at("kill",ear+Vector3(0,0,-9500))
	r.at("gun",ear+Vector3(0,0,-6500))
	check(r.later.is_empty(),"nothing from beyond hearing range")
	fresh()
	for i in 200: r.at("hit",ear+Vector3(60.*i*cos(i),0,60.*i*sin(i)))
	check(r.later.size()<=28,"waiting sounds are limited, %d"%r.later.size())
	fresh()
	r.place("kill",ear,1.,1.)
	var boom=used()[0]
	for i in 100: r.place("gun",ear,.5,1.)
	check(boom.stream in r.FX.kill,"a burst of gunfire does not cut off an explosion")
	quit(0 if ok else 1)
