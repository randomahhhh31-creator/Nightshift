extends SceneTree
const Drive=preload("res://drive.gd")
var road=preload("res://course.gd").new()
# Test driver only. Never loaded by main.tscn.
static func test_input(g,pace=0.):
	if pace==0.: pace=[1.02,.96,1.06,1.26][g.player.model]
	var a=g.chassis
	var c=g.player
	var r=g.road
	var v=a.speed
	var limit=90.
	for i in 23:
		var d=5.+i*8.
		var k=absf(r.bend(c.d+d))
		var safe=sqrt(24.*pace/maxf(.0001,k-.00225))
		limit=minf(limit,sqrt(safe*safe+2.*19.*maxf(0.,d-12.)))
	var k=r.bend(c.d+v*.19)
	var target=k*v-.069*c.x-2.4*a.yaw-.04*c.lateral
	var steer=(target*2.*a.axle/maxf(v,6.)+(target-a.rate)*.115+k*v*v*.0007)/a.steering_range(v)
	steer=signf(steer)*(sqrt(.49+1.2*absf(steer))-.70)/.60
	return Vector3(clampf(steer,-1.,1.),clampf((limit-v)*.48,-.72,1.),0.)

func _initialize():
	for model in [3,0,1,2]:
		var g=Drive.new(road,model,0,1)
		var hits=0
		for i in 5400:
			var a=g.chassis
			var c=g.player
			g.tick(1./60,test_input(g))
			if c.hit>.27: hits+=1
			if model==3 and i%600==0: print("%5.0fm %3.0fkph g%d %4.0frpm offset %.2f slip %.2f yaw %.2f roll %.2f load %s"%[c.d,a.speed*3.6,a.gear,a.rpm,c.x,a.beta,a.yaw,a.roll,a.load.map(func(x):return int(x))])
			if c.place or absf(a.yaw)>1.: break
		print(model," time ",g.player.finish," hits ",hits," distance ",g.player.d)
	quit()












