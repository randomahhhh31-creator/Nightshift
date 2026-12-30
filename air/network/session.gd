extends RefCounted
# Host owns physics, cooldowns, shots, hits, and score. No client transforms on wire.
const PORT=27467
const Guard=preload("res://network/net_guard.gd")
const Codec=preload("res://network/p2p_codec.gd")
var lan_crypto=Crypto.new()
var lan_interface=""
var ticket=PackedByteArray()
var admission=Guard.new()
var buckets={}
var pending={}
var expires=0
func admit(id):
	var client=lan.get_peer(id)
	if not client or not Guard.local_ip(client.get_remote_address()) or not admission.allow(2,12) or Time.get_ticks_msec()>expires:
		lan.disconnect_peer(id)
		return
	pending[id]=Time.get_ticks_msec()+5000
	buckets[id]=Guard.new()
func lan_payload(id,raw):
	if not server:
		if id!=1 or not admission.allow(120,64): return PackedByteArray()
		return raw
	if pending.has(id) and Time.get_ticks_msec()>expires: return PackedByteArray()
	if not buckets.has(id) or not buckets[id].allow(90,45): return PackedByteArray()
	if raw.size()<20 or not lan_crypto.constant_time_compare(ticket,raw.slice(0,12)):
		lan.disconnect_peer(id)
		disconnected(id)
		return PackedByteArray()
	return raw.slice(12)

# Per jet: place, turn, speed, hp, score, visible, throttle, cooldown, ai, then switches (gear,
# brake, bay doors, airframe), four bytes of parts, flags with elevator, aileron with nozzles, afterburner heat
# (plus 2 when overheated), the AI state with the decoy counters, the kit and one bit per loaded station.
const STRIDE=26
const SHOT=8 # Place, velocity, number, then weapon, station, owner and whether it is after this guest
const SHOTS=10
var g
var server=false
var online=false
var started=false
var waiting=false
func begin_match():
	if not server or not waiting: return
	waiting=false
	g.sams=g.host_sams
	if g.host_ai and not g.actors.any(func(t):return t.get_meta("ai",false)):
		g.arena.bot()
	g.restart()
	if g.panel.visible: g.toggle()
var lan
var relay
var room # Direct room. Used by p2p_session.gd only.
var code=""
var status="OFFLINE"
var slots={}
var rtt=.0
var sent_ms={}
var host_clock_offset=INF
var incoming=-1
var state={}
var remote=[]
var tracers={} # Copies of the host's shots, by number. Negative numbers are this guest's own shells.
var input=[0.,0.,0.]
var repeat=[0,0,0] # Packets that still say again that a missile or decoy was released
var last=0.
var elapsed=0.
var frames=0
var joined=false
var shot_snapshot=0
var remote_fire=0
var history=[]
var loss=-1.
var jitter=0.
var prev_arrival=0
func metrics():
	if not joined: return ""
	if relay:
		return "PING  %d ms     RX GAPS  %s     JITTER  %d ms"%[roundi(relay.direct.ping_ms),"%.1f%%"%loss if loss>=0 else "…",roundi(jitter)]
	if lan:
		var worst=0.
		var delay=0
		for id in (slots.keys() if server else [1]):
			var peer=lan.get_peer(id)
			if peer:
				delay=maxi(delay,peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
				worst=maxf(worst,100.*peer.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS)/65536.)
		return "PING  %d ms     ENET LOSS  %.1f%%"%[delay,worst]
	return ""
func sample():
	var d=relay.arrivals.get(5 if server else 7)
	if not d: return
	if not history or elapsed-history.back()[0]>=.5:
		history.append([elapsed,d.confirmed,d.missing])
		if history.size()>21: history.pop_front()
		var total=d.confirmed-history[0][1]
		if total>10: loss=100.*(d.missing-history[0][2])/total
