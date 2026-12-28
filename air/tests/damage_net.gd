extends "res://tests/p2p_rooms.gd"
# Component damage, airframe choice and gear between a host and two guests over real WebRTC.
func bad(what): return fail(what)
func run():
	Peer.allow_loopback=true
	for i in 3:
		var box=SubViewport.new()
		box.own_world_3d=true
		root.add_child(box)
		var g=preload("res://main.tscn").instantiate()
		g.net=Session.new()
		box.add_child(g)
		g.pilots.nick="Pilot"+str(i)
		g.airframe=i # Each pilot brings a different aircraft
		g.player.set_meta("frame",i)
		g.refit(g.player,i)
		games.append(g)
	var host=games[0]
	host.sams=false # Without an open menu the match starts at once with these rules
	host.net.open(host,true,true)
	host.host_ai=false
	host.host_sams=false
	for g in games.slice(1): g.net.open(g,false,true,host.net.code)
	if not await until(func(): return games.all(func(g): return g.net.joined) and host.net.slots.size()==2,900): return bad("join")
	host.net.begin_match()
	if not await until(func(): return games.all(func(g): return not g.net.waiting and g.player.visible and not g.player.freeze),300): return bad("start")
	for i in 90: await physics_frame
	# Same aircraft in every view.
	var kinds=func(g):
		var d={}
		for j in g.actors: d[j.callsign]=j.frame_id
		return d
	for g in games:
		var d=kinds.call(g)
		if d.get("Pilot1")!=1 or d.get("Pilot2")!=2: return bad("airframes %s"%d)
	print("PASS airframes ",kinds.call(games[2]))
	var one=games[1]
	var two=games[2]
	var on_host=host.actors.filter(func(j): return j.callsign=="Pilot1")[0]
	var seen=two.actors.filter(func(j): return j.callsign=="Pilot1")[0]
	# Nobody steers the other two jets. Move them clear so this one cannot fly into them.
	var far=900.
	for j in host.actors:
		if j!=on_host:
			j.position.x+=far
			far+=900.
	# A partly damaged jet must still be predicted well by its own pilot.
	host.arena.damage(on_host,60.,host.player,1)
	host.arena.damage(on_host,30.,host.player,6)
	for i in 60: await physics_frame
	for j in [one.player,seen]:
		for k in range(1,7):
			if absf(j.hull.part[k]-on_host.hull.part[k])>.034: return bad("part %d %s %s"%[k,j.hull.part,on_host.hull.part])
	one.net.errors.clear()
	for i in 240:
		one.pilot.heading=sin(i*.02)*.9
		await physics_frame
	print("INFO damaged own jet error p50/p95 ",pct(one.net.errors,.5)," ",pct(one.net.errors,.95)," wing ",on_host.hull.part[1])
	if pct(one.net.errors,.5)>.6 or pct(one.net.errors,.95)>4.: return bad("damaged prediction")
	print("PASS parts match on host, owner and onlooker")
	# Turbulence in cloud is computed on both sides. Weather follows the host.
	host.weather.sky=3
	host.pilots.sync_at=0
	for i in 40: await physics_frame
	if one.weather.sky!=3 or two.weather.sky!=3: return bad("weather %d %d"%[one.weather.sky,two.weather.sky])
	on_host.position.y=1150.
	for i in 60: await physics_frame
	one.net.errors.clear()
	var wet=0.
	for i in 240:
		one.pilot.heading=sin(i*.02)*.9
		one.pilot.tilt=clampf((1150.-one.player.position.y)*.001,-.1,.1)
		wet+=one.player.get_meta("damp",0.)/240.
		await physics_frame
	print("INFO in cloud %.2f own jet error p50/p95 "%wet,pct(one.net.errors,.5)," ",pct(one.net.errors,.95))
	if pct(one.net.errors,.5)>.6 or pct(one.net.errors,.95)>4.: return bad("cloud prediction")
	print("PASS weather and turbulence agree")
	# Gear is an input and shows everywhere.
	one.pilot.auto_gear=false
	one.player.gear=true
	for i in 100: await physics_frame
	if not on_host.gear or seen.gear_out<.9: return bad("gear %s %.2f"%[on_host.gear,seen.gear_out])
	print("PASS gear")
	if on_host.deaths!=0: return bad("the jet was lost before the wing test")
	# A guest shoots a wing off the other guest's jet. The shooter is told once.
	two.arena.marks.clear()
	host.arena.damage(on_host,130.,host.actors.filter(func(j): return j.callsign=="Pilot2")[0],2)
	for i in 45: await physics_frame
	if not (one.player.hull.lost(2) and seen.hull.lost(2) and on_host.hull.lost(2)): return bad("detach")
	if one.player.skin.node.WingR[0].visible or seen.skin.node.WingR[0].visible: return bad("detached model")
	if two.arena.marks.is_empty() and two.arena.notice!="RIGHT WING   /   GONE": return bad("hit confirmation")
	print("PASS detachment and hit confirmation, notice '",two.arena.notice,"'")
	# It goes down, the credit goes to the shooter, and the next jet is whole again.
	if not await until(func(): return on_host.deaths==1 and seen.deaths==1,700): return bad("doomed jet %s"%on_host.hp)
	if not await until(func(): return one.player.visible and one.player.hull.flags==0 and seen.visible and seen.hull.flags==0 and seen.skin.node.WingR[0].visible,600): return bad("whole again own %s %d seen %s %d wing %s host %s %d hp %.0f deaths %d alt %.0f v %s waiting %s"%[one.player.visible,one.player.hull.flags,seen.visible,seen.hull.flags,seen.skin.node.WingR[0].visible,on_host.visible,on_host.hull.flags,on_host.hp,on_host.deaths,on_host.position.y,on_host.speed,one.net.waiting])
	if two.player.kills!=1: return bad("credit %d"%two.player.kills)
	print("PASS respawn whole, credit to the shooter")
	# A new aircraft choice takes effect on the next respawn.
	two.choose_airframe(0)
	for i in 20: await physics_frame
	var two_host=host.actors.filter(func(j): return j.callsign=="Pilot2")[0]
	host.arena.damage(two_host,500.,null)
	if not await until(func(): return two_host.frame_id==0 and two.player.frame_id==0 and two.player.visible,600): return bad("change aircraft")
	print("PASS aircraft change on respawn")
	for g in games.slice(1): g.net.close()
	host.net.close()
	for g in games:
		for p in g.audio.get_children(): p.stop()
	await create_timer(.2).timeout
	quit()
