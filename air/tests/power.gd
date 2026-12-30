extends SceneTree
# Thrust to weight of the real aircraft each one is modelled on, at combat weight, and what the throttle gives.
const Jet=preload("res://flight/jet.gd")
# Without and with afterburner, or military and emergency power in watts per kilogram for propellers.
const REAL={"RAVEN":[.70,1.18],"WARDEN":[.76,1.24],"GNAT":[.54,.69],"SPECTRE":[.95,1.26],"SHRIKE":[.69,1.06],"BOREAL":[.73,1.17],"LONGBOW":[.74,1.20],"ORCA":[.51,.88],"FALCHION":[.74,1.20],"MULE":[.58,.88],"DART":[.55,.95],"SABLE":[.44,.57],"BRONCO":[263,305],"KESTREL":[344,401],"WASP":[317,420],"CICADA":[290,338]}
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func make(id,v,alt,throttle,x):
	var j=Jet.new()
	j.fit(id)
	j.position=Vector3(id*4000.+x,alt,0)
	j.linear_velocity=Vector3.FORWARD*v
	j.throttle=throttle
	root.add_child(j)
	return j
func run():
	var all=[]
	for id in Jet.FRAMES.size():
		var f=Jet.FRAMES[id]
		var real=REAL[f.title]
		var has=f.thrust_to_weight() if not f.propeller else Vector2(1.,1.+.3*f.afterburner)*f.power/f.mass
		check(absf(has.x/real[0]-1.)<.03 and absf(has.y/real[1]-1.)<.03,"%s %.2f / %.2f, real %.2f / %.2f"%[f.title,has.x,has.y,real[0],real[1]])
		var alt=1000. if f.propeller else 9000.
		for k in 4: all.append([id,make(id,200. if not f.propeller else 120.,alt,[.75,1.,1.3,1.][k],k*700.),alt,k])
		if f.dash>0.: all.append([id,make(id,440.,9000.,0.,2800.),9000.,4])
	var slowed={}
	for i in 60*100:
		for s in all:
			s[1].heat=0.
			s[1].aim=(Vector3.FORWARD+Vector3.UP*clampf((s[2]-s[1].position.y)*.0006-s[1].linear_velocity.y*.004,-.2,.2)).normalized()
		await physics_frame
		if i==60*12:
			for s in all: if s[3]==4: slowed[s[0]]=s[1].speed
	for id in Jet.FRAMES.size():
		var f=Jet.FRAMES[id]
		var v=all.filter(func(s): return s[0]==id).map(func(s): return s[1].speed*3.6)
		check(v[0]<v[1]-12. and v[1]<v[2]-15.,"%s at %d m: 75%% %.0f, 100%% %.0f, burner %.0f km/h"%[f.title,1000 if f.propeller else 9000,v[0],v[1],v[2]])
		if slowed.has(id): check(slowed[id]<405.,"  engine idle at Mach 1.45: down to %.0f km/h in 12 s"%(slowed[id]*3.6))
	print("POWER ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
