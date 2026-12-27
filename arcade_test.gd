extends SceneTree
const Drive=preload("res://drive.gd")
func _initialize():
	var road=preload("res://course.gd").new(4)
	for model in [1,3]:
		for style in ["grip","lift","slide"]:
			var sim=Drive.new(road,model,0,1)
			var car=sim.player
			car.d=230.
			car.v=39.
			var a=sim.chassis
			a.gear=3
			var peak=0.
			var corner=0.
			for i in 72:
				var steer=1. if i>=5 and i<31 else 0.
				var throttle=0. if style=="lift" and i>=12 and i<19 else 1.
				var hand=1. if style=="slide" and i>=19 and i<24 else 0.
				sim.tick(1./60.,Vector3(steer,throttle,hand))
				peak=maxf(peak,absf(a.beta))
				corner=maxf(corner,absf(a.rate))
			print(model," ",style," peak slip %.1f deg yaw %.1f deg/s"%[rad_to_deg(peak),rad_to_deg(corner)])
			if style!="grip" and (peak<.22 or peak>.85): quit(1); return
	print("ARCADE PASS")
	quit()
