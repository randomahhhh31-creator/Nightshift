extends SceneTree
const Drive=preload("res://drive.gd")
# Keep the pad flat and translate its origin to follow the car, without rotating it.
class Pad:
	const LENGTH=100000.
	func frame(_d,_x=0.): return Transform3D.IDENTITY
	func cast(_d,_mount): return 0.
	func bend(_d): return 0.
func run(model,style,v=40.,direction=1.,hz=60):
	var sim=Drive.new(Pad.new(),model,0,1)
	var a=sim.chassis
	var c=sim.player
	c.v=v
	a.gear=3 if v<45 else 5
	var peak=0.
	var exit=0.
	var samples=[]
	for i in range(3*hz):
		var t=float(i)/hz
		var steer=direction if t>=.2 and t<.9 else 0.
		var gas=1.
		if t>=.55:
			if style=="tap" and t<.65: gas=-1.
			if style=="brake" and t<.98: gas=-1.
			if style=="short" and t<.65: gas=0.
			if style=="long" and t<.82: gas=0.
			if style=="feather" and t>1.: gas=.65
		if style=="tight" and t>=.9 and t<1.8: steer=direction
		if t>=1.8 and style!="coast":
			if direction*a.beta>.05: steer=-direction
		var slide=style in ["slide","tight","feather","coast"] and i==roundi(.55*hz)
		c.x=0.
		for j in 3: a.step(c,sim.road,1./(hz*3),Vector3(steer,gas,float(slide)))
		peak=maxf(peak,absf(rad_to_deg(a.beta)))
		if t>=1.8 and exit==0. and absf(a.beta)<.05 and a.breakaway<.05: exit=t-1.8
		if i in [int(hz*.89),int(hz*1.25),int(hz*1.79)]:
			samples.append(roundi(direction*rad_to_deg(a.beta)))
			if samples.size()==3: samples.append(roundi(direction*rad_to_deg(a.yaw-a.beta)))
	return [samples,roundi(peak),snappedf(exit,.01),roundi(a.speed)]
func _initialize():
	for m in 4:
		var grip=run(m,"grip")
		var tap=run(m,"tap")
		var braking=run(m,"brake")
		var short=run(m,"short")
		var deep=run(m,"long")
		var power=run(m,"slide")
		var tight=run(m,"tight")
		var feather=run(m,"feather")
		var coast=run(m,"coast")
		print(m," brake/hold ",tap[1],"/",braking[1]," lift angles ",short[0][1],"/",deep[0][1]," slide ",power," tight ",tight," coast ",coast[2])
		assert(grip[1]<9 and braking[1]<10 and tap[1]>braking[1]+3)
		assert(short[0][1]<deep[0][1] and feather[0][1]<power[0][1])
		assert(tight[0][3]>power[0][3]+8 and tight[0][1]>power[0][1]+6)
		assert(coast[2]>0. and coast[2]<1.)
		for speed in [22.,40.,60.,70.]:
			var left=run(m,"tight",speed,-1.)
			var right=run(m,"tight",speed)
			var low=run(m,"tight",speed,1.,30)
			var high=run(m,"tight",speed,1.,120)
			print(m," ",speed," ",right," ",left[1]," ",low[1]," ",high[1])
			assert(absf(left[1]-right[1])<2 and absf(low[1]-high[1])<5)
			assert(right[1]<=42 and right[2]>0. and right[2]<.62)
	print("LINE PASS")
	quit()
