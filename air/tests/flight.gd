extends SceneTree
const Jet=preload("res://flight/jet.gd")
func _initialize(): call_deferred("run")
func run():
	var file=FileAccess.open("res://logs/flight.csv",FileAccess.WRITE)
	print(file.get_path_absolute())
	file.store_line("test,t,speed,height,climb,aoa,g,lift,drag,omega,error_deg,usec")
	var ok=true
	for name in ["acceleration","turn","recovery","climb","stability"]:
		var j=Jet.new()
		j.position=Vector3(0,2200,0)
		j.linear_velocity=Vector3(0,-72,-92) if name=="recovery" else Vector3(0,0,-182)
		j.throttle=1.3 if name in ["acceleration","recovery"] else .68
		root.add_child(j)
		var peak=0.
		var error=0.
		var saw=false
		var cost=0.
		var last=0.
		var min_v=500.
		for i in 720:
			var t=i/60.
			if name=="turn": j.aim=Vector3.FORWARD.rotated(Vector3.UP,-t*.21)
			if name=="climb": j.aim=Vector3(0,.23,-1).normalized()
			if name=="stability": j.aim=Vector3(.6,.07,-1).normalized() if t<5. else Vector3.FORWARD
			await physics_frame
			var err=rad_to_deg((-j.basis.z).angle_to(j.aim))
			if i>600: error=maxf(error,err)
			if i>4: min_v=minf(min_v,j.speed)
			peak=maxf(peak,absf(j.gs))
			saw=saw or j.stalled
			cost+=j.elapsed_us
			last=err
			if i%6==0: file.store_csv_line(PackedStringArray([name,t,j.speed,j.position.y,j.linear_velocity.y,rad_to_deg(j.aoa),j.gs,j.lift,j.drag,j.angular_velocity.length(),err,j.elapsed_us]))
		var passed=j.linear_velocity.is_finite() and j.position.y>800. and not j.stalled
		match name:
			"acceleration": passed=passed and j.speed>235.
			"turn": passed=passed and error<8. and absf(j.position.y-2200.)<30. and peak>2. and min_v>95.
			"recovery": passed=passed and saw and absf(j.aoa)<.15 and j.linear_velocity.y> -10.
			"climb": passed=passed and j.position.y>2500.
			"stability": passed=passed and error<4. and j.angular_velocity.length()<.06
		print(name," ",passed," v %.1f alt %.0f g %.1f err %.2f us %.1f"%[j.speed,j.position.y,peak,error,cost/720.])
		ok=ok and passed
		j.queue_free()
		await physics_frame
	file.close()
	quit(0 if ok else 1)
