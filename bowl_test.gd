extends SceneTree
const Drive=preload("res://drive.gd")
var r=preload("res://course.gd").new(4)
func _initialize():
	for model in [1,3]:
		for v in [39.,44.,49.]:
			var best=0.
			var schedule=[]
			for start in [212.,226.,240.,254.]:
				for hold in [5,10,15,20,25,30]:
					var g=Drive.new(r,model,0,1)
					var a=g.chassis
					g.player.d=start
					g.player.v=v
					a.gear=4
					for i in 330:
						var steer=1. if i<24 or i%30<hold else 0.
						g.tick(1./60.,Vector3(steer,1.,float(i==10)))
						if g.player.hit>0.: break
					if a.slide_best>best:
						best=a.slide_best
						schedule=[start,hold]
			assert(best>100.)
			print(model," ",v," ",best," ",schedule)
	print("BOWL PASS")
	quit()
