extends SceneTree
const Drive=preload("res://drive.gd")
const Bench=preload("res://bench.gd")
var road=preload("res://course.gd").new()
func _initialize():
	for duration in [0,18,21,23,24,26,45]:
		var g=Drive.new(road,3,0,1)
		var a=g.chassis
		g.player.v=37.
		a.gear=3
		var peak=0.
		for i in 70:
			var steer=1. if i<10 else (-1. if i<33 else 0.)
			g.tick(1./60,Vector3(steer,0.,float(i<duration)))
			peak=maxf(peak,absf(rad_to_deg(a.beta)))
		print("hand ",duration," peak ",snapped(peak,.1)," end ",snapped(rad_to_deg(a.beta),.1)," yaw ",snapped(rad_to_deg(a.yaw),.1)," x ",g.player.x)
	for model in 4:
		for grid in [0,12]:
			var launch=Drive.new(road,model,grid,1)
			launch.collisions=false
			for j in 330:
				launch.tick(1./60,Vector3(0,1,0))
			print("launch ",model," grid ",grid," lateral offset ",launch.player.x," yaw ",launch.chassis.yaw)
	for test in ["no steering","first gear","race","reverse","brake","stress"]:
		var g=Drive.new(road,3,12 if test in ["race","stress"] else 0,1)
		var a=g.chassis
		var c=g.player
		var hit=false
		var max_speed=0.
		var rng=RandomNumberGenerator.new()
		rng.seed=12
		var key=Vector3.ZERO
		if test=="first gear": a.automatic=false
		if test=="reverse": a.automatic=false; a.shift(-1)
		if test=="brake":
			a.automatic=false
			c.v=62.
			a.gear=6
		for i in 5400:
			var input=Vector3(0,1,0)
			match test:
				"no steering": pass
				"race": input=Bench.test_input(g)
				"brake": input.y=-1.
				"stress":
					if i%24==0: key=Vector3(rng.randi_range(-1,1),1.,float(rng.randf()<.18))
					input=key
			g.tick(1./60,input)
			max_speed=maxf(max_speed,a.speed)
			assert(is_finite(a.height) and absf(a.height-road.point(c.d).y)<2.)
			if c.hit>0.: hit=true
			if test=="no steering" and hit or test=="race" and g.finished==13 or test in ["first gear","brake","reverse"] and i>=345: break
		print(test," gear ",a.gear," peak %.1f kph, distance %.1f speed %.1f hit "%[max_speed*3.6,c.d,a.speed],hit," finish ",g.finished," place ",c.place)
	quit()












