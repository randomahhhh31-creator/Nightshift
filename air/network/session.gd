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
# brake, airframe), four bytes of parts, flags with elevator, aileron, afterburner heat (plus 2 when
# overheated), and the AI state with the decoy counters.
const STRIDE=24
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
var visuals=[]
var input=[0.,0.,0.]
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
	g.player.tune=g.Jet.DEFAULT.duplicate()
	g.free_flight=false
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
	slots[id]={"jet":j,"seen":elapsed,"seq":-1,"weapon":0,"target":0,"lock":0.,"ammo":g.arena.loadout(j),"cool":0.,"decoys":[10,10],"signal":[0.,0.],"input":Vector3.ZERO,"fire":false,"request":[0,0],"deaths":j.deaths}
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
			if not is_finite(list[0]) or list[0] not in [5.,7.,30.,31.,32.,33.,36.,37.,38.,39.]: continue
			receive(peer,int(list[0]),list.slice(1))
func receive(id,op,v):
	
	for x in v:
		if not is_finite(x) or absf(x)>10000000.: return
	if relay and op in [5,7]:
		var now=Time.get_ticks_msec()
		if prev_arrival>0: jitter=lerpf(jitter,minf(100.,absf(now-prev_arrival-33.33)),.08)
		prev_arrival=now
	if op in [30,31,32,33,36,37,38,39]:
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
func guest_aim(j,target,kind): return g.arena.Shot.assist(j,target) if kind==0 else -j.basis.z
# Tell one guest that its shot landed. Reliable and only for the shooter.
func tell_hit(shooter,victim,part,big):
	for id in slots:
		if slots[id].jet==shooter: g.pilots.send(id,36,[g.actors.find(victim),part,float(big)])
# What happened to a missile at or from this guest. Reliable, and only to that guest.
func tell_seeker(jet,what):
	for id in slots:
		if slots[id].jet==jet: g.pilots.send(id,39,[what])
func drop_decoy(d,i):
	if d.decoys[i]<=0 or d.signal[i]>0. or not d.jet.visible: return
	d.decoys[i]-=1
	d.signal[i]=g.arena.Seekers.WAIT-.1 # A little slack for uneven input arrival
	g.arena.seekers.pop(d.jet,i)
func tick_guest(d,dt):
	var j=d.jet
	var a=g.arena
	if j.deaths!=d.deaths:
		d.deaths=j.deaths
		d.ammo=g.arena.loadout(j)
		d.decoys=[10,10]
		d.lock=0.
	if not j.visible: return
	d.cool=maxf(0.,d.cool-dt)
	for i in 2: d.signal[i]-=dt
	var all=g.actors+a.sites
	var target=all[d.target] if d.target>=0 and d.target<all.size() else null
	var k=d.weapon
	var dir=guest_aim(j,target,k)
	var good=target is RigidBody3D and target!=j and target.visible and j.position.distance_to(target.position)<a.REACH[k] and dir.dot(j.position.direction_to(target.position))>.87
	if k==1: good=good and g.weather.bank(j.position,g.scenario)<.7
	d.lock=minf(d.lock+dt,a.LOCK[k]) if good else 0.
	if d.fire and d.cool<=0 and d.ammo[k]>0 and (k in [0,3] or (good and d.lock>=a.LOCK[k])):
		a.launch(j,k,target,dir)
		d.cool=a.DELAY[k]
		d.ammo[k]-=1
		d.lock=0.
		remote_fire+=1
	d.fire=false
func wire(j):
	var b=j.hull.pack()
	return PackedFloat32Array([int(j.gear)|(int(j.brake)<<1)|(j.frame_id<<2),b[0]|(b[1]<<8),b[2]|(b[3]<<8),b[4]|((roundi(j.surfaces.x*127.)+128)<<8),roundi(j.surfaces.z*127.),j.heat+(2. if j.cooked else 0.),Codec.mind(j)])
# Condition and airframe as the host sees them. The skin notices missing parts by itself.
func unwire(j,v,at,own):
	var bits=int(v[at])
	var id=mini(bits>>2,g.Jet.FRAMES.size()-1)
	if id!=j.frame_id: g.refit(j,id)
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
	j.surfaces=Vector3(((e>>8)-128)/127.,0.,v[at+4]/127.)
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
	var shots=mini(10,a.shots.size())
	var v=PackedFloat32Array([frames,-1. if waiting else g.scenario,g.duration,g.actors.find(d.jet),g.actors.size(),d.lock,float(threat),shots])
	v.append_array(PackedFloat32Array(d.ammo+d.decoys))
	v.append(d.seq)
	for t in a.sites: v.append(t.get_meta("hp"))
	for j in g.actors:
		var p=j.position
		var q=j.quaternion
		var u=j.linear_velocity
		v.append_array(PackedFloat32Array([p.x,p.y,p.z,q.x,q.y,q.z,q.w,u.x,u.y,u.z,j.hp,j.kills,j.deaths,float(j.visible),j.demand(),a.cooldown.get(j,0.),float(j.get_meta("ai",false))])+wire(j))
	for i in shots:
		var s=a.shots[i]
		var p=s.node.position
		v.append_array(PackedFloat32Array([p.x,p.y,p.z,s.kind]))
	if relay: v.append_array(PackedFloat32Array([d.weapon,d.target]))
	send_to(id,7,v)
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
	if count<2 or count>12 or seat<=0 or seat>=count or shots<0 or shots>10 or v.size()!=18+STRIDE*count+4*shots+(2 if relay else 0): return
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
	if not is_instance_valid(a.selected) or not a.selected.visible: a.cycle()
	a.lock=minf(v[5],a.LOCK[a.weapon]) if not relay or (int(v[-2])==a.weapon and int(v[-1])==(g.actors+a.sites).find(a.selected)) else 0.
	a.enemy_lock=int(v[6])>>2
	a.targeted=a.enemy_lock>0
	a.missile_type=int(v[6])%4
	a.danger=a.missile_type>0
	for i in 4:
		if not initial and a.ammo[i]>int(v[8+i]) and i in [1,2]: a.say(a.LABEL[i]+"   /   LAUNCHED")
		a.ammo[i]=int(v[8+i])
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
	while visuals.size()<shots: visuals.append(a.bolt(Vector3.ZERO,Vector3.FORWARD,0))
	for i in visuals.size():
		visuals[i].visible=i<shots
		if i<shots:
			visuals[i].position=Vector3(v[offset],v[offset+1],v[offset+2])
			offset+=4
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
		"weapon","target": a.handle(what)
		"fire":
			if a.delay<=0. and (a.weapon not in [1,2] or a.seeker_reason()=="") and a.lock>=a.LOCK[a.weapon] and a.ammo[a.weapon]>0:
				input[0]=1.
				a.delay=a.DELAY[a.weapon]
				g.audio.play_fx("gun" if a.weapon==0 else "launch")
		"flare","chaff":
			var i=0 if what=="flare" else 1
			if a.decoys[i]<=0 or a.signal_time[i]>0. or not g.player.visible: return
			a.signal_time[i]=a.Seekers.WAIT
			input[1+i]=1.
			a.spill(g.player,i)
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
			send_to(1,5,PackedFloat32Array([frames,aim.x,aim.y,aim.z,p.manual.x,p.manual.y,p.manual.z,p.throttle,a.weapon,t]+input+[float(int(p.limiter)|(int(p.gear)<<1)|(int(p.brake)<<2))]))
			input=[0.,0.,0.]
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
