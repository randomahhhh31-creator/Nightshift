extends "res://grid_room.gd"
# The grid over direct connections. The host still owns the race. Differences from the relay grid:
# every guest gets its own snapshot, inputs are numbered by simulation tick, and guests run
# slightly ahead of the host so each input arrives just before the tick that needs it.
const Codec=preload("res://p2p_codec.gd")
const Motion=preload("res://p2p_motion.gd")
const Config=preload("res://p2p/config.gd")
const Bucket=preload("res://p2p/bucket.gd")
const EVENT=20
const STATE=21
const INPUT=22
const DAMAGE=23
const TICKS=60.
const HOLD=24 # Ticks to keep a silent guest's last input before letting go of the controls.
var drivers={}
var action=0
var recent=[]
var depths=[]
var settle=0
var margin=1
var lead=0
var ahead=0 # Measured ticks between the guest and the newest host state it has.
var damage_seen={}
var updates=0
var late_inputs=0
var talk={} # Per guest limit on reliable messages, because the host repeats many of them to everyone.
var known={} # Speed and side speed of each car in the previous snapshot.
class Driver:
	var inputs={}
	var held=Vector3.ZERO
	var newest=0
	var held_at=0
	var last_action=0
func open(l):
	link=l
	game=l.game
	bus=l.relay
	me=bus.me
	ids=[0]
	models=[game.choice]
	autos=[int(game.automatic)]
	l.names=[l.username]
	l.circuit=game.track_id
	l.rounds=game.laps
	l.bots=0
	link.motion=Motion.new()
# Menu, chat and results reuse the relay grid's messages on the reliable channel.
func send(op,v=[],_fast=false):
	if op==36 and not link.server:
		if v.size()==2: action=maxi(0,Motion.COMMANDS.find(int(v[1])))
		return true
	var body=PackedByteArray([op])+PackedFloat32Array(v).to_byte_array()
	if link.server: bus.broadcast(EVENT,body)
	else: return bus.send(0,EVENT,body)
	return true
func start():
	drivers.clear()
	recent.clear()
	depths.clear()
	damage_seen.clear()
	known.clear()
	action=0
	settle=0
	margin=1
	super.start()
func poll(dt):
	bus.poll(dt)
	if bus.error!="":
		link.shutdown(bus.error)
		return
	if link.server and not link.ready_online and bus.signal_link.online:
		link.ready_online=true
		activate()
	if not link.active: link.message=bus.message
	stamp+=dt
	active_time+=dt
	retry-=dt
	bus.accepting=game.mode=="menu" and Time.get_ticks_msec()<=link.expires_at
	for event in bus.events:
		if event[0]=="left" and link.server and ids.has(event[1]) and not quit_ids.has(event[1]): depart(event[1])
		elif event[0]=="joined" and not link.server:
			link.ready_online=true
			retry=0.
		elif event[0]=="resumed" and link.server: damage_seen.clear()
	bus.events.clear()
	var newest={}
	while link.relay and bus.packets:
		var p=bus.packets.pop_front()
		if p[1]==STATE:
			if not link.server:
				note_depth(p[2])
				if newest: link.stats.skipped+=1
				newest=p
		elif p[1]==INPUT:
			if link.server: take_inputs(p[0],p[2])
		elif p[1]==DAMAGE and not p[3]: take_damage(p[2])
		elif p[1]==EVENT and not p[3]: take_event(p[0],p[2])
	if not link.relay: return
	if newest and game.mode in ["race","count"]: apply_snapshot(newest[2])
	if link.server and game.mode=="count" and game.countdown>10.:
		var waiting=false
		for id in ids.slice(1):
			if not loaded.has(id) and not quit_ids.has(id) and bus.quiet_for(id)<4000: waiting=true
		if not waiting or active_time>15.:
			game.countdown=3.
			send(33,[link.round_id,3.])
	if retry>0.: return
	retry=.25 if game.mode=="count" else 1.
	if link.server:
		match game.mode:
			"menu": roster()
			"count":
				if game.countdown>10.: roster(31)
				else: send(33,[link.round_id,game.countdown])
			"finish": broadcast(true)
	elif bus.connected():
		if not link.active: send(29,[game.choice,int(game.automatic)]+link.encode_text(link.username))
		elif game.mode=="count": send(32,[link.round_id])
