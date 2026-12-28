extends RefCounted
# The same room channel fans out one host snapshot to all guests.
const LIMIT=12
const MOTOR=["yaw","rate","gear","rpm","speed","beta","rack","height","pitch","roll","breakaway","pedal","wheel_input","lift_time","hand","shift_time","pull","counter_time","hand_time","slide_release","restoring"]
var link
var game
var bus
var me=0
var slot=0
var ids=[]
var models=[]
var autos=[]
var keys={}
var seen={}
var loaded={}
var retry=0.
var stamp=0.
var active_time=0.
var sent=Vector3.ZERO
var last_chat={}
var quit_ids={}
func open(l):
	link=l
	game=l.game
	bus=l.relay
	bus.shared=true
	me=0 if l.server else randi_range(1,16777215)
	ids=[0]
	models=[game.choice]
	autos=[int(game.automatic)]
	l.names=[l.username]
	l.circuit=game.track_id
	l.rounds=game.laps
	l.bots=0
func send(op,v=[],fast=false):
	return bus.send(op,[me]+Array(v),fast)
func activate():
	if link.active: return
	link.enter_room()
	link.deadline=0.
func roster(op=30):
	if not link.server: return
	link.bots=mini(link.bots,14-ids.size())
	var packet=[link.round_id,link.circuit,link.rounds,link.bots,ids.size()]
	for i in ids.size():
		var text=link.encode_text(link.names[i])
		packet.append_array([ids[i],models[i],autos[i],text.size()])
		packet.append_array(text)
	send(op,packet)
func read_roster(op,v):
	if v.size()<5 or v[0]<link.round_id or v[1]<0 or v[1]>=game.Course.NAMES.size() or v[2]<1 or v[2]>5 or v[4]<1 or v[4]>LIMIT or v[3]<0 or v[3]+v[4]>14: return
	var order=[]
	var cars=[]
	var drivers=[]
	var gear=[]
	var pos=5
	for i in int(v[4]):
		if pos+4>v.size(): return
		var length=int(v[pos+3])
		if length<1 or length>48 or pos+4+length>v.size() or v[pos+1]<0 or v[pos+1]>3: return
		if v[pos]<0 or v[pos]>16777215 or v[pos]!=floor(v[pos]) or order.has(int(v[pos])) or v[pos+2] not in [0.,1.]: return
		order.append(int(v[pos]))
		cars.append(int(v[pos+1]))
		gear.append(int(v[pos+2]))
		drivers.append(link.decode_text(v.slice(pos+4,pos+4+length),12))
		pos+=4+length
	if pos!=v.size() or not order.has(me) or order[0]!=0: return
	slot=order.find(me)
	ids=order
	models=cars
	autos=gear
	link.names=drivers
	link.circuit=int(v[1])
	link.rounds=int(v[2])
	link.bots=int(v[3])
	activate()
	if op==31:
		if int(v[0])>link.round_id:
			link.round_id=int(v[0])
			start()
		send(32,[link.round_id])
	elif game.mode!="menu" and game.mode!="finish" and int(v[0])==link.round_id: link.return_room()
func start():
	keys.clear()
	loaded.clear()
	quit_ids.clear()
	active_time=0.
	sent=Vector3.ZERO
	link.begin(link.rounds)
	game.countdown=30.
	link.deadline=0.
func launch():
	if ids.size()<2: return
	if game.mode=="finish": back()
	if ids.size()<2: return
	link.round_id+=1
	start()
	roster(31)
func back():
	link.return_room()
func remove(id):
	var i=ids.find(id)
	if i<1: return
	for arr in [ids,models,autos,link.names]: arr.remove_at(i)
	seen.erase(id)
	keys.erase(id)
	last_chat.erase(id)
	link.messages.clear()
func depart(id):
	if game.mode=="menu":
		remove(id)
		roster()
	else:
		quit_ids[id]=true
		keys[id]=Vector3.ZERO
func poll(dt):
	bus.poll(dt)
	if bus.error!="":
		link.shutdown(bus.error)
		return
	if not bus.online: return
	if not link.ready_online:
		link.ready_online=true
		if link.server: activate()
	stamp+=dt
	active_time+=dt
	retry-=dt
	var snapshot=[]
	while link.relay and bus.packets:
		var packet=bus.packets.pop_front()
		if packet[0]==34: snapshot=packet
		else: receive(packet[0],packet[1])
	if not link.relay: return
	if snapshot and game.mode!="finish": receive(34,snapshot[1])
	if not link.server and stamp-seen.get(0,0.)>24.:
		link.failed()
		return
	if link.server:
		for id in ids.duplicate():
			if id!=0 and stamp-seen.get(id,0.)>15. and not quit_ids.has(id): depart(id)
		if game.mode=="count" and game.countdown>10.:
			var waiting=false
			for id in ids.slice(1):
				if not loaded.has(id) and not quit_ids.has(id): waiting=true
			if not waiting or active_time>15.:
				game.countdown=3.
				send(33,[link.round_id,3.])
	if retry>0.: return
	retry=1.
	if link.server:
		match game.mode:
			"menu": roster()
			"count":
				if game.countdown>10.: roster(31)
				else: send(33,[link.round_id,game.countdown])
			"finish": broadcast(true)
	else:
		if not link.active: send(29,[game.choice,int(game.automatic)]+link.encode_text(link.username))
		elif game.mode=="count": send(32,[link.round_id])
		else: send(39)
