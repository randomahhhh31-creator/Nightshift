extends SceneTree
const Jet=preload("res://flight/jet.gd")
func _initialize(): call_deferred("run")
func run():
	var file=FileAccess.open("res://logs/energy.csv",FileAccess.WRITE)
	file.store_line("case,t,speed_mps,alt_m,accel_mps2,pitch_deg,thrust_N,drag_N,specific_energy_Jkg,throttle")
	var dry=0.
	var ok=true
	for mode in ["dry","boost","vertical","climbing_turn","turn","dive","stall","terminal","transition"]:
		var j=Jet.new()
		j.position.y=2200.
		j.throttle=1.3 if mode in ["boost","vertical","terminal"] else (1. if mode=="dry" else .68)
		var angle=PI*.5 if mode=="vertical" else (-.55 if mode=="dive" else 0.)
		j.rotation.x=angle
		j.aim=-j.basis.z
		j.linear_velocity=j.aim*182.
		if mode=="stall": j.linear_velocity=Vector3(0,-72,-92)
		root.add_child(j)
		var seen=false
		var prev=j.linear_velocity.length()
		var acc=0.
		var high=0.
		var low=INF
		var height=0.
		var up=0.
		var down=0.
		for i in (7200 if mode=="terminal" else 720):
			var t=i/60.
			if mode in ["climbing_turn","turn"]:
				j.aim=Vector3(0,.3 if mode=="climbing_turn" else 0.,-1).normalized().rotated(Vector3.UP,-.21*t)
			if mode=="transition": j.throttle=.15 if t<3. or t>=8. else 1.3
			j.heat=0. # These curves are about thrust. burner.gd covers endurance.
			await physics_frame
			var v=j.linear_velocity.length()
			acc=(v-prev)*60.
			prev=v
			seen=seen or j.stalled
			high=maxf(high,v)
			low=minf(low,v)
			height=maxf(height,j.position.y)
			if i==410: up=j.thrust
			if i==690: down=j.thrust
			if i%6==0: file.store_csv_line(PackedStringArray([mode,t,v,j.position.y,acc,rad_to_deg(asin(clampf(-j.basis.z.y,-1.,1.))),j.thrust,j.drag,.5*v*v+9.81*j.position.y,j.throttle]))
		var pass_case=prev>0. and is_finite(prev)
		match mode:
			"dry": dry=prev; pass_case=prev>195.
			"boost": pass_case=prev>dry+30. and prev<295.
			"vertical": pass_case=high<184. and prev<168. and acc<0. and height>3300. # 1.18 to 1 on paper, but it still slows going straight up
			"climbing_turn": pass_case=prev<180. and height>2470.
			"turn": pass_case=absf(j.position.y-2200.)<30.
			"dive": pass_case=prev>218. and j.position.y<1600.
			"stall": pass_case=seen and not j.stalled and j.linear_velocity.y> -10.
			"terminal": pass_case=absf(acc)<.15 and prev<452. # Mach 1.35 at this height
			"transition": pass_case=up>3.*down and acc<0.
		print(mode," ",pass_case," speed %.2f..%.2f final %.2f accel %.3f alt %.0f"%[low,high,prev,acc,j.position.y])
		ok=ok and pass_case
		j.queue_free()
		j.heat=0. # These curves are about thrust. burner.gd covers endurance.
		await physics_frame
	file.close()
	quit(0 if ok else 1)