func take_event(id,b):
	if b.size()<1 or (b.size()-1)%4 or b.size()>8193: return
	if link.server:
		if not talk.has(id): talk[id]=Bucket.new()
		if not talk[id].allow(12,30): return
	var v=b.slice(1).to_float32_array()
	for x in v:
		if not is_finite(x) or absf(x)>100000000.: return
	var op=b[0]
	if op==33 and not link.server:
		sync_start(v)
		return
	# The connection says who sent this, not the message.
	receive(op,[id]+Array(v))
# Start early enough that the first input reaches the host in time for its first tick.
func sync_start(v):
	if v.size()!=2 or v[0]!=link.round_id or game.mode!="count" or v[1]<0. or v[1]>3.: return
	var s=bus.stats()
	lead=ceili(maxf(0.,s.p50)*.001*TICKS)+margin+ceili(minf(60.,s.jitter)*.001*TICKS)
	var target=maxf(.02,v[1]-lead/TICKS)
	if game.countdown>10. or absf(game.countdown-target)>.03: game.countdown=target
func take_inputs(id,b):
	if not ids.has(id) or quit_ids.has(id): return
	var list=Codec.unpack_inputs(b)
	if not list or b.decode_u16(0)!=link.round_id&65535 or game.mode not in ["count","race"]: return
	seen[id]=stamp
	if not drivers.has(id): drivers[id]=Driver.new()
	var d=drivers[id]
	var now=roundi(game.sim.clock*TICKS)
	var last=list[-1][0]
	if last<=d.newest or last>now+120: return
	d.newest=last
	link.stats.mark()
	for item in list:
		if item[0]>now: d.inputs[item[0]]=item
		elif item[2] and item[0]>d.last_action:
			# Too late for its own tick. Steering has moved on, but a command still counts.
			late_inputs+=1
			d.last_action=item[0]
			if game.mode=="race": Motion.command(game.sim,game.sim.cars[ids.find(id)],item[2])
	if last<=now: d.held=list[-1][1]
func tick(dt,input):
	link.frames+=1
	if link.server: host_tick(dt,input)
	else: guest_tick(input)
func host_tick(dt,input):
	var sim=game.sim
	var n=roundi(sim.clock*TICKS)+1
	for i in range(1,ids.size()):
		var d=drivers.get(ids[i])
		if not d or quit_ids.has(ids[i]):
			sim.grid_keys[i]=Vector3.ZERO
			continue
		if d.inputs.has(n):
			var item=d.inputs[n]
			d.held=item[1]
			d.held_at=n
			if item[2] and n>d.last_action:
				d.last_action=n
				Motion.command(sim,sim.cars[i],item[2])
		elif n-d.held_at>HOLD and n-d.newest>HOLD: d.held=Vector3.ZERO
		for old in d.inputs.keys():
			if old<=n: d.inputs.erase(old)
		sim.grid_keys[i]=d.held
	if link.race_step(dt,input):
		share_damage()
		game.mode="finish"
		game.social.options=false
		broadcast(true)
		return
	share_damage()
	var rate=int(Config.value("rate"))
	if rate<=0: rate=60 if ids.size()<=4 else 30
	if link.frames%maxi(1,roundi(TICKS/rate))==0: broadcast_state()
func broadcast_state():
	var sim=game.sim
	var clock=roundi(sim.clock*TICKS)
	var body=PackedByteArray()
	for c in sim.cars: body.append_array(Codec.pack_car(c))
	for i in range(1,ids.size()):
		var id=ids[i]
		if quit_ids.has(id): continue
		var head=PackedByteArray()
		head.resize(Codec.HEADER)
		head.encode_u16(0,link.round_id&65535)
		head.encode_float(2,sim.clock)
		var d=drivers.get(id)
		head.encode_s16(6,clampi(d.newest-clock,-30000,30000) if d else -30000)
		head[8]=i
		head[9]=sim.cars.size()
		head[10]=0
		bus.send(id,STATE,head+Codec.pack_own(sim.cars[i])+body,false)
	updates+=1
