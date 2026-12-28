extends "res://network/session.gd"
# Online flight over direct connections for up to twelve pilots. LAN rooms and 1.8.0 duel codes
# still use the parent class.
#
# Each guest numbers its physics ticks and the host runs input n on its own numbered tick. Every
# snapshot names the guest tick it belongs to. The guest corrects its own jet by comparing that
# tick with its own record of the same tick, and draws all other jets where they will be when its
# current input runs. What a pilot aims at is therefore what the host tests. The host never has
# to rewind the world or accept a guest's word for a position, a direction or a hit.
const Config=preload("res://p2p/config.gd")
const Bucket=preload("res://p2p/bucket.gd")
const EVENT=20
const STATE=21
const INPUT=22
const DT=1./60.
const SHOT_LIMIT=22
var journal
var journal_at=0
var worst={}
var warning
# Guest
var trail={} # tick: [position, turn, velocity, spin] before that tick's physics step
var recent=[]
var counts=[0,0,0,0,0,0]
var fired=[] # [tick, weapon] not yet confirmed by the host
var ack=0
var stamp_at=0. # Host match clock when it had flown input number ack
var age_ticks=0.
var own=[]
var own_error=0.
var peak_error=0.
var snapshots=0
var state_hz=0.
var gap=0
var arrival=0
var motions={}
var tracers={}
var tracer_id=-1
# Host
var talk={} # Per guest limit on names and chat, which the host repeats to everyone.
var underruns=0
class Feed:
	var inputs={}
	var next=-1
	var newest=-1
	var held
	var fresh=0
	var depths=[]
	var counts=[]
	var owed=[0,0,0,0,0,0]
	var owed_until=0
func create_room(): return preload("res://network/air_room.gd").new()
func open(game,host,net,address=""):
	var direct=net and not Config.legacy() if host else net and address.strip_edges().to_upper().begins_with("FD12")
	if started: return
	if not direct:
		super.open(game,host,net,address)
		return
	g=game
	var given=address.strip_edges().to_upper()
	if not host and (given.length()!=24 or not given.is_valid_hex_number()):
		status="NEED 24 HEX CHARACTERS"
		return
	if not Config.notice_seen() and DisplayServer.get_name()!="headless":
		explain(game,host,address)
		return
	server=host
	online=true
	expires=Time.get_ticks_msec()+600000
	code="FD12"+Crypto.new().generate_random_bytes(10).hex_encode().to_upper() if host else given
	room=create_room()
	room.open("air",code,host)
	journal=preload("res://p2p/journal.gd").new()
	journal.begin(host,["state_hz","max_state_gap_ms","max_correction_m","lead_ticks","late_inputs"])
	enter(host)
func explain(game,host,address):
	if is_instance_valid(warning): return
	warning=ConfirmationDialog.new()
	warning.title="Playing online"
	warning.dialog_text=Config.NOTICE
	warning.dialog_autowrap=true
	warning.min_size=Vector2i(620,300)
	warning.ok_button_text="OK, got it"
	game.add_child(warning)
	warning.canceled.connect(warning.queue_free)
	warning.confirmed.connect(func():
		warning.queue_free()
		Config.mark_notice()
		open(game,host,true,address))
	warning.popup_centered()
func close():
	if room: room.close()
	super.close()
func metrics():
	if not room: return super.metrics()
	if not joined or not worst: return ""
	return "DIRECT  %d ms     LOSS  %.1f%%     JITTER  %d ms     %d Hz"%[roundi(worst.p50),maxf(worst.loss_in,worst.loss_out),roundi(worst.jitter),roundi(state_hz)]
func send_to(id,op,v):
	if not room:
		super.send_to(id,op,v)
		return
	room.send(id if server else 0,EVENT,PackedByteArray([op])+PackedFloat32Array(v).to_byte_array())
func attach(id):
	super.attach(id)
	if room and slots.has(id): slots[id].feed=Feed.new()