func open(game,host,net,address=""):
	if started: return
	g=game
	server=host
	online=net
	expires=Time.get_ticks_msec()+600000
	if net:
		code=Crypto.new().generate_random_bytes(12).hex_encode().to_upper() if host else address.strip_edges().to_upper()
		if code.length()!=24 or not code.is_valid_hex_number():
			status="NEED 24 HEX CHARACTERS"
			return
		relay=preload("res://network/room_relay.gd").new()
		relay.direct_allowed=true
		relay.start(code,host)
	else:
		lan=ENetMultiplayerPeer.new()
		if host:
			var interfaces=Guard.interfaces()
			var ip=lan_interface if lan_interface in interfaces else interfaces[0]
			lan.set_bind_ip(ip)
			ticket=Crypto.new().generate_random_bytes(12)
			code=ip+"#"+ticket.hex_encode()
			lan.peer_connected.connect(admit)
		else:
			var fields=address.strip_edges().split("#")
			if fields.size()!=2 or not Guard.local_ip(fields[0]) or fields[1].length()!=24 or not fields[1].is_valid_hex_number():
				status="PASTE THE LAN INVITE"
				return
			address=fields[0]
			ticket=fields[1].hex_decode()
		var result=lan.create_server(PORT,11) if host else lan.create_client(address,PORT)
		if result!=OK:
			status="LAN OPEN FAILED"
			return
		lan.transfer_mode=MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
		lan.peer_disconnected.connect(disconnected)
	enter(host)
func enter(host):
	started=true
	status="HOSTING" if host else "CONNECTING"
	g.safe=false
	g.player.tune=g.player.frame.numbers()
	g.free_flight=false
	g.end_battle()
	waiting=host and g.panel.visible
	if host:
		if not waiting: g.host_sams=g.sams
		g.sams=g.host_sams
	g.restart()
	if waiting:
		for t in g.actors: t.freeze=true
		g.panel.page("Multiplayer")
	if not server:
		for j in g.actors:
			if j!=g.player: replica(j)
	g.panel.refresh()
func replica(j):
	j.freeze=true
	j.collision_layer=0
	j.collision_mask=0
	j.hide()
func close():
	if relay: relay.close()
	if lan: lan.close()
	started=false
	g.get_tree().call_deferred("reload_current_scene")
func disconnected(id):
	pending.erase(id)
	buckets.erase(id)
	if not server:
		status="HOST LEFT" if joined else "HOST LEFT / CHECK BOTH BUILDS MATCH"
		joined=false
		return
	if not slots.has(id): return
	var j=slots[id].jet
	j.set_meta("ai",true)
	j.instructor=true
	j.manual=Vector3.ZERO
	j.take_switches(0)
	j.callsign="VIPER "+str(g.actors.find(j))
	if not g.host_ai: g.apply_rules()
	slots.erase(id)
	joined=not slots.is_empty()
func attach(id):
	if slots.has(id) or slots.size()>=11: return
	var j=null
	for t in g.actors:
		if t.get_meta("ai",false) and (waiting or not g.host_ai or g.actors.size()>=12):
			j=t
			break
	if not j:
		if g.actors.size()>=12: return
		g.arena.bot()
		j=g.actors.back()
	var i=g.actors.find(j)
	j.set_meta("ai",false)
	j.set_meta("parked",false)
	j.callsign="RAVEN "+str(i+1)
	j.set_meta("home",Vector3(85.*i,1480,6680-35.*i))
	g.arena.revive(j)
	if waiting: j.freeze=true
	elif not is_instance_valid(g.arena.selected) or not g.arena.selected.visible: g.arena.cycle()
	slots[id]={"jet":j,"seen":elapsed,"seq":-1,"weapon":0,"target":0,"lock":0.,"cool":0.,"signal":[0.,0.],"input":Vector3.ZERO,"fire":false,"request":[0,0],"deaths":j.deaths}
	joined=true
	g.pilots.sync_at=0
func send_to(id,op,v):
	if relay:
		relay.send(op,v,true)
	elif lan.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED:
		lan.set_target_peer(id)
		var packet=PackedFloat32Array([op])
		packet.append_array(v)
		var bytes=packet.to_byte_array()
		lan.put_packet(bytes if server else ticket+bytes)
