extends SceneTree
# Every aircraft: valid stations and kits, weapons that hang where they are fired from, bays, lost
# wings, the network format, and custom battles.
var ok=true
var g
var a
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func ticks(n): for i in n: await physics_frame
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.solo(true)
	a=g.arena
	var p=g.player
	var Stores=g.Jet.Stores
	var bad=[]
	for id in g.Jet.FRAMES.size():
		var f=g.Jet.FRAMES[id]
		if f.stations.size()>16 or f.boxes.size()!=8 or not (f.gun or f.cannon) or (f.gun!=null)!=(f.gun_at.size()>0 and f.gun_rounds>0) or (f.cannon!=null)!=(f.cannon_at.size()>0 and f.cannon_rounds>0) or f.wheels.size()!=3: bad.append(f.title)
		for heat in 16:
			for mix in 8:
				var k=Stores.clean(f,Stores.pack(mix,heat,15-heat,heat))
				var rack=Stores.fill(f,k)
				for i in rack.size():
					if rack[i] and (not f.stations[i].takes(a.Arsenal.slot(rack[i])) or not rack[i] in f.weapons): bad.append([f.title,mix,heat,i])
		for bar in f.ratings():
			if bar[1]<-.2 or bar[1]>1.35: print("INFO bar ",f.title,bar)
	check(bad.is_empty(),"stations and kits are valid for all %d aircraft %s"%[g.Jet.FRAMES.size(),bad.slice(0,4)])
	# Fire every kind from every aircraft
	var far=0.
	var slow=0
	var hidden=[]
	for id in g.Jet.FRAMES.size():
		g.choose_airframe(id,0)
		await ticks(3)
		for slot in [1,2,3]:
			var had=p.stores.count(slot)
			if not had: continue
			var station=p.stores.next(slot)
			var node=p.skin.pods[station][1]
			var bay=p.frame.stations[station].mount==3
			await process_frame
			if not bay and not node.visible: hidden.append([p.frame.title,"missing",station])
			var n=a.shot_count
			a.shoot(p,slot,null,-p.basis.z)
			var waited=0
			while a.shot_count==n and waited<60:
				await physics_frame
				waited+=1
			slow=maxi(slow,waited)
			var s=a.shots.back()
			var gap=(p.basis.inverse()*(s.node.position-p.position)-p.frame.stations[station].at).length() if not bay else 0.
			far=maxf(far,gap)
			await process_frame
			await process_frame
			if node.visible or p.stores.count(slot)!=had-1: hidden.append([p.frame.title,"still there",station])
			if s.w!=p.stores.rack[station]: hidden.append([p.frame.title,"other weapon"])
	check(hidden.is_empty(),"mounted weapons match what is left %s"%[hidden.slice(0,4)])
	check(far<.3 and slow<24,"they leave from their own station, off by %.2f m, bays open in %.2f s"%[far,slow/60.])
	# A lost wing
	g.choose_airframe(0,0)
	await ticks(2)
	var left=range(p.stores.rack.size()).filter(func(i): return p.frame.stations[i].at.x<0. and p.stores.rack[i])
	p.hull.flags|=2
	await ticks(3)
	await process_frame
	check(left.size()>1 and left.all(func(i): return not p.stores.has(i) and not p.skin.pods[i][1].visible),"a lost wing takes its %d weapons"%left.size())
	g.arena.revive(p)
	check(p.stores.full(),"a new aircraft is full again")
	# Reload
	p.stores.empty(1)
	var none=p.stores.count(1)
	for i in 60*30: p.stores.tick(1./60.)
	check(none==0 and p.stores.count(1)>=1,"stations reload in flight")
	# Network format for the last aircraft in the list
	var Codec=preload("res://network/p2p_codec.gd")
	g.choose_airframe(g.Jet.FRAMES.size()-1,Stores.pack(0,0,0,3))
	p.stores.take(p.stores.next(3))
	var b=PackedByteArray()
	b.resize(Codec.JET)
	Codec.put_jet(b,0,p,0.)
	var v=Codec.get_jet(b,0)
	check(v.size()==g.net.STRIDE and int(v[17])>>3==p.frame_id and int(v[24])==p.stores.kit and int(v[25])==p.stores.loaded,"aircraft, kit and stations survive the network format")
	check(17+Array(g.net.wire(p)).size()==g.net.STRIDE,"LAN and online carry the same fields")
	# Custom battles
	var plan=g.plan
	for i in plan.PRESETS.size():
		plan.preset(i)
		plan.begin(g)
		await ticks(20)
		var live=g.actors.filter(func(j): return j.visible)
		if live.size()!=1+plan.foes+plan.allies: check(false,"%s has %d aircraft"%[plan.PRESETS[i][0],live.size()])
		if plan.rule==1 and live.any(func(j): return j.stores.count(1)+j.stores.count(2)>0): check(false,"cannon only")
	plan.preset(9)
	plan.respawn=false
	plan.begin(g)
	await ticks(60*20)
	check(g.actors.filter(func(j): return j.team==1).size()==5 and g.actors.all(func(j): return not is_instance_valid(j.get_meta("mind").foe) or j.get_meta("mind").foe.team!=j.team),"allies never pick each other")
	g.swap(1,false)
	check(p.visible and g.battle and p.team==1,"changing aircraft keeps the battle")
	for j in g.actors:
		if j.team==2 and j.visible: a.damage(j,500.,null)
	await ticks(3)
	check(a.ended and g.battle.won==1,"without respawns the last side wins")
	g.solo(false)
	await ticks(5)
	check(g.actors.size()==2 and not g.battle and g.actors.all(func(j): return j.team==-1) and g.duration==300.,"normal solo afterwards")
	print("ARSENAL ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
