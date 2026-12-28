extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var w=preload("res://world/weather.gd").new()
	root.add_child(w)
	var span=0
	var longest=0
	var location=Vector3.ZERO
	var peak=0.
	var samples=FileAccess.open("res://logs/clouds.csv",FileAccess.WRITE)
	samples.store_line("x,y,z,density")
	for x in range(-12000,12000,1000):
		span=0
		for z in range(-14500,14500,50):
			var p=Vector3(x,1850,z)
			var d=w.bank(p,0.)
			samples.store_csv_line(PackedStringArray([x,1850,z,d]))
			span=span+50 if d>.55 else 0
			if span>longest:
				longest=span
				location=p-Vector3.BACK*span*.5
			peak=maxf(d,peak)
	samples.close()
	print("Bank ",longest," m at ",location," peak ",peak)
	var transitions=0
	var inside=false
	for y in range(0,6500,20):
		var dense=w.bank(Vector3(location.x,y,location.z),0.)>.55
		if dense!=inside:
			inside=dense
			transitions+=1
			print("Crossing ",y," inside ",inside)
	quit(0 if longest>1800 and transitions>=2 and not inside else 1)