func network(dt):
	if relay:
		if server and not joined and Time.get_ticks_msec()>expires:
			if relay.online or relay.direct.udp.is_bound(): relay.close()
			status="INVITE EXPIRED / REOPEN ROOM"
			return
		relay.poll(dt)
		if relay.error!="" and not relay.direct.started:
			status=relay.error
			return
		if relay.online or relay.direct.started:
			relay.direct.start("--loop-udp" in OS.get_cmdline_user_args())
			relay.direct.poll(dt,relay)
			sample()
			if not relay.direct.ready: status=relay.direct.describe()+" / NO GAME DATA"
		while relay.packets:
			var item=relay.packets.pop_front()
			if item[0]==22: relay.direct.candidate(item[1])
			elif item[0]==10: disconnected(2)
			else: receive(2,item[0],item[1])
	else:
		lan.poll()
		for id in pending.keys():
			if Time.get_ticks_msec()>pending[id]:
				lan.disconnect_peer(id)
				disconnected(id)
		for i in mini(128,lan.get_available_packet_count()):
			var peer=lan.get_packet_peer()
			var raw=lan.get_packet()
			if raw.size()>4096: continue
			raw=lan_payload(peer,raw)
			if raw.size()<8 or raw.size()%4: continue
			var list=raw.to_float32_array()
			if not is_finite(list[0]) or list[0] not in [5.,7.,30.,31.,32.,33.,36.,37.,38.,39.,40.]: continue
			receive(peer,int(list[0]),list.slice(1))
func receive(id,op,v):
	
	for x in v:
		if not is_finite(x) or absf(x)>10000000.: return
	if relay and op in [5,7]:
		var now=Time.get_ticks_msec()
		if prev_arrival>0: jitter=lerpf(jitter,minf(100.,absf(now-prev_arrival-33.33)),.08)
		prev_arrival=now
	if op in [30,31,32,33,36,37,38,39,40]:
		g.pilots.handle(id,op,v)
		return
	if server:
		if op==5 and v.size()==13 and pending.has(id): outdated(id)
		if op!=5 or v.size()!=14 or v[0]<0 or v[0]!=floor(v[0]): return
		if not slots.has(id) and Time.get_ticks_msec()>expires: return
		pending.erase(id)
		attach(id)
		if not slots.has(id): return
		var d=slots[id]
		if v[0]<=d.seq: return
		d.seen=elapsed
		d.seq=v[0]
		var j=d.jet
		var aim=Vector3(v[1],v[2],v[3])
		# A zero aim vector signals manual flight without changing the packet layout.
		j.instructor=aim.length()>.9
		if j.instructor: j.aim=aim.normalized()
		j.manual=Vector3(v[4],v[5],v[6]).clamp(-Vector3.ONE,Vector3.ONE)
		j.throttle=clampf(v[7],0.,1.3)
		var bits=int(v[13])
		j.limiter=bool(bits&1)
		j.gear=bool(bits&2)
		j.brake=bool(bits&4)
		j.take_switches((bits>>3)&255)
		var k=clampi(int(v[8]),0,3)
		if k!=d.weapon or d.target!=int(v[9]): d.lock=0.
		d.weapon=k
		d.target=int(v[9])
		d.fire=d.fire or v[10]>.5
		for i in 2:
			if v[11+i]>.5: drop_decoy(d,i)
	elif op==7 and v.size()>18 and v[0]>incoming:
		apply_snapshot(v)
# A 1.9.0 guest on the LAN shows this line in its message area, then sees the host leave.
func outdated(id):
	g.pilots.send(id,33,g.pilots.encode_text("Host has a newer Air build. Update to join."))
	pending[id]=mini(pending[id],Time.get_ticks_msec()+1200) if pending[id]>Time.get_ticks_msec()+1200 else pending[id]
func guest_aim(j,kind): return null if kind==0 else -j.basis.z
# Tell one guest that its shot landed. Reliable and only for the shooter.
func tell_hit(shooter,victim,part,big):
	for id in slots:
		if slots[id].jet==shooter: g.pilots.send(id,36,[g.actors.find(victim),part,float(big)])
# Tell one guest who killed it: the aircraft in the list, the range, and the weapon by name.
func tell_death(victim):
	var d=victim.get_meta("death")
	for id in slots:
		if slots[id].jet==victim: g.pilots.send(id,40,[d.by,d.range]+Array(g.pilots.encode_text(d.weapon)))