func network(dt):
	if not room:
		super.network(dt)
		return
	if room.error!="":
		if status!=room.error:
			status=room.error
			joined=false
			for id in slots.keys(): disconnected(id)
		return
	var now=Time.get_ticks_msec()
	room.accepting=now<=expires
	if server and not joined and now>expires:
		room.close()
		room.error="INVITE EXPIRED / REOPEN ROOM"
		return
	room.poll(dt)
	for event in room.events:
		if not server:
			if event[0]=="resumed": g.pilots.announced=""
		elif event[0]=="left":
			if slots.has(event[1]): disconnected(event[1])
		else:
			attach(event[1])
			g.pilots.sync_at=0
	room.events.clear()
	var newest
	while room and room.packets:
		var p=room.packets.pop_front()
		if p[1]==STATE:
			if not server: newest=p[2]
		elif p[1]==INPUT:
			if server: take_inputs(p[0],p[2])
		elif p[1]==EVENT and not p[3]: take_event(p[0],p[2])
	if newest: take_state(newest)
	status=("LOBBY   /   " if waiting else "")+("HOST   /   " if server else "GUEST   /   ")+("CONNECTED" if joined and (server or elapsed-last<1.) else room.message.to_upper())
	if now>=journal_at:
		journal_at=now+1000
		state_hz=snapshots
		worst=journal.sample(room,[snapshots,gap,snappedf(peak_error,.01),age_ticks,underruns])
		snapshots=0
		gap=0
		peak_error=0.
func take_event(id,b):
	if b.size()<1 or (b.size()-1)%4 or b.size()>2049 or b[0] not in [30,31,32,33,36,37,38,39]: return
	if server:
		if not talk.has(id): talk[id]=Bucket.new()
		if not talk[id].allow(6,20): return
	var v=b.slice(1).to_float32_array()
	for x in v:
		if not is_finite(x) or absf(x)>10000000.: return
	g.pilots.handle(id if server else 1,b[0],v)

# Host side
func take_inputs(id,b):
	if not slots.has(id): return
	var data=Codec.unpack_inputs(b)
	if not data: return
	var d=slots[id]
	var f=d.feed
	var last_tick=data.list[-1].tick
	if last_tick<=f.newest: return
	if f.next<0 or absi(last_tick-f.next)>120:
		# First packet, or the guest's game stalled. Start again just behind its newest input.
		f.next=last_tick-3
		f.inputs.clear()
		f.depths.clear()
	if not f.counts: f.counts=data.counts
	var totals=f.counts.duplicate()
	for e in data.list:
		if e.tick<=f.newest: continue
		if e.fire: totals[e.weapon]=(totals[e.weapon]+1)&255
		if e.flare: totals[4]=(totals[4]+1)&255
		if e.chaff: totals[5]=(totals[5]+1)&255
		if e.tick>f.next: f.inputs[e.tick]=e
		else:
			# Steering for a past tick is useless, but the pilot did press the button.
			if e.fire: owe(f,e.weapon,1)
			if e.flare: owe(f,4,1)
			if e.chaff: owe(f,5,1)
	for i in 6: owe(f,i,(data.counts[i]-totals[i])&255)
	f.counts=data.counts
	f.newest=last_tick
	f.held=data.list[-1] if last_tick<=f.next else f.held
	f.fresh=frames
	d.seen=elapsed
func owe(f,i,amount):
	if amount<1 or amount>100: return
	f.owed[i]=mini(f.owed[i]+amount,3 if i==0 else 1)
	f.owed_until=frames+30