func guest_tick(input):
	var sim=game.sim
	input=Codec.quantize(input)
	var n=roundi(sim.clock*TICKS)+1
	while recent and recent[-1][0]>=n: recent.pop_back()
	if recent and recent[-1][0]!=n-1: recent.clear()
	recent.append([n,input,action])
	if recent.size()>Codec.INPUTS: recent.pop_front()
	link.motion.tick(sim,Vector4(input.x,input.y,input.z,action))
	action=0
	bus.send(0,INPUT,Codec.pack_inputs(link.round_id,recent),false)
# How many ticks early the newest input was when the host took this snapshot.
func note_depth(b):
	if b.size()<Codec.HEADER or b.decode_u16(0)!=link.round_id&65535 or game.mode!="race": return
	var depth=b.decode_s16(6)
	if depth==-30000: return
	depths.append(depth)
	var now=Time.get_ticks_msec()
	if now<settle or depths.size()<20:
		if now<settle: depths.clear()
		return
	var low=depths.min()
	var spread=depths.max()-low
	var step=0
	if low<margin: step=margin-low
	elif low>margin+1+mini(2,spread/3): step=margin-low if low>margin+4 else -1
	elif depths.size()<60: return
	depths.clear()
	if step:
		step=clampi(step,-30,30)
		link.motion.slip(game.sim,step)
		lead+=step
		settle=now+150+int(maxf(0.,bus.stats().p95))
func apply_snapshot(b):
	var sim=game.sim
	var count=b[9] if b.size()>=Codec.HEADER else 0
	var own=Codec.own_size()
	if not sim or count!=sim.cars.size() or b.size()!=Codec.HEADER+own+count*Codec.CAR or b.decode_u16(0)!=link.round_id&65535 or b[8]!=slot: return
	var clock=b.decode_float(2)
	if not is_finite(clock) or clock<=link.motion.last_stamp or clock>36000.: return
	var at=Codec.HEADER+own
	if not Codec.sane(b,Codec.HEADER,own): return
	for i in count:
		if not Codec.sane(b,at+i*Codec.CAR,4) or not is_finite(b.decode_float(at+i*Codec.CAR+23)): return
	ahead=roundi((sim.clock-clock)*TICKS)
	link.motion.before_snapshot(sim)
	var elapsed=clock-link.motion.last_stamp
	for i in count:
		if i==slot: continue
		var c=sim.cars[i]
		Codec.unpack_car(b,at+i*Codec.CAR,c)
		var past=known.get(i,Vector2(c.v,c.lateral))
		link.motion.observe(c,past.x,past.y,elapsed)
		known[i]=Vector2(c.v,c.lateral)
	Codec.unpack_own(b.slice(Codec.HEADER,at),sim.player)
	if sim.player.motor.gear not in [-1,1,2,3,4,5,6]: sim.player.motor.gear=1
	link.stats.mark()
	game.mode="race"
	link.motion.reconcile(sim,clock,false)
	link.record_lap()
	link.stats.peak=maxf(link.stats.peak,link.motion.correction)
func broadcast(final):
	if final: super.broadcast(true)
func share_damage():
	for c in game.sim.cars:
		if damage_seen.get(c.id,0)==c.damage_version: continue
		damage_seen[c.id]=c.damage_version
		bus.broadcast(DAMAGE,link.pack_damage(c).to_byte_array())
func take_damage(b):
	if link.server or not game.sim or b.size()%4: return
	var v=b.to_float32_array()
	var n=v.size()
	if n<10 or n>94 or (n-10)%7: return
	for x in v:
		if not is_finite(x) or absf(x)>1000000.: return
	var id=int(v[0])
	if id<0 or id>=game.sim.cars.size() or int(v[1])<=game.sim.cars[id].damage_version: return
	link.apply_damage(game.sim.cars[id],v)