# What happened to a missile at or from this guest. Reliable, and only to that guest.
func tell_seeker(jet,what):
	for id in slots:
		if slots[id].jet==jet: g.pilots.send(id,39,[what])
func drop_decoy(d,i):
	if d.jet.stores.decoys[i]<=0 or d.signal[i]>0. or not d.jet.visible: return
	d.jet.stores.decoys[i]-=1
	d.signal[i]=g.arena.Seekers.WAIT-.1 # A little slack for uneven input arrival
	g.arena.seekers.pop(d.jet,i)
func tick_guest(d,dt):
	var j=d.jet
	var a=g.arena
	if j.deaths!=d.deaths:
		d.deaths=j.deaths
		d.lock=0.
	if not j.visible: return
	d.cool=maxf(0.,d.cool-dt)
	for i in 2: d.signal[i]-=dt
	var all=g.actors+a.sites
	var target=all[d.target] if d.target>=0 and d.target<all.size() else null
	var k=d.weapon
	var good=k in [1,2] and a.why(j,k,target)==""
	var need=a.lock_time(j,k)
	d.lock=minf(d.lock+dt,need) if good else 0.
	if d.fire and d.cool<=0 and (k in [0,3] or (good and d.lock>=need)) and a.shoot(j,k,target,guest_aim(j,k)):
		d.cool=a.pause(j,k)
		d.lock=0.
		remote_fire+=1
	d.fire=false
func wire(j):
	var b=j.hull.pack()
	return PackedFloat32Array([int(j.gear)|(int(j.brake)<<1)|(int(doors_open(j))<<2)|(j.frame_id<<3),b[0]|(b[1]<<8),b[2]|(b[3]<<8),b[4]|((roundi(j.surfaces.x*127.)+128)<<8),(roundi(j.surfaces.z*127.)+128)|(Codec.nozzles(j)<<8),j.heat+(2. if j.cooked else 0.),Codec.mind(j),j.stores.kit,j.stores.loaded])
func doors_open(j): return Codec.doors(j)
# Condition and airframe as the host sees them. The skin notices missing parts by itself.
func unwire(j,v,at,own):
	var bits=int(v[at])
	var id=mini(bits>>3,g.Jet.FRAMES.size()-1)
	if id!=j.frame_id: g.refit(j,id)
	var kit=j.stores.clean(j.frame,int(v[at+7]))
	if kit!=j.stores.kit:
		j.stores.fit(j.frame,j.hull,kit)
		j.skin.hang()
	var before=j.stores.counts()
	j.stores.loaded=int(v[at+8])&((1<<j.stores.rack.size())-1)
	if bits&4: j.stores.bay_open=.12
	for i in [1,2]:
		if own and joined and j.stores.count(i)<before[i] and not j.hull.crippled(): g.arena.say(j.stores.missile(i).title+"   /   LAUNCHED")
	var e=int(v[at+3])
	j.hull.unpack(PackedByteArray([int(v[at+1])&255,int(v[at+1])>>8,int(v[at+2])&255,int(v[at+2])>>8,e&255]),0)
	if own:
		if not room: adopt_heat(j,fmod(v[at+5],2.),v[at+5]>=2.)
		return
	j.set_meta("state",int(v[at+6])&15)
	# Show every flare and chaff drop once, counted by the host.
	var was=j.get_meta("spent",[0,0])
	for i in 2:
		var now=(int(v[at+6])>>(4+i*2))&3
		if joined and j.visible and j.has_meta("spent") and now!=was[i]: g.arena.spill(j,i)
		was[i]=now
	j.set_meta("spent",was)
	j.gear=bool(bits&1)
	j.brake=bool(bits&2)
	j.surfaces=Vector3(((e>>8)-128)/127.,0.,((int(v[at+4])&255)-128)/127.)
	j.nozzle=Codec.read_nozzles(int(v[at+4])>>8)
# The host decides overheating. Both ends run the same rule, so this only trims small drift. Near
# the switching points the guest is simply ahead of the host, and is left alone.
func adopt_heat(j,heat,cooked):
	j.heat=lerpf(j.heat,heat,.05)
	if cooked!=j.cooked and heat>j.REARM+.06 and heat<.94: j.cooked=cooked