# Runs exactly one guest tick per host tick, so a guest cannot act faster than real time.
func consume(d):
	var f=d.feed
	if f.next<0: return
	f.next+=1
	if f.inputs.has(f.next):
		f.held=f.inputs[f.next]
		f.inputs.erase(f.next)
		apply_input(d,f.held)
		if f.held.fire: d.fire=true
		if f.held.flare: drop_decoy(d,0)
		if f.held.chaff: drop_decoy(d,1)
	elif f.held:
		if frames-f.fresh<30: underruns+=1
		apply_input(d,f.held)
	if frames<f.owed_until:
		if not d.fire and d.cool<=0. and f.owed[d.weapon]>0:
			d.fire=true
			f.owed[d.weapon]-=1
		for i in 2:
			if f.owed[4+i]>0:
				f.owed[4+i]-=1
				drop_decoy(d,i)
	else: f.owed.fill(0)
	# Follow lasting changes in delay. Ignore single late packets and full interruptions.
	if frames-f.fresh>15: f.depths.clear()
	else: f.depths.append(f.newest-f.next)
	if f.depths.size()<40: return
	var sorted=f.depths.duplicate()
	sorted.sort()
	var low=sorted[sorted.size()/20]
	var shift=0
	if low<1: shift=low-1
	elif f.depths.size()<120: return
	elif low>2: shift=1 if low<7 else low-2
	f.depths.clear()
	if shift:
		f.next+=clampi(shift,-20,60)
		for t in f.inputs.keys():
			if t<=f.next: f.inputs.erase(t)
func apply_input(d,e):
	var j=d.jet
	j.instructor=e.aim.length()>.9
	if j.instructor: j.aim=e.aim.normalized()
	j.manual=e.manual
	j.throttle=e.throttle
	j.limiter=e.limiter
	j.gear=e.gear
	j.brake=e.brake
	if e.weapon!=d.weapon or e.target!=d.target: d.lock=0.
	d.weapon=e.weapon
	d.target=e.target
func world_state():
	var body=PackedByteArray()
	body.resize(Codec.JET*g.actors.size())
	for i in g.actors.size(): Codec.put_jet(body,i*Codec.JET,g.actors[i],g.arena.cooldown.get(g.actors[i],0.))
	return body
func snapshot(id):
	if not room:
		super.snapshot(id)
		return
	send_state(id,world_state())
func send_state(id,world):
	var d=slots[id]
	var a=g.arena
	var j=d.jet
	var threat=4*int(a.tactics.locks.get(j,0))
	var list=[]
	for s in a.shots:
		if s.target==j and s.kind in [1,2] and threat%4==0: threat+=s.kind
		# The shooter draws its own tracers without waiting for the network.
		if s.owner==j and s.kind==0: continue
		list.append(s)
	if list.size()>SHOT_LIMIT:
		list.sort_custom(func(x,y): return j.position.distance_squared_to(x.node.position)*(1. if x.kind==0 else .01)<j.position.distance_squared_to(y.node.position)*(1. if y.kind==0 else .01))
		list.resize(SHOT_LIMIT)
	var b=PackedByteArray()
	b.resize(Codec.HEADER+Codec.OWN)
	b.encode_u32(0,frames)
	b.encode_u32(4,maxi(0,d.feed.next))
	b.encode_float(8,-1. if waiting else g.scenario)
	b.encode_float(12,g.duration)
	b[16]=g.actors.find(j)
	b[17]=g.actors.size()
	b[18]=threat
	b[19]=list.size()
	b.encode_u16(20,d.ammo[0])
	for i in 3: b[22+i]=d.ammo[i+1]
	for i in 2: b[25+i]=d.decoys[i]
	for i in 3: b[27+i]=clampi(ceili(a.sites[i].get_meta("hp")),0,255)
	b.encode_float(30,d.lock)
	b[34]=d.weapon
	b[35]=d.target+1
	Codec.put_own(b,Codec.HEADER,j)
	b.append_array(world)
	var at=b.size()
	b.resize(at+list.size()*Codec.SHOT)
	for s in list:
		Codec.put_shot(b,at,s,maxi(0,g.actors.find(s.owner)))
		at+=Codec.SHOT
	room.send(id,STATE,b,false)

