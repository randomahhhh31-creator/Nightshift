extends SceneTree
# Thrust vectoring: the stick points the nozzles while the control is held, the nose obeys far below
# flying speed, the limits at high speed, switching off, and that no other aircraft has it.
const Jet=preload("res://flight/jet.gd")
const Codec=preload("res://network/p2p_codec.gd")
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func make(id,v,x,throttle=1.3):
	var j=Jet.new()
	j.fit(id)
	j.position=Vector3(x,3000.,id*3000.)
	j.linear_velocity=Vector3.FORWARD*v
	j.throttle=throttle
	root.add_child(j)
	return j
func rate(j): return j.basis.transposed()*j.angular_velocity
func _initialize(): call_deferred("run")
func run():
	for id in Jet.FRAMES.size():
		var f=Jet.FRAMES[id]
		if f.vector_pitch<=0.:
			check(make(id,60.,0.).loose()==0.,f.title+" has fixed nozzles")
			continue
		print("== ",f.title)
		# Mouse aim at a target overhead: held, not held, switched off, held but fast.
		var set=[make(id,125.,0.),make(id,125.,900.),make(id,125.,1800.),make(id,260.,2700.)]
		var away=Vector3(0,.9,-.44).normalized()
		for i in 4:
			set[i].aim=away
			set[i].hold=i in [0,2,3]
		set[2].vectoring=Jet.FIXED
		# By hand at 55 m/s, slower than either can fly: pitch, roll, and pitch with the nozzles off.
		var hand=[]
		for i in 4:
			var j=make(id,55.,4000.+i*900.)
			j.instructor=false
			j.hold=i<2
			j.vectoring=Jet.FIXED if i>1 else Jet.COMPUTER
			j.manual=Vector3(1,0,0) if i%2==0 else Vector3(0,0,1)
			hand.append(j)
		var most=[0.,0.,0.,0.]
		var pointed=[9.,9.]
		var best=[0.,0.,0.,0.]
		var nozzle=[0.,0.]
		var g_worst=0.
		var sane=true
		for t in 200:
			await physics_frame
			for i in 4:
				var j=set[i]
				most[i]=maxf(most[i],rad_to_deg(j.aoa))
				sane=sane and j.transform.is_finite() and j.angular_velocity.length()<5.
				if i<2 and pointed[i]>8. and (-j.basis.z).dot(away)>.97: pointed[i]=t/60.
				if t<50: best[i]=maxf(best[i],rate(hand[i])[0 if i%2==0 else 2])
				if t<50 and i<2: nozzle[i]=maxf(nozzle[i],hand[i].nozzle[0 if i==0 else 2])
			if t>20: g_worst=maxf(g_worst,set[3].accel.length()/9.81)
		check(most[0]>45. and most[0]<f.post_stall+14.,"held: angle of attack %.0f"%most[0])
		check(most[2]<f.stall*1.2,"switched off: %.0f"%most[2])
		check(pointed[0]<1.6 and pointed[0]<pointed[1],"nose on the mark after %.2f s, not held %.2f s"%pointed)
		check(g_worst<14.,"at 260 m/s it waits for the speed to fall, %.1f g"%g_worst)
		check(nozzle[0]>.95 and nozzle[1]>.9,"stick points the nozzles, pitch %.2f, roll %.2f"%nozzle)
		check(best[0]>.7 and best[0]>best[2]*1.6,"55 m/s: pitch %.0f deg/s by hand, %.0f with fixed nozzles"%[rad_to_deg(best[0]),rad_to_deg(best[2])])
		check(best[1]>best[3]*1.1,"55 m/s: roll %.0f deg/s by hand, %.0f with fixed nozzles"%[rad_to_deg(best[1]),rad_to_deg(best[3])])
		# Nothing held and nearly stopped: the nose still goes where the mouse points.
		var slow=make(id,45.,8000.,1.)
		slow.aim=Vector3(.5,.55,-.67).normalized()
		var on=9.
		for t in 300:
			await physics_frame
			if on>8. and (-slow.basis.z).angle_to(slow.aim)<.16: on=t/60.
			sane=sane and slow.transform.is_finite()
		check(on<4.,"45 m/s hands off: nose on a mark 48 degrees away after %.1f s"%on)
		set[0].hold=false
		set[0].aim=Vector3(0,-.35,-1).normalized()
		var back=9.
		for t in 420:
			await physics_frame
			if back>8. and absf(set[0].aoa)<deg_to_rad(f.stall) and set[0].speed>60.: back=t/60.
			sane=sane and set[0].transform.is_finite()
		check(back<5. and set[0].speed>90. and not set[0].stalled,"recovers in %.1f s, %.0f m/s after 7 s"%[back,set[0].speed])
		check(sane,"no wild spinning")
		for j in set+hand+[slow]: j.queue_free()
	# The network carries it.
	var a=make(5,150.,0.)
	a.hold=true
	a.stores.gun_mode=2
	a.nozzle=Vector3(-.6,.4,.1)
	var list=[{"tick":7,"aim":Vector3.FORWARD,"manual":Vector3.ZERO,"throttle":1.,"weapon":1,"target":2,"fire":true,"flare":false,"chaff":false,"limiter":true,"gear":false,"brake":false,"vector":a.switches()}]
	var got=Codec.unpack_inputs(Codec.pack_inputs(list,[0,0,0,0,0,0])).list[0]
	var b=make(5,150.,900.)
	b.take_switches(got.vector)
	check(b.vectoring==Jet.COMPUTER and b.hold and b.stores.gun_mode==2 and got.target==2 and got.tick==7,"input packet")
	b.take_switches(255)
	check(b.vectoring==1 and b.stores.gun_mode<=2,"odd input stays in range")
	var bytes=PackedByteArray()
	bytes.resize(Codec.JET)
	Codec.put_jet(bytes,0,a,0.)
	var v=Codec.get_jet(bytes,0)
	check(Codec.read_nozzles(int(v[21])>>8).distance_to(Vector3(-.6,.4,0))<.12,"snapshot shows the nozzles")
	bytes.resize(Codec.OWN)
	Codec.put_own(bytes,0,a)
	check(Codec.get_own(bytes,0)[9].distance_to(a.nozzle)<.02,"own state keeps them")
	print("VECTORING ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