func snapshot(id):
	var d=slots[id]
	var a=g.arena
	var threat=4*int(a.tactics.locks.get(d.jet,0))
	for shot in a.shots:
		if shot.target==d.jet and shot.kind in [1,2]:
			threat+=shot.kind
			break
	var list=nearest_shots(d.jet,a.shots.duplicate(),SHOTS)
	var shots=list.size()
	var v=PackedFloat32Array([frames,-1. if waiting else g.scenario,g.duration,g.actors.find(d.jet),g.actors.size(),d.lock,float(threat),shots])
	v.append_array(PackedFloat32Array([d.jet.stores.rounds[0],strain(d.jet),d.jet.stores.rounds[1],0.]+d.jet.stores.decoys))
	v.append(d.seq)
	for t in a.sites: v.append(t.get_meta("hp"))
	for j in g.actors:
		var p=j.position
		var q=j.quaternion
		var u=j.linear_velocity
		v.append_array(PackedFloat32Array([p.x,p.y,p.z,q.x,q.y,q.z,q.w,u.x,u.y,u.z,j.hp,j.kills,j.deaths,float(j.visible),j.demand(),a.cooldown.get(j,0.),float(j.get_meta("ai",false))])+wire(j))
	for i in shots:
		var s=list[i]
		var p=s.node.position
		var who=g.actors.find(s.owner)
		v.append_array(PackedFloat32Array([p.x,p.y,p.z,s.v.x,s.v.y,s.v.z,s.id&65535,s.w|(maxi(0,s.station)<<4)|((who if who>=0 else 15)<<8)|(int(s.target==d.jet)<<12)]))
	if relay: v.append_array(PackedFloat32Array([d.weapon,d.target]))
	send_to(id,7,v)
# What matters most to this pilot: missiles after them, then other missiles and bombs, then shells.
func nearest_shots(j,list,limit):
	if list.size()<=limit: return list
	var weight=func(s): return j.position.distance_squared_to(s.node.position)*(1. if s.kind==0 else .01)*(0. if s.target==j and s.kind!=0 else 1.)
	list.sort_custom(func(x,y): return weight.call(x)<weight.call(y))
	list.resize(limit)
	return list
# How far the most urgent missile's resistance is used up, 0 to 255.
func strain(j):
	var t=g.arena.seekers.threat(j,g.arena.shots)
	return roundi(t.share*255.) if t else 0
# How far to carry a snapshot forward before it is drawn.
func snapshot_age(v):
	var echo=int(v[14])
	if sent_ms.has(echo):
		var sample=clampf((Time.get_ticks_msec()-sent_ms[echo])*.001,0.,1.5)
		rtt=lerpf(rtt,sample,.15) if rtt>0 else sample
		sent_ms.erase(echo)
	var lag=clampf((frames-echo)/120.,0.,.35) if online else 0.
	host_clock_offset=minf(host_clock_offset+.0005,elapsed-v[1])
	return clampf(elapsed-v[1]-host_clock_offset+minf(lag,rtt*.5),0.,.42)
