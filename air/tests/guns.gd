extends SceneTree
# Machine guns and cannon: what each aircraft fires in each mode, rhythm, ammunition, damage and range,
# bursting shells, and the same choice on the wire.
const Codec=preload("res://network/p2p_codec.gd")
var ok=true
var g
var a
var p
var t
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func fire(seconds):
	for s in a.shots: s.node.queue_free()
	a.shots.clear()
	p.stores.refill()
	var out=[0,0]
	for i in int(seconds*60.):
		var before=a.shots.size()
		a.handle("fire")
		for s in a.shots.slice(before): out[s.station]+=1
		p.stores.doors(1./60.)
	return out
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.set_physics_process(false)
	a=g.arena
	p=g.player
	t=g.actors[1]
	for j in g.actors: j.freeze=true
	a.weapon=0
	var two=[]
	for id in g.Jet.FRAMES.size():
		g.refit(p,id)
		p.position=Vector3(0,3000,0)
		var kit=p.stores
		var f=p.frame
		kit.gun_mode=0
		var both=fire(2.)
		var line="%-9s"%f.title
		for i in 2:
			if not kit.gun(i): continue
			var gun=kit.gun(i)
			var want=2./kit.gun_pause(i)
			if absf(both[i]-minf(want,kit.magazine(i)))>2.: check(false,"%s %s fired %d of %.0f"%[f.title,gun.title,both[i],want])
			line+="  %s: %.0f a second, %.0f damage a second, %d s of fire"%[gun.title,both[i]*.5,both[i]*.5*gun.damage,kit.magazine(i)*kit.gun_pause(i)]
		print(line)
		if f.gun and f.cannon:
			two.append(f.title)
			kit.gun_mode=1
			var light=fire(1.)
			kit.gun_mode=2
			var heavy=fire(1.)
			if light[0]<1 or light[1]!=0 or heavy[0]!=0 or heavy[1]<1 or both.has(0): check(false,f.title+" selects its guns")
			kit.gun_mode=0
	check(two.size()>=4,"both kinds on board: %s"%[two])
	# With both kinds firing, each goes round all of its own barrels, whatever the other or anyone else does.
	for id in g.Jet.FRAMES.size():
		g.refit(p,id)
		p.basis=Basis.IDENTITY
		for s in a.shots: s.node.queue_free()
		a.shots.clear()
		p.stores.refill()
		p.stores.gun_mode=0
		var used=[{},{}]
		for i in 90:
			var n=a.shots.size()
			a.handle("fire")
			for s in a.shots.slice(n): used[s.station][(s.node.position-p.position).snapped(Vector3.ONE*.01)]=true
			p.stores.doors(1./60.)
			t.stores.doors(1./60.)
			a.shoot(t,0,p,Vector3.BACK)
		for i in 2:
			if p.stores.gun(i) and used[i].size()!=p.stores.barrels(i).size(): check(false,"%s fires from %d of %d barrels"%[p.frame.title,used[i].size(),p.stores.barrels(i).size()])
		if used[0].keys().any(func(at): return used[1].has(at)): check(false,p.frame.title+" has two guns in one place")
	g.refit(p,g.Jet.NAMES.find("kestrel"))
	var arms=[p.frame.gun,p.frame.cannon]
	check(a.streak_mesh(arms[0])!=a.streak_mesh(arms[1]) and arms[0].tracer!=arms[1].tracer and absf(p.frame.gun_at[0].x-p.frame.cannon_at[0].x)>1.,"KESTREL: machine guns and cannon look different and sit apart")
	# The key goes round and always lands on the guns.
	g.refit(p,13)
	a.weapon=1
	var seen=[]
	for i in 3:
		a.handle("guns")
		seen.append(p.stores.gun_name())
	check(a.weapon==0 and seen.size()==3 and seen[0]!=seen[1] and seen[1]!=seen[2] and seen[2].contains("+"),"one key: %s"%[seen])
	# Bullets lose force on the way, a cannon shell does not, and nothing flies for ever.
	var hurt={}
	for id in [12,8]:
		g.refit(p,id)
		for far in [200.,1300.]:
			for s in a.shots: s.node.queue_free()
			a.shots.clear()
			a.revive(t)
			t.freeze=true
			p.position=Vector3(0,3000,0)
			p.linear_velocity=Vector3.ZERO
			t.position=Vector3(0,3000,-far)
			t.linear_velocity=Vector3.ZERO
			t.accel=Vector3.ZERO
			a.launch(p,0,t,p.position.direction_to(a.Shot.aim_point(p,t)))
			var s=a.shots[-1]
			s.node.position=p.position
			while s in a.shots: a.step_shot(s,1./60.)
			hurt["%s %d"%[p.frame.title,far]]=100.-t.hp
	print("INFO damage ",hurt)
	check(hurt["BRONCO 1300"]<hurt["BRONCO 200"]*.75 and hurt["FALCHION 1300"]>hurt["FALCHION 200"]*.9 and hurt["FALCHION 200"]>hurt["BRONCO 200"]*2.,"bullets fade, cannon hits hard at any range")
	for name in ["mg_light","mg_heavy","cannon_20","cannon_30_short","cannon_23","cannon_37","rotary_20","rotary_25","cannon_30"]:
		var gun=load("res://combat/guns/%s.tres"%name)
		if gun.muzzle_speed*gun.life<gun.reach*1.4 or gun.muzzle_speed*gun.life>2400.: check(false,"%s flies %.0f m"%[gun.title,gun.muzzle_speed*gun.life])
	# Shots tell the guest which gun they came from.
	g.refit(p,2)
	a.launch(p,0,t,Vector3.FORWARD,0,0)
	a.launch(p,0,t,Vector3.FORWARD,0,1)
	var bytes=PackedByteArray()
	bytes.resize(Codec.SHOT*2)
	var kinds=[]
	for i in 2:
		Codec.put_shot(bytes,i*Codec.SHOT,a.shots[-2+i],0,false)
		var s=Codec.get_shot(bytes,i*Codec.SHOT)
		var copy=g.net.track.bind(s,s[3])
		g.net.g=g
		kinds.append(copy.call().gun.title)
	check(kinds==["23 MM","37 MM"],"a guest draws the right shells %s"%[kinds])
	print("GUNS ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
