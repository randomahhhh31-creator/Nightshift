extends SceneTree
# Several pilots share one room over real WebRTC connections on this computer, in one process.
# Args: guests=3
const Peer=preload("res://p2p/peer.gd")
class Room extends "res://network/air_room.gd":
	func make_signal(): return Wire.new()
class Wire:
	static var all=[]
	static var sent=0
	var user=""
	var password=""
	var online=false
	var ever_online=false
	var failures=0
	var inbound=[]
	var a=""
	var b=""
	func open(_url,i,o):
		a=i
		b=o
		online=true
		ever_online=true
		all.append(self)
	func publish(_key,payload):
		sent+=1
		for w in all:
			if w.a==b: w.inbound.append(payload)
	func poll(_dt): pass
	func close():
		online=false
		all.erase(self)
class Session extends "res://network/p2p_session.gd":
	var errors=[]
	func create_room(): return Room.new()
	func correct(j,p,u):
		super.correct(j,p,u)
		errors.append(own_error)
	func close(): room.close()
var games=[]
func _initialize(): call_deferred("run")
func fail(what):
	print("AIR P2P FAILED ",what," ",games.map(func(g): return [g.net.status,g.net.joined,g.net.waiting,g.actors.size()]))
	quit(1)
func until(test,ticks):
	for i in ticks:
		await physics_frame
		if test.call(): return true
	return false
func pct(list,q):
	var s=list.duplicate()
	s.sort()
	return snappedf(s[clampi(ceili(s.size()*q)-1,0,s.size()-1)],.001) if s else -1.
func run():
	Peer.allow_loopback=true
	var guests=3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("guests="): guests=int(a.trim_prefix("guests="))
	for i in guests+1:
		var box=SubViewport.new()
		box.own_world_3d=true
		root.add_child(box)
		var g=preload("res://main.tscn").instantiate()
		g.net=Session.new()
		box.add_child(g)
		g.pilots.nick="Pilot"+str(i)
		g.player.callsign=g.pilots.nick
		games.append(g)
	var host=games[0]
	host.toggle() if not host.panel.visible else null
	host.sams=false # Without an open menu the match starts at once with these rules
	host.net.open(host,true,true)
	host.host_ai=false
	host.host_sams=false
	for g in games.slice(1): g.net.open(g,false,true,host.net.code)
	if not host.net.waiting: return fail("lobby")
	if not await until(func(): return games.all(func(g): return g.net.joined) and host.net.slots.size()==guests,900): return fail("join")
	host.net.begin_match()
	if not await until(func(): return games.all(func(g): return not g.net.waiting and g.player.visible and not g.player.freeze),300): return fail("start")
	var setup=Wire.sent
	for g in games.slice(1): g.pilots.post("hi from "+g.pilots.nick)
	for i in 60: await physics_frame
	for g in games: g.net.errors.clear()
	# Everyone flies a changing course for five seconds.
	var other=[]
	for i in 300:
		for k in games.size():
			var g=games[k]
			g.pilot.heading=sin(i*.013+k)*.8
			g.pilot.tilt=.12*sin(i*.021+k)
		await physics_frame
		if i%10==0:
			var a=games[1]
			for j in range(1,a.actors.size()):
				if a.actors[j].visible and a.actors[j]!=a.player: other.append(a.net.motions[a.actors[j]].off.length() if a.net.motions.has(a.actors[j]) else 0.)
	for g in games.slice(1):
		if g.net.errors.size()<120: return fail("snapshots %d"%g.net.errors.size())
		if pct(g.net.errors,.5)>.5 or pct(g.net.errors,.95)>4.: return fail("own jet error %.2f %.2f"%[pct(g.net.errors,.5),pct(g.net.errors,.95)])
	print("own jet error p50/p95/max m ",games.slice(1).map(func(g): return [pct(g.net.errors,.5),pct(g.net.errors,.95),pct(g.net.errors,1.)])," others ",[pct(other,.5),pct(other,.95),pct(other,1.)]," late inputs ",host.net.underruns," hud ",games[1].net.metrics())
	# A guest shoots down the host's jet with the cannon. The host alone decides the hits.
	var shooter=games[1]
	var victim=host.player
	var seat=host.net.slots.values().filter(func(d): return d.jet.callsign==shooter.pilots.nick)
	if seat.size()!=1: return fail("names")
	var jet=seat[0].jet
	host.arena.revive(victim)
	host.arena.revive(jet)
	victim.position=jet.position+Vector3(0,0,-700)
	for k in range(2,games.size()): games[k].pilot.heading=PI*.5
	host.pilot.heading=0.
	host.pilot.tilt=0.
	var ammo=jet.stores.room(0)
	var full=ammo
	var down=await until(func():
		var a=shooter.arena
		if a.weapon!=0: a.weapon=0
		a.selected=shooter.actors[0] if shooter.actors[0]!=shooter.player else null
		if not a.selected: return false
		shooter.pilot.align_to(shooter.player.position.direction_to(a.lead_point()))
		shooter.action("fire")
		return victim.deaths>0,900)
	ammo=jet.stores.count(0)
	if not down: return fail("cannon, hp %.0f ammo %d"%[victim.hp,ammo])
	if not await until(func(): return shooter.player.kills==1 and shooter.actors[0].deaths==1,120): return fail("score")
	print("cannon kill after ",full-ammo," rounds of ",full)
	# Lock and fire one radar missile, and drop one flare. Counts must match on both ends.
	if not await until(func(): return victim.visible and shooter.actors[0].visible,600): return fail("respawn")
	host.arena.revive(jet)
	host.arena.revive(victim)
	victim.position=jet.position+Vector3(0,30,-1600)
	victim.hp=60. # A Raven at full health can survive a glancing warhead
	jet.stores.refill()
	var racks=jet.stores.count(2)
	for i in 40: await physics_frame
	shooter.arena.weapon=2
	shooter.arena.selected=shooter.actors[0]
	shooter.arena.lock=0.
	var launched=await until(func():
		shooter.arena.selected=shooter.actors[0]
		shooter.pilot.align_to(shooter.player.position.direction_to(shooter.actors[0].position))
		if shooter.net.fired: return true
		shooter.action("fire")
		return false,400)
	if not launched: return fail("lock %.2f"%shooter.arena.lock)
	shooter.action("flare")
	if not await until(func(): return jet.stores.count(2)==racks-1 and jet.stores.decoys[0]==9,120): return fail("missile %s %s"%[jet.stores.counts(),jet.stores.decoys])
	if not await until(func(): return shooter.arena.ammo[2]==racks-1 and shooter.player.stores.loaded==jet.stores.loaded and shooter.arena.decoys[0]==9,60): return fail("ammo")
	if not await until(func(): return victim.deaths==2,900): return fail("intercept")
	for g in games:
		if g.pilots.history.size()!=guests: return fail("chat %s"%[g.pilots.history])
	if Wire.sent!=setup: return fail("flight data on the signaling wire")
	# One pilot leaves, then the host.
	games[-1].net.close()
	if not await until(func(): return host.net.slots.size()==guests-1,200): return fail("leave")
	host.net.close()
	if guests>1 and not await until(func(): return not shooter.net.joined,200): return fail("host leaving")
	print("AIR P2P PASS ",guests+1," pilots, signaling messages ",setup," status '",shooter.net.status,"'")
	for g in games:
		for p in g.audio.get_children(): p.stop()
	await create_timer(.2).timeout
	quit()