func apply_snapshot(v):
	var count=int(v[4])
	var seat=int(v[3])
	var shots=int(v[7])
	if count<2 or count>12 or seat<=0 or seat>=count or shots<0 or shots>SHOTS or v.size()!=18+STRIDE*count+SHOT*shots+(2 if relay else 0): return
	incoming=v[0]
	last=elapsed
	var a=g.arena
	while g.actors.size()<count:
		a.bot()
		replica(g.actors.back())
	var initial=not joined
	var age=snapshot_age(v)
	if initial:
		var other=g.actors[seat]
		g.actors[0]=other
		g.actors[seat]=g.player
		a.selected=other
	joined=true
	var was_waiting=waiting
	waiting=v[1]<0.
	g.scenario=maxf(0.,v[1])
	if was_waiting and not waiting and g.panel.visible: g.toggle()
	g.duration=v[2]
	a.ended=g.scenario>=g.duration
	a.keep_target()
	a.lock=minf(v[5],a.lock_time(g.player,a.weapon)) if not relay or (int(v[-2])==a.weapon and int(v[-1])==(g.actors+a.sites).find(a.selected)) else 0.
	a.enemy_lock=int(v[6])>>2
	a.targeted=a.enemy_lock>0
	g.player.stores.rounds=[int(v[8]),int(v[10])]
	meter=v[9]/255.
	for i in 2: a.decoys[i]=int(v[12+i])
	for i in 3:
		var site=a.sites[i]
		if not initial and not waiting and site.visible and v[15+i]<=0:
			a.burst(site.position,30,a.orange)
			g.audio.at("ground",site.position)
		site.visible=v[15+i]>0
	var offset=18
	for i in count:
		var j=g.actors[i]
		var p=Vector3(v[offset],v[offset+1],v[offset+2])
		var q=Quaternion(v[offset+3],v[offset+4],v[offset+5],v[offset+6])
		if not is_equal_approx(q.length_squared(),1.): return
		var u=Vector3(v[offset+7],v[offset+8],v[offset+9])
		p+=u*age
		var alive=v[offset+13]>.5
		j.set_meta("parked",not alive and v[offset+15]<=0.)
		if j.visible and not alive and not j.get_meta("parked"): a.breakup(j,p,u)
		j.hp=v[offset+10]
		if not alive: j.hull.reset()
		else: unwire(j,v,offset+17,i==seat)
		j.kills=int(v[offset+11])
		j.deaths=int(v[offset+12])
		j.callsign="VIPER "+str(i) if v[offset+16]>.5 else g.pilots.names.get(i,"RAVEN "+str(i+1))
		if i==seat: j.callsign=g.pilots.nick
		if i==seat:
			if not alive:
				j.freeze=true
				a.cooldown[j]=v[offset+15]
			elif initial or was_waiting or not j.visible or p.distance_to(j.position)>300.:
				# Initial sync, respawn or recovery after a large outage only.
				place(j,p,q,u)
			else:
				correct(j,p,u)
		else:
			j.throttle=v[offset+14]
			j.set_meta("ai",v[offset+16]>.5)
			if not j.visible: j.transform=Transform3D(Basis(q),p)
			observe(j,p,q,u,age)
		j.visible=alive
		if waiting: j.freeze=true
		offset+=STRIDE
	if room: return
	var list=[]
	for i in shots:
		var bits=int(v[offset+7])
		list.append([int(v[offset+6]),bits&15,(bits>>8)&15,Vector3(v[offset],v[offset+1],v[offset+2]),Vector3(v[offset+3],v[offset+4],v[offset+5]),(bits>>4)&15,bool(bits&4096)])
		offset+=SHOT
	take_shots(list,age)
var meter=0.
# The host's shots, seen by a guest. A missile starts on the very station it left and then follows
# the host. Smoke, flame and turning are drawn here and never sent.
func take_shots(list,ahead):
	var a=g.arena
	var seen={}
	for s in list:
		seen[s[0]]=true
		var pos=s[3]+s[4]*ahead
		if not tracers.has(s[0]): tracers[s[0]]=track(s,pos)
		var t=tracers[s[0]]
		t.v=s[4]
		t.goal=pos
		t.target=g.player if s[6] else null
	for key in tracers.keys():
		if key<0 or seen.has(key): continue
		if tracers[key].kind!=0: land(tracers[key])
		tracers[key].node.queue_free()
		tracers.erase(key)
func track(s,pos):
	var a=g.arena
	var m=a.Arsenal.get_one(s[1])
	var id=s[1] if m else 0
	var owner=g.actors[s[2]] if s[2]<g.actors.size() else null
	var gun=owner.stores.gun(s[5]&1) if owner and not m else null
	if not m and not gun: gun=a.Arsenal.SPARE_GUN
	if m and m.seeks() and owner: owner.stores.reveal()
	var out={"node":null,"gun":gun,"v":s[4],"kind":a.Arsenal.slot(id),"m":m,"life":0.,"trail":0.,"goal":pos,"drop":0.,"press":0.,"target":null,"owner":owner}
	if m and owner and s[5]<owner.frame.stations.size() and id==owner.stores.rack[s[5]] and owner.position.distance_to(pos)<220.:
		var turn=owner.basis.orthonormalized()
		out.node=a.bolt(owner.position+turn*owner.frame.stations[s[5]].at,s[4],id,false,turn)
		out.drop=a.drop_time(m,owner,s[5])
	else: out.node=a.bolt(pos,s[4],id,false,null,gun,m!=null or s[0]%gun.tracer_every==0)
	if m:
		if out.drop<=0.: a.ignite(out.node,m)
		if owner!=g.player: a.launch_sound(owner,pos,out.drop>0.,m)
	return out
