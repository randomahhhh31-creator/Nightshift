extends SceneTree
# Component damage: handling, detachment, fire, fuel, credit, bounded debris and wire format.
const Hull=preload("res://flight/hull.gd")
const Wreck=preload("res://combat/wreck.gd")
const Codec=preload("res://network/p2p_codec.gd")
var ok=true
var g
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func steps(n):
	for i in n: await physics_frame
func fresh():
	g.arena.revive(g.player)
	g.player.position=Vector3(0,2600,4000)
	g.player.reset_physics_interpolation()
func _initialize(): call_deferred("run")
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.solo(true)
	var j=g.player
	var a=g.arena
	fresh()
	await steps(90)
	# Uneven wings roll the aircraft. The flight computer hides a small loss and not a large one.
	j.hull.part[1]=.35
	await steps(120)
	check(absf(j.surfaces.z)>.02 and absf(atan2(j.basis.x.y,j.basis.y.y))<.12,"light wing damage is trimmed, aileron %.2f"%j.surfaces.z)
	a.damage(j,400.,g.actors[1],Hull.LEFT_WING)
	check(j.hull.lost(1) and j.visible and j.hp<100. and j.hp>0. or j.hp<=0.,"left wing gone, hull %.0f"%j.hp)
	fresh()
	await steps(2)
	j.hull.hit(Hull.LEFT_WING,90.)
	var spun=0.
	for i in 120:
		await physics_frame
		spun=maxf(spun,absf((j.basis.transposed()*j.angular_velocity).z))
	check(j.hull.lost(Hull.LEFT_WING) and spun>1.2,"missing wing overpowers the ailerons, roll %.1f rad/s"%spun)
	check(j.visible,"still in the air two seconds later")
	check(not j.skin.node.WingL[0].visible and j.skin.node.WingR[0].visible,"wing removed from the model")
	var pieces=a.get_children().filter(func(n): return n is Wreck)
	check(pieces.any(func(w): return w.debris.size()==1),"one loose wing, %d wrecks"%pieces.size())
	# Dead tail: slower pitch. Dead engine: slows down. Same jet, same entry.
	var pitch=[]
	for hurt in [false,true]:
		fresh()
		if hurt:
			j.hull.part[3]=.2
			j.hull.part[4]=.2
			j.linear_velocity=Vector3.FORWARD*120.
		else: j.linear_velocity=Vector3.FORWARD*120.
		await steps(5)
		var before=(j.basis.transposed()*j.angular_velocity).x
		j.instructor=false
		g.set_physics_process(false)
		j.manual=Vector3(1,0,0)
		await steps(9)
		pitch.append((j.basis.transposed()*j.angular_velocity).x-before)
		j.manual=Vector3.ZERO
		j.instructor=true
		g.set_physics_process(true)
	check(pitch[1]<pitch[0]*.8,"damaged tail pitches slower %.2f against %.2f"%[pitch[1],pitch[0]])
	fresh()
	j.hull.part[Hull.ENGINE]=0.
	var other=g.actors[1]
	await steps(300)
	check(j.thrust==0. and j.speed<205. and j.position.y<2605.,"dead engine glides at %.0f m/s"%j.speed)
	# Fire burns the hull. Speed puts it out.
	fresh()
	j.hull.hit(Hull.FUEL,45.)
	check(j.hull.fire() and j.hull.leaking(),"fuel hit starts leak and fire")
	var hp=j.hp
	await steps(120)
	check(j.hp<hp-4. and j.hull.fuel<.99,"fire and leak progress")
	j.hull.burn=.5
	g.set_physics_process(false)
	for i in 120:
		j.speed=280.
		a.condition(j,1./60.)
	g.set_physics_process(true)
	check(not j.hull.fire(),"high speed blows the fire out")
	# Credit for a crash after damage.
	fresh()
	var foe=g.actors[1]
	foe.kills=0
	a.damage(j,10.,foe,Hull.FUSELAGE)
	j.position.y=g.terrain.ground(j.position.x,j.position.z)-5.
	await steps(3)
	check(not j.visible and foe.kills==1,"attacker credited for the crash")
	# Debris stays bounded.
	for i in 14:
		fresh()
		a.breakup(j,j.position,j.linear_velocity)
	check(Wreck.alive<=Wreck.LIMIT,"debris %d of %d"%[Wreck.alive,Wreck.LIMIT])
	# Parts cross the wire and fly the same.
	var h=Hull.new()
	for i in range(1,7): h.part[i]=[.0,.93,.01,.5,.33,.72,1.][i]
	h.flags=Hull.LEAK|4
	h.fuel=.4
	var copy=Hull.new()
	copy.unpack(h.pack(),0)
	var same=copy.flags==h.flags
	for i in range(1,7): same=same and is_equal_approx(copy.level(i),h.level(i))
	check(same,"packed parts match %s %s"%[copy.part,h.part])
	fresh()
	j.hull.part[2]=.4
	j.gear=true
	var b=PackedByteArray()
	b.resize(Codec.JET)
	Codec.put_jet(b,0,j,0.)
	var v=Codec.get_jet(b,0)
	check(v.size()==g.net.STRIDE and int(v[17])==1+(j.frame_id<<3) and v.slice(17,21)==g.net.wire(j).slice(0,4),"LAN and direct formats agree")
	# The pilot who breaks a jet keeps the kill, also when a ground launcher or a crash finishes it.
	for last in [a.sites[0],null]:
		fresh()
		var hunter=g.actors[1]
		var before=hunter.kills
		a.damage(j,130.,hunter,Hull.RIGHT_WING)
		a.damage(j,500.,last)
		check(not j.visible and hunter.kills==before+1,"credit stays with the attacker, finished by %s"%("a launcher" if last else "a crash"))
	quit(0 if ok else 1)
