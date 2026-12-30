extends SceneTree
# A fast jet going straight up gets only what its engine gives: speed changes by thrust minus drag minus
# gravity. The help past the speed of sound is stronger than gravity and must not work in a climb.
# godot --headless --path . --fixed-fps 60 --script tests/climb.gd
const Jet=preload("res://flight/jet.gd")
const Airframe=preload("res://flight/airframe.gd")
func _initialize(): call_deferred("run")
func run():
	var bad=0
	for id in Jet.FRAMES.size():
		if Jet.FRAMES[id].dash<=0.: continue
		var line="%-8s"%Jet.FRAMES[id].title
		for alt in [500.,4000.,8000.]:
			var j=Jet.new()
			j.fit(id)
			j.position.y=alt
			j.basis=Basis(Vector3.RIGHT,PI*.5)
			j.linear_velocity=Vector3.UP*(1500./3.6)
			j.throttle=1.3
			j.spool=1.3
			j.aim=Vector3.UP
			root.add_child(j)
			j.stores.loaded=0
			var most=-INF
			for i in 60*6:
				j.heat=0.
				await physics_frame
				# The engine alone, without the help.
				var engine=j.tune.thrust*pow(exp(-j.position.y/8800.),.65)*Airframe.ram(j.spool,j.mach)
				most=maxf(most,(j.thrust-engine)/j.mass)
			if most>.5: bad+=1
			line+=" | %5.0f m: %4.0f km/h after 6 s, help %.1f m/s2"%[alt,j.linear_velocity.length()*3.6,most]
			j.queue_free()
			await physics_frame
		print(line)
	print("climb: ","OK" if bad==0 else "FAIL %d"%bad)
	quit(0 if bad==0 else 1)