# A missile or bomb left the host's list. It went off only if something was there to hit.
func land(s):
	var a=g.arena
	var at=s.node.position
	var low=at.y-g.terrain.ground(at.x,at.z)<45.
	if not low and s.m.blast<100. and not g.actors.any(func(j): return (j.visible or g.arena.cooldown.has(j)) and j.position.distance_to(at)<110.): return
	a.fx.explode(at,20. if s.m.blast>100. else 9.)
	g.audio.at("ground" if low or s.m.blast>100. else "burst",at)
func move_tracers(dt):
	var a=g.arena
	for key in tracers.keys():
		var s=tracers[key]
		var node=s.node
		s.life+=dt
		if s.kind==0 or (s.m and s.m.burn<=0.): s.v.y-=dt*(a.Shot.FALL if s.kind==0 else a.TUNE.bomb_gravity)
		var from=node.position
		node.position+=s.v*dt
		if key>=0:
			s.goal+=s.v*dt
			node.position=node.position.lerp(s.goal,.25)
			if s.kind==0: a.point(node,s.v)
			else:
				a.swing(node,s.v,dt,s.life<s.drop and s.m.burn>0.)
				if s.life>=s.drop:
					if not node.has_meta("lit"):
						a.ignite(node,s.m)
						a.launch_sound(s.owner,node.position,false,s.m)
					a.smoke_line(from,s.v,s.m,s.life-s.drop)
			continue
		var done=s.life>s.gun.life or node.position.y<=g.terrain.ground(node.position.x,node.position.z)
		for j in g.actors:
			if done or j==g.player or not j.visible: continue
			if from.distance_squared_to(j.position)>40000.: continue
			var inv=j.transform.affine_inverse()
			done=a.Shot.strike(j.frame.boxes,inv*(from+j.linear_velocity*dt),inv*node.position,2.6)>=0
		if done:
			if s.life<=s.gun.life: strike(node.position,s)
			node.queue_free()
			tracers.erase(key)
# The guest's own shells burst where it saw them land. The host alone decides the damage.
func strike(at,s):
	for j in g.actors:
		if j!=g.player and j.visible and j.position.distance_squared_to(at)<1600.:
			g.arena.strike_mark(at,j.linear_velocity,s.gun,true)
			return
	g.arena.strike_mark(Vector3(at.x,maxf(at.y,g.terrain.ground(at.x,at.z)),at.z),Vector3.ZERO,s.gun,false)
# The missile warning of a guest: its own copies of the missiles and the host's meter.
func watch():
	var a=g.arena
	var t=a.seekers.threat(g.player,tracers.values()) if g.player.visible else null
	if t: t.share=meter
	a.alarm(t)
# Remote jets do not run physics here. Fill in the few values that sound, effects and the HUD read.
func drift(j,dt):
	var v=j.linear_velocity
	var air=j.basis.transposed()*v
	j.speed=v.length()
	j.aoa=atan2(-air.y,maxf(1.,-air.z))
	j.boost=j.throttle>1. and j.hull.power()>0.
	j.spool=lerpf(maxf(0.,j.spool),minf(j.throttle,1.)+maxf(0.,j.throttle-1.)*j.frame.afterburner,1.-exp(-dt*3.))
	j.gear_out=move_toward(j.gear_out,1. if j.gear and not j.hull.gear_broken() else 0.,dt*.8)
	if not room: j.accel=j.accel.lerp((v-j.previous_velocity)/dt,1.-exp(-dt*4.))
	j.previous_velocity=v
	j.gs=(j.accel+Vector3.UP*9.81).dot(j.basis.y)/9.81
	j.set_meta("damp",g.weather.bank(j.position,g.scenario))
	j.stores.doors(dt)
	g.arena.glow(j)