# Guest side
func take_state(b):
	if b.size()<Codec.HEADER+Codec.OWN: return
	var count=b[17]
	var shots=b[19]
	if count<2 or count>12 or shots>SHOT_LIMIT or b.size()!=Codec.HEADER+Codec.OWN+count*Codec.JET+shots*Codec.SHOT: return
	var stamp=b.decode_u32(0)
	if stamp<=incoming or b[16]<1 or b[16]>=count: return
	var mission=b.decode_float(8)
	var length=b.decode_float(12)
	var lock=b.decode_float(30)
	own=Codec.get_own(b,Codec.HEADER)
	if not own or not is_finite(mission) or not is_finite(length) or not is_finite(lock): return
	var now=Time.get_ticks_msec()
	if arrival and joined: gap=maxi(gap,now-arrival)
	arrival=now
	snapshots+=1
	ack=b.decode_u32(4)
	stamp_at=maxf(0.,b.decode_float(8))
	age_ticks=clampf(frames-ack,0.,24.) if ack>0 else 0.
	while fired and fired[0][0]<=ack: fired.pop_front()
	var a=g.arena
	var ammo=[b.decode_u16(20),b[22],b[23],b[24]]
	for item in fired: ammo[item[1]]=maxi(0,ammo[item[1]]-1)
	var v=PackedFloat32Array([stamp,mission,length,b[16],count,a.lock,b[18],0]+ammo+[b[25],b[26],0.,b[27],b[28],b[29]])
	var health={}
	for j in g.actors: health[j]=j.hp if j.visible else 0.
	var at=Codec.HEADER+Codec.OWN
	for i in count: v.append_array(Codec.get_jet(b,at+i*Codec.JET))
	var before=joined
	apply_snapshot(v)
	if joined and not before: g.pilots.announced=""
	for j in health:
		if j.visible and j.hp<health[j]-.5:
			a.fx.hit(j.position+Vector3(randf_range(-2,2),0,randf_range(-3,3)),j.linear_velocity)
			g.audio.at("hit",j.position)
			if j==g.player: g.pilot.kick(clampf((health[j]-j.hp)*.03,.1,.9))
	at+=count*Codec.JET
	var seen={}
	for i in shots:
		var s=Codec.get_shot(b,at+i*Codec.SHOT)
		seen[s[0]]=true
		var pos=s[3]+s[4]*age_ticks*DT
		if not tracers.has(s[0]): tracers[s[0]]={"node":a.bolt(pos,s[4],s[1]),"v":s[4],"kind":s[1],"life":0.}
		tracers[s[0]].v=s[4]
		tracers[s[0]].goal=pos
	for key in tracers.keys():
		if key<0 or seen.has(key): continue
		if tracers[key].kind!=0: land(tracers[key])
		tracers[key].node.queue_free()
		tracers.erase(key)
# A missile or bomb left the host's list. It went off only if something was there to hit.
func land(s):
	var a=g.arena
	var at=s.node.position
	var low=at.y-g.terrain.ground(at.x,at.z)<45.
	if not low and s.kind!=3 and not g.actors.any(func(j): return (j.visible or g.arena.cooldown.has(j)) and j.position.distance_to(at)<110.): return
	a.fx.explode(at,20. if s.kind==3 else 9.)
	g.audio.at("ground" if low or s.kind==3 else "burst",at)
func snapshot_age(v):
	return age_ticks*DT if room else super.snapshot_age(v)
func place(j,p,q,u):
	super.place(j,p,q,u)
	if not room: return
	trail.clear()
	fired.clear()
	motions.clear()
	if own:
		j.spool=own[4]
		j.surfaces=own[5]
		j.gear_out=own[6]
		j.heat=own[7]
		j.cooked=own[8]
