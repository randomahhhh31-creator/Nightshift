extends SceneTree
func _initialize():
	var road=preload("res://course.gd").new()
	var laps=[]
	for gap in [-400.,400.]:
		var g=preload("res://drive.gd").new(road,3,3,1,42)
		# Hold the test car a fixed distance from the same rival, outside traffic range.
		for frame in 7500:
			g.player.d=g.cars[1].d+gap
			g.player.place=0
			for car in g.cars:
				if car.id and not car.place:
					g.slipstream(car,1./60)
					g.advance(car,1./60,Vector3.ZERO)
			g.clock+=1./60
			if g.cars[1].place: break
		laps.append(g.cars[1].finish)
	print("Rival lap, player behind / ahead ",laps)
	assert(laps[0]>0. and laps[0]==laps[1])
	quit()
