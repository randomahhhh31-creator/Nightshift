extends SceneTree
# Several drivers race over real WebRTC connections on this computer, in one process.
# Args: guests=3 bots=2 deadline
const Peer=preload("res://p2p/peer.gd")
class Room extends "res://p2p/room.gd":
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
class Link extends "res://duel.gd":
	func create_room(): return Room.new()
class TestUI:
	var options=false
	func close(): pass
class Game extends Node:
	const Course=preload("res://course.gd")
	const Drive=preload("res://drive.gd")
	var road=Course.new()
	var link=Link.new()
	var social=TestUI.new()
	var touch=preload("res://touch.gd").new()
	var store=ConfigFile.new()
	var best=1.
	var choice=0
	var mode="menu"
	var track_id=0
	var automatic=true
	var countdown=0.
	var rivals=0
	var laps=1
	var sim
	var ticks=0
	var worst=0.
	var own=[]
	var slips=0
	var lead=0
	var paths=[]
	func spread():
		own.sort()
		return [snappedf(own[own.size()/2],.0001),snappedf(own[own.size()*99/100],.0001),snappedf(own[-1],.01)]
	func record_key(): return "x"
	func _ready(): add_child(link)
	func start():
		sim=Drive.new(road,choice,link.grid.ids.size()-1+link.bots,laps)
		sim.grid(link.grid.models,link.grid.autos,link.grid.slot)
		mode="count"
	func menu(): mode="menu"
	func _physics_process(dt):
		if mode=="count":
			countdown-=dt
			if countdown<=0: mode="race"
		elif mode=="race":
			ticks+=1
			# Follow the road with a changing line, so prediction has something to get wrong.
			var c=sim.player
			var t=sim.clock+link.grid.me%7
			var goal=sin(t*.9)*3.
			link.tick(dt,Vector3(clampf(road.bend(c.d+c.v*.25)*c.v*c.v*.02+(goal-c.x)*.09-c.motor.yaw*2.2,-1.,1.),1. if c.v<38. else .3,0.))
			if sim and mode=="race" and link.motion.has_method("slip"):
				worst=maxf(worst,link.motion.correction)
				own.append(link.motion.own_error)
				if link.grid.lead!=lead: slips+=1
				lead=link.grid.lead
var peers=[]
func _initialize(): call_deferred("run")
func fail(what):
	print("P2P GRID FAILED ",what," ",peers.map(func(g): return [g.mode,g.link.message,g.link.active,g.link.names]))
	quit(1)
	OS.kill(OS.get_process_id())
func run():
	Peer.allow_loopback=true
	var guests=3
	var bots=2
	var args=OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("guests="): guests=int(a.trim_prefix("guests="))
		if a.begins_with("bots="): bots=int(a.trim_prefix("bots="))
	for i in guests+1:
		var g=Game.new()
		root.add_child(g)
		peers.append(g)
		g.choice=i%4
		g.link.username="Pilot"+str(i)
		if i==0: g.link.connect_room(true,true)
		else:
			g.link.code=peers[0].link.code
			g.link.join()
	var host=peers[0]
	for i in 900:
		await physics_frame
		if peers.all(func(g): return g.link.active and g.link.names.size()==guests+1): break
		if i==899: return fail("join")
	# A guest may not make the host shout. Two hundred renames must not reach everyone.
	var told=host.link.relay.stats(host.link.grid.ids[-1]).tx_packets
	for i in 200: peers[1].link.relay.send(0,20,PackedByteArray([44])+PackedFloat32Array([65+i%20,66]).to_byte_array())
	for i in 60: await physics_frame
	if host.link.relay.stats(host.link.grid.ids[-1]).tx_packets-told>70: return fail("flood")
	peers[1].link.rename_driver("Pilot1")
	await create_timer(1.).timeout
	peers[1].link.post("hello")
	host.link.bots=bots
	host.link.launch()
	var setup=Wire.sent
	var errors=[]
	var bytes=0
	var t0=0
	var dented=false
	for i in 2400:
		await physics_frame
		if host.mode=="race" and host.sim.clock>1. and not dented:
			dented=true
			host.sim.cars[1].dent(Vector2(.8,-1.8),9.)
			t0=Time.get_ticks_msec()
			bytes=host.link.relay.stats(host.link.grid.ids[1]).tx_bytes
			for g in peers:
				g.worst=0.
				g.own.clear()
				g.slips=0
		if host.mode=="race" and host.sim.clock>4.:
			var g=peers[1]
			if not host.sim.cars[1].place and i%30==0: errors.append(snappedf(g.link.motion.correction,.001))
		if host.mode=="race" and host.sim.clock>8.:
			if bytes>0:
				print("host to each guest ",roundi((host.link.relay.stats(host.link.grid.ids[1]).tx_bytes-bytes)*1000./(Time.get_ticks_msec()-t0))," B/s at ",roundi(host.link.stats.state_hz)," Hz, own car correction p50/p99/max ",peers.slice(1).map(func(p): return p.spread())," pack ",errors," slips ",peers.map(func(p): return p.slips)," speeds ",host.sim.cars.map(func(c): return roundi(c.v))," worst ",peers.map(func(p): return snappedf(p.worst,.01))," lead ",peers.map(func(p): return p.link.grid.lead)," hud ",peers[1].link.stats.summary())
				bytes=0
				for g in peers.slice(1):
					if absf(g.sim.player.v-host.sim.cars[g.sim.player.id].v)>4.: return fail("inputs")
				for g in peers.slice(1):
					if not host.sim.cars[1].dents or g.sim.cars[1].dents.size()!=host.sim.cars[1].dents.size() or not is_equal_approx(g.sim.cars[1].wear.x,host.sim.cars[1].wear.x): return fail("damage")
					# A guest moves its clock by whole ticks, 0.7 m each at this speed, when this computer stalls.
					if g.worst>1.5+g.slips*1.5: return fail("prediction error %.2f m"%g.worst)
			if "deadline" in args:
				if not host.sim.cars[1].place: host.sim.cars[1].d=host.road.LENGTH-.01
				elif host.link.finish_remaining()>1.: host.sim.clock=host.sim.cars[1].finish+89.75
			else:
				# The simple autopilot can leave a car parked against another. Roll everyone over the line.
				for car in host.sim.cars:
					car.d=host.road.LENGTH-.01
					car.v=maxf(car.v,20.)
					if car.motor: car.motor.yaw=0.
		if peers.all(func(g): return g.mode=="finish"):
			for g in peers:
				if g.link.names[g.sim.player.id]!=g.link.username or g.sim.player.model!=g.choice: return fail("seat")
				if "deadline" in args:
					if g.sim.cars[0].place!=0 or g.sim.cars[1].place!=1: return fail("deadline")
				elif g.sim.cars.map(func(c): return c.place)!=host.sim.cars.map(func(c): return c.place): return fail("places")
				if g.link.messages.size()!=1: return fail("chat")
			if Wire.sent!=setup: return fail("race data on the signaling wire")
			# Straight into a rematch, then the host leaves.
			host.link.return_room()
			for k in 120: await physics_frame
			if not peers.all(func(g): return g.mode=="menu"): return fail("return")
			host.link.launch()
			for k in 600:
				await physics_frame
				if peers.all(func(g): return g.mode=="race"): break
				if k==599: return fail("rematch")
			host.link.shutdown()
			for k in 300:
				await physics_frame
				if peers.all(func(g): return not g.link.active): break
				if k==299: return fail("host leaving")
			print("P2P GRID PASS ",guests+1," drivers, signaling messages ",setup," message '",peers[1].link.message,"'")
			quit()
			return
	fail("race")