func correct(j,p,u):
	if not room:
		super.correct(j,p,u)
		return
	if waiting or not trail.has(ack): return
	var then=trail[ack]
	var off=own[0]-then[0]
	var drift=own[2]-then[2]
	own_error=off.length()
	peak_error=maxf(peak_error,own_error)
	if own_error>150.:
		place(j,p,own[1],u)
		return
	var turn=(own[1]*then[1].inverse()).normalized()
	if turn.w<0.: turn=-turn
	var spin=own[3]-then[3]
	# Blend a share of the error into the jet and into every later record. The next snapshot is
	# then compared with a corrected past, so nothing is corrected twice while it is in flight.
	const SHARE=.14
	var step=Quaternion.IDENTITY.slerp(turn,SHARE)
	for t in trail.keys():
		if t<ack:
			trail.erase(t)
			continue
		var r=trail[t]
		r[0]+=(off+drift*(t-ack)*DT)*SHARE
		r[1]=(step*r[1]).normalized()
		r[2]+=drift*SHARE
		r[3]+=spin*SHARE
	j.position+=(off+drift*(frames-ack)*DT)*SHARE
	j.quaternion=(step*j.quaternion).normalized()
	j.linear_velocity+=drift*SHARE
	j.angular_velocity+=spin*SHARE
	j.spool=lerpf(j.spool,own[4],.05)
	j.gear_out=lerpf(j.gear_out,own[6],.05)
	adopt_heat(j,own[7],own[8])
# Other jets follow measured acceleration and turn rate up to the pilot's own tick.
func observe(j,p,q,u,age):
	if not room:
		super.observe(j,p,q,u,age)
		return
	p-=u*age
	var m=motions.get(j)
	var fresh={"p":p,"q":q,"u":u,"a":Vector3.ZERO,"w":Vector3.ZERO,"tick":ack,"stamp":incoming,"off":Vector3.ZERO,"twist":Quaternion.IDENTITY}
	if m and j.visible:
		var passed=(incoming-m.stamp)*DT
		if passed>0. and passed<.3 and u.distance_to(m.u)<40.:
			var blend=1.-exp(-passed*22.)
			fresh.a=m.a.lerp(((u-m.u)/passed).limit_length(130.),blend)
			var turn=(q*m.q.inverse()).normalized()
			if turn.w<0.: turn=-turn
			var angle=turn.get_angle()
			fresh.w=m.w.lerp(turn.get_axis()*angle/passed if angle>.0001 else Vector3.ZERO,blend)
		# The jet still stands where the previous tick drew it.
		var now=project(fresh,frames-1-ack)
		fresh.off=j.position-now[0]
		fresh.twist=(j.quaternion*now[1].inverse()).normalized()
		if fresh.off.length()>150.:
			fresh.off=Vector3.ZERO
			fresh.twist=Quaternion.IDENTITY
	motions[j]=fresh
func project(m,ticks):
	var t=clampf(ticks*DT,0.,.45)
	var spin=m.w.length()
	var q=m.q
	if spin>.001: q=Quaternion(m.w/spin,spin*minf(t,.25))*q
	return [m.p+m.u*t+m.a*.5*t*t,q.normalized(),m.u+m.a*t]
func request(what):
	if not room:
		super.request(what)
		return
	var a=g.arena
	if what!="fire":
		super.request(what)
		return
	var p=g.player
	if not p.visible or waiting or a.delay>0. or a.ammo[a.weapon]<=0 or a.lock<a.LOCK[a.weapon] or (a.weapon in [1,2] and a.seeker_reason()!=""): return
	input[0]=1.
	a.delay=a.DELAY[a.weapon]
	if a.weapon in [1,2]: a.lock=0.
	if a.weapon!=0:
		g.audio.play_fx("launch")
		return
	g.audio.gun(p)
	var from=a.muzzle(p,-tracer_id)
	var v=p.linear_velocity+a.Shot.scatter(a.Shot.assist(p,a.selected),-tracer_id)*a.Shot.MUZZLE
	a.fx.puff(3,from,p.linear_velocity,.05,2.6,1.6,Color(1.,.8,.45))
	tracers[tracer_id]={"node":a.bolt(from,v,0,true),"v":v,"kind":0,"life":0.,"trail":0.}
	tracer_id-=1
func tick(dt):
	if not room:
		super.tick(dt)
		return
	frames+=1
	elapsed+=dt
	network(dt)
	if server: host_tick(dt)
	else: guest_tick(dt)
