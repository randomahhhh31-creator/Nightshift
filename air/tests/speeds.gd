extends SceneTree
# Level full-power flight for every aircraft, low down and high up: speeds reached and the time to reach
# them, with the afterburner kept cool so that only thrust and drag are measured.
# godot --headless --path . --fixed-fps 60 --script tests/speeds.gd -- only=0,1 secs=150
const Jet=preload("res://flight/jet.gd")
func _initialize(): call_deferred("run")
func run():
	var only=[]
	var secs=150
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="): only=Array(a.substr(5).split(",")).map(func(x): return int(x))
		if a.begins_with("secs="): secs=int(a.substr(5))
	for id in Jet.FRAMES.size():
		if not only.is_empty() and id not in only: continue
		var line="%-8s"%Jet.FRAMES[id].title
		for alt in [300.,9000.]:
			var j=Jet.new()
			j.fit(id)
			j.position.y=alt
			var from=600./3.6 if not j.frame.propeller else 350./3.6
			j.linear_velocity=Vector3.FORWARD*from
			j.throttle=1.3
			root.add_child(j)
			j.stores.loaded=0
			var marks={}
			var top=0.
			for i in secs*60:
				j.heat=0.
				j.aim=Vector3(0,clampf((alt-j.position.y)*.0004,-.05,.05),-1).normalized()
				await physics_frame
				var kmh=j.linear_velocity.length()*3.6
				top=maxf(top,kmh)
				for m in [900,1200,1800]:
					if kmh>=m and not marks.has(m): marks[m]=i/60.
			line+=" | %5.0f m top %4.0f km/h M%.2f  900@%s 1200@%s 1800@%s"%[alt,top,top/3.6/sqrt(401.87*(288.15-clampf(alt,0.,11000.)*.0065)),str(marks.get(900,"-")).left(5),str(marks.get(1200,"-")).left(5),str(marks.get(1800,"-")).left(5)]
			j.queue_free()
			await physics_frame
		print(line)
	quit()