func receive(op,v):
	if v.size()<1: return
	var id=int(v[0])
	v=v.slice(1)
	var n=v.size()
	if link.server:
		if id<=0: return
		if op==29 and n>=3 and n<=50 and not ids.has(id):
			if Time.get_ticks_msec()>link.expires_at or game.mode!="menu" or ids.size()>=LIMIT:
				send(40,[id])
				return
			if v[0]<0 or v[0]>3 or v[0]!=floor(v[0]) or v[1] not in [0.,1.]: return
			var nick=link.decode_text(v.slice(2),12)
			if not nick: return
			ids.append(id)
			models.append(int(v[0]))
			autos.append(int(v[1]))
			link.names.append(nick)
			roster()
		if not ids.has(id) or quit_ids.has(id): return
		seen[id]=stamp
		var i=ids.find(id)
		if op==10: depart(id)
		elif op==32 and n==1 and v[0]==link.round_id: loaded[id]=true
		elif op==35 and n==4 and v[0]==link.round_id:
			keys[id]=Vector3(v[1],v[2],v[3]).clamp(-Vector3.ONE,Vector3.ONE)
			link.stats.mark()
		elif op==36 and n==2 and v[0]==link.round_id and game.mode=="race":
			var c=game.sim.cars[i]
			if c.place: return
			match int(v[1]):
				KEY_F: game.sim.recover(c)
				KEY_G: c.motor.automatic=not c.motor.automatic
				KEY_Q,KEY_E:
					if not c.motor.automatic: c.motor.shift(1 if v[1]==KEY_E else -1)
		elif op==37 and stamp-last_chat.get(id,-1.)>.3:
			last_chat[id]=stamp
			chat(i,link.decode_text(v,100))
		elif op==41 and n==1: send(42,[id,v[0]])
		elif op==43 and n==1 and i==1: link.stats.pong(int(v[0]))
		elif op==44 and n>0: rename(i,link.decode_text(v,12))
		return
	if id!=0: return
	seen[0]=stamp
	if op==10: link.shutdown("Host left the grid.")
	elif op==40 and n and v[0]==me: link.shutdown("Grid full or already racing.")
	elif op in [30,31]: read_roster(op,v)
	elif not link.active: return
	elif op==33 and n==2 and v[0]==link.round_id and game.mode=="count" and game.countdown>10.: game.countdown=clampf(v[1],0.,3.)
	elif op in [34,38] and game.mode in ["race","count"]: apply_state(v,op==38)
	elif op==37 and n>1 and v[0]>=0 and v[0]<ids.size(): link.log_line(int(v[0]),link.decode_text(v.slice(1),100))
	elif op==42 and n==2 and v[0]==me: link.stats.pong(int(v[1]))
	elif op==41 and n==1 and slot==1: send(43,[v[0]])
	elif op==44 and n>1 and v[0]>=0 and v[0]<ids.size(): rename(int(v[0]),link.decode_text(v.slice(1),12))
	elif op==45 and n and v[0]==link.round_id: link.return_room()
func rename(index,text):
	if not text: return
	link.names[index]=text
	if game.sim:
		var tag=game.sim.cars[index].node.get_node_or_null("DriverTag")
		if tag: tag.text=text
	if link.server: send(44,[index]+link.encode_text(text))
func chat(index,line):
	if not line: return
	if link.server:
		link.log_line(index,line)
		send(37,[index]+link.encode_text(line))
	else: send(37,link.encode_text(line))
func tick(dt,input):
	link.frames+=1
	var sim=game.sim
	if link.server:
		var done=true
		for i in ids.size():
			var id=ids[i]
			if i: sim.grid_keys[i]=keys.get(id,Vector3.ZERO) if stamp-seen.get(id,0.)<.8 else Vector3.ZERO
			if not sim.cars[i].place and not quit_ids.has(id): done=false
		sim.tick(dt,input)
		link.record_lap()
		if done:
			game.mode="finish"
			game.social.options=false
			broadcast(true)
		elif link.frames%4==0: broadcast(false)
	else:
		if link.frames%6==0 or sent!=input:
			send(35,[link.round_id,input.x,input.y,input.z],true)
			sent=input
		link.motion.tick(sim,input)
func broadcast(final):
	var sim=game.sim
	var data=PackedFloat32Array([link.round_id,sim.clock])
	for c in sim.cars:
		for k in link.BODY: data.append(float(c.get(k)))
		if c.motor:
			for k in MOTOR: data.append(float(c.motor.get(k)))
		else: data.append(c.twist)
	send(38 if final else 34,data,not final)
func apply_state(v,final):
	var sim=game.sim
	if not sim or game.mode=="finish" or v.size()!=2+sim.cars.size()*link.BODY.size()+ids.size()*MOTOR.size()+link.bots or v[0]!=link.round_id: return
	if not final and v[1]<=link.motion.last_stamp: return
	link.motion.before_snapshot(sim)
	var pos=2
	for c in sim.cars:
		for k in link.BODY:
			c.set(k,type_convert(v[pos],typeof(c.get(k))))
			pos+=1
		if c.motor:
			for k in MOTOR:
				if k=="gear" and int(v[pos]) not in [-1,1,2,3,4,5,6]:
					return
				c.motor.set(k,type_convert(v[pos],typeof(c.motor.get(k))))
				pos+=1
		else:
			c.twist=v[pos]
			pos+=1
	link.stats.mark()
	game.mode="finish" if final else "race"
	link.motion.reconcile(sim,v[1],final)
	link.record_lap()
	if final: game.social.options=false