func host_tick(dt):
	if room.error!="": return
	for id in slots:
		var d=slots[id]
		if waiting:
			d.fire=false
			if d.feed.next>=0: d.feed.next+=1
		elif not g.arena.ended:
			consume(d)
			tick_guest(d,dt)
	var rate=int(Config.value("rate"))
	if rate<=0: rate=60 if slots.size()<=3 else 30
	if slots and frames%maxi(1,roundi(60./rate))==0:
		var world=world_state()
		for id in slots: send_state(id,world)
		snapshots+=1
func guest_tick(dt):
	var p=g.player
	var a=g.arena
	a.update_alerts(dt)
	a.delay=maxf(0.,a.delay-dt)
	a.vis=g.weather.bank(p.position,g.scenario)
	# Turbulence depends on time. Use the host time at which this very input will be flown.
	g.weather.shove(p,stamp_at+(frames-ack)*DT)
	a.glow(p)
	move_tracers(dt)
	for j in motions:
		if j==p or not is_instance_valid(j): continue
		var m=motions[j]
		var fade=exp(-dt*11.)
		m.off*=fade
		m.twist=Quaternion.IDENTITY.slerp(m.twist,fade)
		var now=project(m,frames-m.tick)
		j.position=now[0]+m.off
		j.quaternion=(m.twist*now[1]).normalized()
		j.linear_velocity=now[2]
		j.accel=m.a
		drift(j,dt)
	if not joined or not room.connected(): return
	# The host decides each lock by the same rule on the same tick. Running it here as well
	# removes a round trip from the tone and the trigger.
	if a.weapon in [1,2] and p.visible and a.seeker_reason()=="": a.lock=minf(a.lock+dt,a.LOCK[a.weapon])
	else: a.lock=0.
	p.manual=(p.manual*127.).round()/127.
	p.throttle=roundf(p.throttle*180.)/180.
	trail[frames]=[p.position,p.quaternion.normalized(),p.linear_velocity,p.angular_velocity]
	if trail.size()>90: trail.erase(trail.keys()[0])
	var target=(g.actors+a.sites).find(a.selected)
	var entry={"tick":frames,"aim":p.aim if p.instructor else Vector3.ZERO,"manual":p.manual,"throttle":p.throttle,"weapon":a.weapon,"target":target,"fire":input[0]>.5,"flare":input[1]>.5,"chaff":input[2]>.5,"limiter":p.limiter,"gear":p.gear,"brake":p.brake}
	input=[0.,0.,0.]
	if entry.fire:
		counts[a.weapon]+=1
		fired.append([frames,a.weapon])
	if entry.flare: counts[4]+=1
	if entry.chaff: counts[5]+=1
	if recent and recent[-1].tick!=frames-1: recent.clear()
	recent.append(entry)
	if recent.size()>Codec.INPUTS: recent.pop_front()
	room.send(0,INPUT,Codec.pack_inputs(recent,counts),false)
	if waiting: p.freeze=true
func move_tracers(dt):
	var a=g.arena
	for key in tracers.keys():
		var s=tracers[key]
		var node=s.node
		s.life+=dt
		if s.kind==0 or s.kind==3: s.v.y-=dt*(a.Shot.FALL if s.kind==0 else 28.)
		var from=node.position
		node.position+=s.v*dt
		if key>=0:
			s.goal+=s.v*dt
			node.position=node.position.lerp(s.goal,.25)
			a.point(node,s.v)
			if s.kind in [1,2]: a.smoke_line(from,s.v,s.kind,s.life)
			continue
		var done=s.life>a.Shot.LIFE or node.position.y<=g.terrain.ground(node.position.x,node.position.z)
		for j in g.actors:
			if done or j==g.player or not j.visible: continue
			if from.distance_squared_to(j.position)>40000.: continue
			var inv=j.transform.affine_inverse()
			done=a.Shot.strike(j.frame.boxes,inv*(from+j.linear_velocity*dt),inv*node.position,2.6)>=0
		if done:
			node.queue_free()
			tracers.erase(key)
