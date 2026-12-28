extends SceneTree
# Lift, drag, acceleration, control response, stall and turning for every airframe.
const Jet=preload("res://flight/jet.gd")
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func make(id,v,alt=2200.,throttle=1.):
	var j=Jet.new()
	j.fit(id)
	j.position=Vector3(id*3000.,alt,0)
	j.linear_velocity=Vector3.FORWARD*v
	j.throttle=throttle
	root.add_child(j)
	return j
func steps(n):
	for i in n: await physics_frame
func _initialize(): call_deferred("run")
func run():
	for id in Jet.FRAMES.size():
		var f=Jet.FRAMES[id]
		print("== ",f.title)
		# Lift curve: linear, then a peak, then less lift and far more drag.
		var j=make(id,200.)
		var limit=deg_to_rad(f.stall)
		var a=j.lift_curve(.05,limit).x
		var b=j.lift_curve(.10,limit).x
		check(absf((b-a)/.05-f.lift)<.01,"lift slope %.2f per rad"%((b-a)/.05))
		var peak=0.
		var at=0.
		for i in 90:
			var c=j.lift_curve(deg_to_rad(i),limit).x
			if c>peak:
				peak=c
				at=i
		check(at>=f.stall*.7 and at<=f.stall*1.25 and j.lift_curve(deg_to_rad(80.),limit).x<peak*.4,"peak lift %.2f at %.0f deg"%[peak,at])
		# Level flight balances weight. Drag grows with speed squared once lift is small.
		j.throttle=.8
		await steps(240)
		var need=j.lift/(j.mass*9.81)
		check(absf(need-1.)<.12 and absf(j.linear_velocity.y)<9.,"level at 1 g, lift/weight %.3f aoa %.1f"%[need,rad_to_deg(j.aoa)])
		j.queue_free()
		# Acceleration, dry against afterburner.
		var dry=make(id,150.,2200.,1.)
		var wet=make(id,150.,2200.,1.3)
		wet.position.z=-900.
		await steps(480)
		check(dry.speed>165. and wet.speed>dry.speed+12.,"8 s from 150 m/s: dry %.0f, boost %.0f"%[dry.speed,wet.speed])
		dry.queue_free()
		wet.queue_free()
		# Roll response at three speeds: weaker when slow, capped when fast.
		var rolls=[]
		for v in [65.,120.,220.]:
			var r=make(id,v)
			r.instructor=false
			r.manual=Vector3(0,0,-1)
			var fastest=0.
			var reached=0
			for i in 60:
				await physics_frame
				var w=-(r.basis.transposed()*r.angular_velocity).z
				if w>.63*f.roll_rate and not reached: reached=i+1
				fastest=maxf(fastest,w)
			rolls.append(fastest)
			if v==220.: check(reached>0 and reached<=24,"roll reaches 63 percent of full rate in %.2f s"%(reached/60.))
			r.queue_free()
		check(rolls[0]<rolls[1] and rolls[1]<=rolls[2]*1.05 and rolls[2]>f.roll_rate*.85,"roll rate deg/s %.0f %.0f %.0f"%[rad_to_deg(rolls[0]),rad_to_deg(rolls[1]),rad_to_deg(rolls[2])])
		# Stall with the limiter off, then recover hands off. The limiter prevents the same stall.
		var s=make(id,115.,3500.,.4)
		var safe=make(id,115.,3500.,.4)
		safe.position.z=-900.
		var stalled=false
		var guarded=true
		var worst=0.
		for i in 240:
			for k in [s,safe]:
				k.instructor=false
				k.manual=Vector3(1,0,0)
			s.limiter=false
			await physics_frame
			stalled=stalled or s.stalled
			if safe.speed>45.:
				guarded=guarded and not safe.stalled
				worst=maxf(worst,rad_to_deg(absf(safe.aoa)))
		check(stalled and guarded,"full back stick stalls without the limiter %s and not with it %s"%[stalled,worst])
		s.manual=Vector3.ZERO
		s.instructor=true
		s.throttle=1.3
		s.aim=Vector3(s.linear_velocity.x,0,s.linear_velocity.z).normalized() if Vector2(s.linear_velocity.x,s.linear_velocity.z).length()>5. else Vector3.FORWARD
		var clear=-1
		for i in 720:
			await physics_frame
			if clear<0 and not s.stalled and s.speed>110. and absf(s.aoa)<.2 and s.linear_velocity.y>-12.: clear=i
		check(clear>0 and s.position.y>1200.,"recovers in %.1f s, height %.0f m"%[clear/60.,s.position.y])
		s.queue_free()
		safe.queue_free()
		# Turning: best sustained and instantaneous rates, and the speed a hard turn costs.
		var turner=make(id,260.,1500.,1.3)
		var best=0.
		for i in 420:
			var nose=-turner.basis.z
			turner.aim=(Vector3(nose.x,0,nose.z).normalized().rotated(Vector3.UP,-1.2)+Vector3.UP*clampf((1500.-turner.position.y)*.002-turner.linear_velocity.y*.01,-.3,.3)).normalized()
			await physics_frame
			best=maxf(best,turner.turn_rate)
		var lost=260.-turner.speed
		await steps(1)
		var last=0.
		for i in 1500:
			var nose=-turner.basis.z
			turner.aim=(Vector3(nose.x,0,nose.z).normalized().rotated(Vector3.UP,-1.2)+Vector3.UP*clampf((1500.-turner.position.y)*.002-turner.linear_velocity.y*.01,-.3,.3)).normalized()
			await physics_frame
			if i>=1200: last+=turner.turn_rate/300.
		print("INFO turn: best in the first 7 s %.1f deg/s, sustained %.1f deg/s at %.0f m/s, first 7 s cost %.0f m/s, height %.0f"%[best,last,turner.speed,lost,turner.position.y])
		check(260.-turner.speed>45. and turner.speed>85. and turner.position.y>900.,"hard turn trades speed")
		turner.queue_free()
		await physics_frame
	quit(0 if ok else 1)