func place(j,p,q,u):
	j.position=p
	j.quaternion=q
	j.linear_velocity=u
	j.angular_velocity=Vector3.ZERO
	j.clear_impact()
	g.arena.cooldown.erase(j)
	j.freeze=false
	j.reset_physics_interpolation()
	g.pilot.spawn_reset(j)
func correct(j,p,u):
	j.sync_error=p-j.position
	j.sync_velocity=u
	j.sync_time=.1
func observe(j,p,q,u,_age): state[j]=[p,q,u]
func request(what):
	var a=g.arena
	match what:
		"weapon","target","guns": a.handle(what)
		"fire":
			if a.weapon==0:
				if not g.player.visible: return
				for i in g.player.stores.picks():
					if not g.player.stores.trigger(i): continue
					input[0]=1.
					g.audio.gun(g.player,g.player.stores.gun(i))
			elif a.delay<=0. and (a.weapon not in [1,2] or a.seeker_reason()=="") and a.lock>=a.lock_time(g.player,a.weapon) and a.ammo[a.weapon]>0:
				input[0]=1.
				if a.weapon!=3: repeat[0]=3
				a.delay=a.pause(g.player,a.weapon)
				fire_sound(g.player,a.weapon)
		"flare","chaff":
			var i=0 if what=="flare" else 1
			if a.decoys[i]<=0 or a.signal_time[i]>0. or not g.player.visible: return
			a.signal_time[i]=a.Seekers.WAIT
			input[1+i]=1.
			repeat[1+i]=3
			a.spill(g.player,i)
func fire_sound(p,k):
	var a=g.arena
	a.launch_sound(p,p.position,a.drop_time(p.stores.missile(k),p,p.stores.next(k))>0.,p.stores.missile(k))
func tick(dt):
	frames+=1
	elapsed+=dt
	network(dt)
	if server:
		for id in slots.keys():
			if elapsed-slots[id].seen>9.:
				if lan: lan.disconnect_peer(id)
				disconnected(id)
				continue
			if waiting: slots[id].fire=false
			if not waiting and not g.arena.ended: tick_guest(slots[id],dt)
			if frames%2==0: snapshot(id)
	else:
		var p=g.player
		var a=g.arena
		move_tracers(dt)
		watch()
		p.stores.doors(dt)
		a.update_alerts(dt)
		a.delay=maxf(0.,a.delay-dt)
		a.vis=g.weather.bank(p.position,g.scenario)
		g.weather.shove(p,g.scenario)
		a.glow(p)
		if frames%2==0 or input.has(1.):
			var t=(g.actors+a.sites).find(a.selected)
			sent_ms[frames]=Time.get_ticks_msec()
			if sent_ms.size()>80: sent_ms.erase(sent_ms.keys()[0])
			var aim=p.aim if p.instructor else Vector3.ZERO
			send_to(1,5,PackedFloat32Array([frames,aim.x,aim.y,aim.z,p.manual.x,p.manual.y,p.manual.z,p.throttle,a.weapon,t]+input+[float(int(p.limiter)|(int(p.gear)<<1)|(int(p.brake)<<2)|(p.switches()<<3))]))
			# Packets can get lost. A single press goes out four times, and the host's own pauses keep
			# it from counting twice.
			for i in 3:
				input[i]=0.
				if repeat[i]>0 and (i or a.weapon in [1,2]): input[i]=1.
				repeat[i]=maxi(0,repeat[i]-1)
		for j in state:
			var s=state[j]
			var dest=s[0]+s[2]*minf(elapsed-last,.14)
			j.position=j.position.lerp(dest,1.-exp(-dt*lerpf(26.,13.,clampf(jitter*.04,0.,1.))))
			j.quaternion=j.quaternion.slerp(s[1],1.-exp(-dt*lerpf(26.,13.,clampf(jitter*.04,0.,1.))))
			j.linear_velocity=s[2]
			drift(j,dt)
		if waiting: g.player.freeze=true
		if elapsed-last>5.: status="NO SNAPSHOTS"
	if joined and (not relay or relay.direct.ready) and (server or elapsed-last<5.):
		status=("LOBBY   /   " if waiting else "")+(relay.direct.describe() if relay else "LAN")+"   /   "+("HOST" if server else "GUEST")
