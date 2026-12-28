extends SceneTree
# In-memory MQTT fanout, no public broker or external traffic.
class TestBus extends "res://room_relay.gd":
	static var rooms=[]
	func open_socket():
		rooms.append(self)
		online=true
		phase=3
	func poll(_dt): pass
	func write(kind,body):
		if kind!=48: return
		for bus in rooms:
			if bus.inbox==outbox: bus.parse(kind,body)
class TestLink extends "res://duel.gd":
	func create_bus(): return TestBus.new()
class TestUI:
	var options=false
	func close(): pass
class Game extends Node:
	const Course=preload("res://course.gd")
	const Drive=preload("res://drive.gd")
	var road=Course.new()
	var link=TestLink.new()
	var social=TestUI.new()
	var touch=preload("res://touch.gd").new()
	var choice=0
	var mode="menu"
	var track_id=0
	var automatic=true
	var countdown=0.
	var rivals=0
	var laps=1
	var sim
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
			link.tick(dt,Vector3(0,1,0))
var peers=[]
func _initialize(): call_deferred("run")
func run():
	# This covers the relay grid. p2p_grid_test.gd covers direct rooms.
	preload("res://p2p/config.gd").all().transport="legacy"
	for i in 12:
		var g=Game.new()
		root.add_child(g)
		peers.append(g)
		g.choice=i%4
		g.link.username="Pilot"+str(i)
		if i==0: g.link.connect_room(true,true)
		else:
			g.link.code=peers[0].link.code
			g.link.join()
		await create_timer(.17).timeout
	var host=peers[0]
	var timeout_trial="deadline" in OS.get_cmdline_user_args()
	for tick in 3600:
		await physics_frame
		if tick%240==0 and peers[1].sim: print("snap ",peers[1].link.motion.last_stamp," relay ",peers[1].link.relay.last," sent ",host.link.relay.seq," dropped ",host.link.relay.dropped)
		if tick%240==0: print("grid ",host.link.names.size()," modes ",peers.map(func(g): return g.mode)," ",host.link.message)
		if host.mode=="menu" and peers.all(func(g): return g.link.active and g.link.names.size()==12):
			host.link.launch()
			if host.mode!="count":
				quit(1)
				return
		if host.mode=="race" and host.sim.clock>3.:
			if not host.sim.cars[1].place and not host.sim.cars.all(func(c):return c.motor!=null and c.v>1.):
				print("INPUT FAILURE ",host.sim.cars.map(func(c):return c.v))
				quit(1)
				return
			if timeout_trial:
				if not host.sim.cars[1].place: host.sim.cars[1].d=host.road.LENGTH-.01
				elif host.link.finish_remaining()>1.: host.sim.clock=host.sim.cars[1].finish+89.75
			else:
				for car in host.sim.cars: car.d=host.road.LENGTH-.01
		if peers.all(func(g): return g.mode=="finish"):
			var seats={}
			for g in peers:
				var bus=g.link.relay
				assert(bus.shared and not bus.direct_allowed and not bus.direct.started)
				assert(not bus.direct.udp.is_bound() and not bus.direct.ipv6.is_bound() and bus.direct.query==-1)
				assert(not bus.send(22,[127,0,0,1,9999]) and not bus.send(23,[1],false,true))
				seats[g.sim.player.id]=true
				if timeout_trial and (absf(g.sim.clock-g.sim.cars[1].finish-90.)>.05 or g.sim.cars[0].place!=0 or g.sim.cars[1].place!=1):
					print("Grid deadline error ",g.sim.clock)
					quit(1)
					return
				if g.link.names[g.sim.player.id]!=g.link.username or (not timeout_trial and g.sim.player.place<=0) or g.sim.player.model!=g.choice:
					print("WRONG DRIVER")
					quit(1)
					return
			print("GRID PASS unique human seats ",seats.size()," order ",host.sim.cars.map(func(c): return c.place))
			quit(0 if seats.size()==12 else 1)
			return
	print("GRID TIMEOUT")
	quit(1)
