extends "res://tests/p2p_rooms.gd"
# Afterburner heat, AI state words, decoys and missile messages between a host and two guests.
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
		games.append(g)
	var host=games[0]
	if not host.panel.visible: host.toggle() # Rooms are opened from the menu
	host.sams=false
	host.host_ai=true
	host.host_sams=false
	host.net.open(host,true,true)
	if not host.net.waiting: return bad("lobby")
	for g in games.slice(1): g.net.open(g,false,true,host.net.code)
	if not await until(func(): return games.all(func(g): return g.net.joined) and host.net.slots.size()==2,900): return bad("join")
	host.net.begin_match()
	if not await until(func(): return games.all(func(g): return not g.net.waiting and g.player.visible and not g.player.freeze),300): return bad("start")
	host.arena.tactics.skill=0 # Nobody shoots during the first checks
	for i in 60: await physics_frame
	var one=games[1]
	var two=games[2]
	var on_host=host.actors.filter(func(j): return j.callsign=="Pilot1")[0]
	var seen=two.actors.filter(func(j): return j.callsign=="Pilot1")[0]
	# Fuel and the cut-out agree while a guest burns its tank dry.
	var worst=0.
	var lit=0
	one.player.heat=.985 # Nearly dry
	on_host.heat=.985
	one.pilot.light(one,true)
	for i in 800:
		await physics_frame
		worst=maxf(worst,absf(one.player.heat-on_host.heat))
		if on_host.spool>1.1: lit+=1
		if on_host.cooked and one.player.cooked: break
	print("INFO heat own %.2f host %.2f worst gap %.3f lit %.1f s"%[one.player.heat,on_host.heat,worst,lit/60.])
	if not (on_host.cooked and one.player.cooked) or worst>.06: return bad("heat")
	for i in 60: await physics_frame
	# A guest that insists on full throttle gets nothing from an empty tank.
	one.pilot.light(one,true)
	for i in 90: await physics_frame
	if on_host.spool>1.05 or on_host.demand()>1.: return bad("burner on an empty tank %.2f"%on_host.spool)
	print("PASS an empty tank is the host's decision and both ends agree")
	# Decoys: used once on the host, shown once everywhere.
	var count=[0,0]
	var real=two.arena.spill
	var was=host.net.slots.values().filter(func(d): return d.jet==on_host)[0]
	one.action("flare")
	for i in 40: await physics_frame
	one.action("chaff")
	for i in 40: await physics_frame
	count=seen.get_meta("spent",[0,0])
	var truth=on_host.get_meta("spent",[0,0])
	if on_host.stores.decoys!=[9,9] or one.arena.decoys!=[9,9]: return bad("decoy count %s %s"%[on_host.stores.decoys,one.arena.decoys])
	if count[0]!=truth[0]&3 or count[1]!=truth[1]&3: return bad("decoys shown %s %s"%[count,truth])
	print("PASS decoys used once and shown to the other guest")
	# The other guest is told what its missile does, nobody else.
	for g in games: g.arena.notice=""
	var two_host=host.actors.filter(func(j): return j.callsign=="Pilot2")[0]
	on_host.position=two_host.position+Vector3(0,0,-1500)
	host.arena.launch(two_host,2,on_host,Vector3.FORWARD)
	var shot=host.arena.shots.back()
	host.arena.seekers.beat(shot,host.arena.seekers.DECOYED,on_host.position)
	for i in 30: await physics_frame
	if not one.arena.notice.contains("DECOYED") or not two.arena.notice.begins_with("YOUR MISSILE") or host.arena.notice.contains("DECOYED"): return bad("messages '%s' '%s' '%s'"%[one.arena.notice,two.arena.notice,host.arena.notice])
	print("PASS missile messages reach the shooter and the target only")
	host.arena.tactics.skill=3
	# AI state words follow the host.
	var bots=host.actors.filter(func(j): return j.get_meta("ai",false))
	if bots.is_empty(): return bad("no bots %s"%[host.actors.map(func(j): return [j.callsign,j.visible,j.has_meta("mind")])])
	var same=0
	var all=0
	var names={}
	var history={}
	for i in 780:
		await physics_frame
		for j in bots:
			var copy=two.actors.filter(func(x): return x.callsign==j.callsign)
			if copy.is_empty() or not j.visible or not copy[0].visible: continue
			var word=host.arena.tactics.label(j)
			names[word]=true
			var past=history.get(j,[])
			past.append(word)
			if past.size()>20: past.pop_front()
			history[j]=past
			all+=1
			if two.arena.tactics.label(copy[0]) in past: same+=1
	print("INFO AI states seen ",names.keys()," match %.1f%% of %d"%[100.*same/maxi(1,all),all])
	if all<450 or same<all*.97 or names.size()<3: return bad("AI states")
	print("PASS AI states match within a third of a second")
	print("COMBAT NET PASS")
	for g in games.slice(1): g.net.close()
	host.net.close()
	await create_timer(.2).timeout
	quit()
