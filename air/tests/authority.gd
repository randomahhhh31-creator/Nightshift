extends SceneTree
const Jet=preload("res://flight/jet.gd")
func _initialize(): call_deferred("run")
func run():
	var ok=true
	for mask in range(1,8):
		var j=Jet.new()
		j.position.y=2200
		j.linear_velocity=Vector3.FORWARD*195.
		j.aim=Vector3(-.7,-.6,-1).normalized()
		# Negative yaw and roll oppose instructor response to a left aim.
		j.manual=Vector3(1 if mask&1 else 0,-1 if mask&2 else 0,-1 if mask&4 else 0)
		root.add_child(j)
		for i in 5: await physics_frame
		var pre=j.controls
		for k in 3:
			if mask&(1<<k): ok=ok and pre[k]*j.manual[k]>.1 and j.assist[k]==0.
			else: ok=ok and j.assist[k]==1.
		j.manual=Vector3.ZERO
		await physics_frame
		ok=ok and (j.controls-pre).length()<.25
		for i in 37: await physics_frame
		ok=ok and j.assist==Vector3.ONE
		print("axes ",mask," ",pre," restored ",j.assist)
		j.queue_free()
		await physics_frame
	print("Authority ",ok)
	quit(0 if ok else 1)
