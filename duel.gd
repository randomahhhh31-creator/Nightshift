extends Node
# Online rooms use outbound WebSockets. Direct ENet remains available for LAN.
const PORT=31846
const Guard=preload("res://net_guard.gd")
const Config=preload("res://p2p/config.gd")
var attempts=Guard.new()
var rpc_limit=Guard.new()
var expires_at=0
var connect_ms=0
var warning:ConfirmationDialog
# Phones send fingers and no mouse (project.godot), but the buttons of a dialog only listen to a mouse. While
# one is open, fingers count as a mouse too. The buttons are also made big enough to hit.
func present():
	warning.add_theme_constant_override("buttons_min_height",72)
	warning.add_theme_constant_override("buttons_min_width",220)
	warning.add_theme_constant_override("buttons_separation",40)
	for b in [warning.get_ok_button(),warning.get_cancel_button()]: b.add_theme_font_size_override("font_size",22)
	warning.get_label().add_theme_font_size_override("font_size",20)
	var fingers=Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch=true
	warning.tree_exited.connect(func(): Input.emulate_mouse_from_touch=fingers)
	warning.popup_centered()
func asking(): return is_instance_valid(warning) and not warning.is_queued_for_deletion()
func dismiss(): if asking(): warning.queue_free()
func confirm_direct(host):
	if is_instance_valid(warning): return
	warning=ConfirmationDialog.new()
	warning.title="Trusted duel only"
	warning.dialog_text="Direct UDP shares your public IP with the other driver.\nOnly continue with someone you trust.\nUse HOST 12 for relay-only play, even with two drivers."
	warning.ok_button_text="Share IP and connect"
	add_child(warning)
	var original=code
	warning.canceled.connect(warning.queue_free)
	warning.confirmed.connect(func():
		warning.queue_free()
		if panel and not peer and not relay and original==code: connect_room(host,false,true))
	present()

var game
var peer
var server=false
var active=false
var panel=false
var entry=false
var code=""
var message=""
var nonce=0
var opponent=0
var addresses=[]
var selected=0
var remote_model=0
var host_model=0
var elapsed=0.
var deadline=0.
var frames=0
var ack=0
var stats=preload("res://net_stats.gd").new()
var test_loopback=false
var motion=preload("res://guest_motion.gd").new()
var last_input=Vector3.ZERO
var old_laps=0
var old_rivals=0

const AXLES=["travel","stroke_rate","tire_force","axle_load","spin","wheel_angle"]
var relay
var grid
var ready_online=false
var idle=0.
var retry=0.
var username="Driver"
var names=["Host","Guest"]
var raw_names=[]
var bots=0
var circuit=0
var rounds=1
var remote_auto=true
var messages=[]
var notice_until=0
var round_id=0
var final_received=false
var repeat_final=0.
var recorded_lap=0
func record_lap():
	var p=game.sim.player
	if p.lap<=recorded_lap or p.split<10.: return
	recorded_lap=p.lap
	if not game.best or p.split<game.best:
		game.best=p.split
		game.store.set_value("time",game.record_key(),game.best)
		game.store.save("user://touring.cfg")
var last_chat=-1000

func clean(value,limit):
	var result=""
	for ch in value:
		var u=ch.unicode_at(0)
		if u>=32 and u!=127 and not (u>=0x200b and u<=0x200f) and not (u>=0x2028 and u<=0x202e) and not (u>=0x2066 and u<=0x2069):
			result+=ch
		if result.length()>=limit: break
	return result.strip_edges()
func encode_text(value):
	return Array(value.to_utf8_buffer())
func decode_text(data,limit):
	if data.size()>limit*4: return ""
	var bytes=PackedByteArray()
	for x in data:
		if x<0 or x>255: return ""
		bytes.append(int(x))
	return clean(bytes.get_string_from_utf8(),limit)
func driver(id):
	if grid:
		if id<names.size(): return names[id]
		id=id-names.size()+2
	if id<2: return names[id]
	return "AI · "+["NOVA","KAI","JET","IRIS","REX","MIRA","ASH","ECHO","RIO","LEX","AYA","ZERO"][id-2]
func transmit(op,values):
	if relay: relay.send(op,values)
	elif peer and opponent: control.rpc_id(opponent,op,PackedFloat32Array(values))
@rpc("any_peer","call_remote","reliable")
func control(op:int,v:PackedFloat32Array):
	if not rpc_limit.allow(120,64) or v.size()>512: return
	if not active:
		if server or sender()!=1 or op!=13: return
	elif sender()!=opponent: return
	if op not in [2,9,13,14,15,16]: return
	for x in v:
		if not is_finite(x) or absf(x)>100000000.: return
	handle(op,v)
func post(value):
	var line=clean(value,100)
	if not active or line.is_empty(): return
	if grid:
		grid.chat(grid.slot,line)
		return
	transmit(14,encode_text(line))
	log_line(0 if server else 1,line)
func log_line(id,line):
	if line.is_empty(): return
	messages.append([id,line])
	if messages.size()>40: messages.pop_front()
	notice_until=Time.get_ticks_msec()+5500
func config():
	return [circuit,rounds,bots,host_model,round_id]+encode_text(username)
func advertise():
	if grid:
		grid.roster()
		return
	transmit(13,config())
func probe(op,id):
	if grid:
		if grid.ids.size()<2: return false
		return grid.send(41,[id])
	if relay: return relay.send(op,[id],true)
	elif peer and opponent:
		return rpc_id(opponent,"measure",op,id)==OK
	return false
@rpc("any_peer","call_remote","unreliable",3)
func measure(op:int,id:int):
	if rpc_limit.allow(120,64) and active and sender()==opponent and op in [20,21]: handle(op,[id])
func is_direct(): return relay and "seats" in relay
func enter_room():
	stats=preload("res://p2p_stats.gd").new() if is_direct() else preload("res://net_stats.gd").new()
	if peer or relay: stats.start(server)
	if relay and not grid: relay.direct.start(test_loopback)
	old_laps=game.laps
	old_rivals=game.rivals
	active=true
	panel=false
	deadline=0.
	game.touch.clear()
	raw_names=names.duplicate()
	if not grid: update_name(0,raw_names[0])
func rename_driver(nick):
	username=nick
	if active and grid:
		if server: grid.rename(0,nick)
		else: grid.send(44,encode_text(nick))
		return
	if active:
		update_name(0 if server else 1,nick)
		transmit(15,encode_text(nick))
func update_name(id,nick):
	raw_names[id]=nick
	names=raw_names.duplicate()
	if names[0].to_lower()==names[1].to_lower():
		names[0]+=" · H"
		names[1]+=" · G"
	if game.sim:
		for c in game.sim.cars.slice(0,2):
			var tag=c.node.get_node_or_null("DriverTag")
			if tag: tag.text=driver(c.id)
func launch():
	if not server or not active or game.mode not in ["menu","finish"]: return
	if relay and not grid and not relay.direct.ready:
		message="Waiting for UDP. Try LAN or another connection."
		return
	if grid:
		grid.launch()
		return
	round_id+=1
	transmit(2,config())
	begin(rounds)
func return_room():
	if not active: return
	if server and grid:
		grid.send(45,[round_id])
		for id in grid.quit_ids.keys(): grid.remove(id)
		grid.quit_ids.clear()
	elif server: transmit(16,[round_id])
	game.menu()
	deadline=0.
	game.social.options=false
	game.touch.clear()
func create_bus(): return preload("res://room_relay.gd").new()
func create_room(): return preload("res://p2p/room.gd").new()
# Codes name their transport: FD12 direct grid, FA12 relay grid, anything else the 1.8.0 duel.
func open_direct(as_host):
	if not Config.notice_seen() and DisplayServer.get_name()!="headless":
		direct_notice(as_host)
		return
	connect_ms=Time.get_ticks_msec()
	expires_at=connect_ms+600000
	server=as_host
	entry=false
	if server: code="FD12"+Crypto.new().generate_random_bytes(10).hex_encode().to_upper()
	ready_online=false
	deadline=0.
	relay=create_room()
	relay.open("racing",code,server)
	grid=preload("res://p2p_grid.gd").new()
	grid.open(self)
	message=relay.message
func direct_notice(as_host):
	if is_instance_valid(warning): return
	warning=ConfirmationDialog.new()
	warning.title="Playing online"
	warning.dialog_text=Config.NOTICE
	warning.dialog_autowrap=true
	warning.min_size=Vector2i(620,300)
	warning.ok_button_text="OK, got it"
	add_child(warning)
	var original=code
	warning.canceled.connect(warning.queue_free)
	warning.confirmed.connect(func():
		warning.queue_free()
		Config.mark_notice()
		if not peer and not relay and original==code: open_direct(as_host))
	present()
func connect_room(as_host,large=false,consent=false):
	if (as_host and not Config.legacy() and not test_loopback) or (not as_host and code.begins_with("FD12")):
		open_direct(as_host)
		return
	var protected_room=large if as_host else code.begins_with("FA12")
	if not protected_room and not consent and not test_loopback:
		confirm_direct(as_host)
		return
	connect_ms=Time.get_ticks_msec()
	expires_at=connect_ms+600000
	server=as_host
	entry=false
	if server:
		code=Crypto.new().generate_random_bytes(12).hex_encode().to_upper()
		if large: code="FA12"+code.right(20)
		elif code.begins_with("FA12"): code="B"+code.right(23)
	relay=create_bus()
	ready_online=false
	deadline=20.
	idle=0.
	retry=0.
	message="Connecting to online relay..."
	relay.direct_allowed=not protected_room
	relay.start(code,server)
	if code.begins_with("FA12"):
		grid=preload("res://grid_room.gd").new()
		grid.open(self)
func poll_room(dt):
	relay.poll(dt)
	if active:
		relay.direct.poll(dt,relay)
		if game.mode=="menu": message=relay.direct.describe()
	if relay.error!="":
		shutdown(relay.error)
		return
	if not relay.online: return
	if not ready_online:
		ready_online=true
		message="Waiting for a driver" if server else "Joining room..."
		deadline=0. if server else 18.
	idle+=dt
	if server and active and game.mode=="finish" and not final_received:
		repeat_final-=dt
		if repeat_final<=0.:
			send_state(game.sim,true)
			repeat_final=1.
	retry-=dt
	if retry<=0.:
		retry=1.
		if not active:
			if not server: relay.send(1,[game.choice,int(game.automatic)]+encode_text(username))
		elif game.mode=="count" and game.countdown>10.:
			if server: relay.send(2,config())
			else: relay.send(3,[round_id])
		elif game.mode=="menu" and server: advertise()
		else: relay.send(11)
	if active and game.mode=="race" and not relay.direct.ready and relay.direct.elapsed-relay.direct.last_echo>8.:
		shutdown("UDP interrupted. Reconnect to resume testing.")
		return
	if active and idle>14.:
		failed()
		return
	# A burst of obsolete snapshots should cost one replay, not one per packet.
	var latest=-1
	for i in relay.packets.size():
		if relay.packets[i][0]==7: latest=i
	var index=-1
	while relay and relay.packets.size():
		var packet=relay.packets.pop_front()
		index+=1
		if packet[0]==7 and index!=latest:
			stats.skipped+=1
			continue
		handle(packet[0],packet[1])
var damage_sent={}
func send_state(sim,final):
	var data=PackedFloat32Array([sim.clock,ack,round_id])
	data.append_array(pack(sim.cars[0]))
	data.append_array(pack(sim.cars[1]))
	for c in sim.cars.slice(0,2):
		var details=pack_damage(c)
		if relay and not final:
			if damage_sent.get(c.id)!=[round_id,c.damage_version] and relay.send(8,details):
				damage_sent[c.id]=[round_id,c.damage_version]
			details=details.slice(0,10)
			details[1]=-1.
		data.append(details.size())
		data.append_array(details)
	for c in sim.cars.slice(2):
		for k in BOT_FIELDS: data.append(float(c.get(k)))
	if relay:
		if final and relay.direct.ready and data.size()<=286: relay.send(9,data,true)
		relay.send(9 if final else 7,data,not final)
	elif final: transmit(9,data)
	else: state.rpc_id(opponent,data)
const BOT_FIELDS=["d","x","v","lateral","steering","drift","twist","braking","lap","place","finish"]
@rpc("authority","call_remote","unreliable_ordered",2)
func state(data:PackedFloat32Array):
	if not active or data.size()>512 or not rpc_limit.allow(120,64): return
	for x in data:
		if not is_finite(x) or absf(x)>100000000.: return
	handle(7,data)
func pack_damage(c):
	var data=[c.id,c.damage_version]
	for v in [c.wear,c.wheel_damage]:
		for i in 4: data.append(v[i])
	for j in c.dents.size():
		for i in 3: data.append(c.dents[j][i])
		for i in 4: data.append(c.strikes[j][i])
	return PackedFloat32Array(data)
func handle(op,v):
	idle=0.
	var n=v.size()
	if active and op==25 and relay and n==1:
		stats.acked=clampi(int(v[0]),stats.acked,relay.seq)
		return
	if active and op==22 and relay:
		relay.direct.candidate(v)
		return
	if active and op in [20,21] and n==1:
		if op==20: probe(21,int(v[0]))
		else: stats.pong(int(v[0]))
		return
	if op==10:
		shutdown("Other driver left the room.")
		return
	if active and op==15:
		var nick=decode_text(v,12)
		if nick: update_name(1 if server else 0,nick)
		return
	if active and op==17 and server and n==1 and v[0]==round_id:
		final_received=true
		return
	if not server and op==9 and active and game.mode=="finish" and n>=3 and v[2]==round_id:
		if relay: relay.send(17,[round_id])
		return
	if active and op==14:
		if Time.get_ticks_msec()-last_chat>=150:
			last_chat=Time.get_ticks_msec()
			log_line(1 if server else 0,decode_text(v,100))
		return
	if server:
		if op==1 and not active and n>2 and v[0]>=0 and v[0]<=3:
			hello(0,int(v[0]),v[1]>.5,decode_text(v.slice(2),12))
		elif active and game.mode in ["race","count"]:
			if n==0 or v[-1]!=round_id: return
			if op==3 and game.mode=="count":
				if game.countdown>10.: loaded()
				else: relay.send(4,[game.countdown,round_id])
			elif op==12 and n==2 and game.mode=="count":
				last_input=Vector3(0,clampf(v[0],0.,1.),0)
				elapsed=0.
			elif op==5 and n==5: drive(round_id,int(v[0]),Vector3(v[1],v[2],v[3]))
			elif op==6 and n==2: command(int(v[0]))
		return
	if op==16 and active and n==1 and v[0]==round_id:
		return_room()
	elif n>5 and (op==2 or (op==13 and game.mode in ["menu","finish"])):
		if v[0]<0 or v[0]>=game.Course.NAMES.size() or v[1]<1 or v[1]>5 or v[2]<0 or v[2]>12 or v[3]<0 or v[3]>3: return
		if op==2 and v[4]<=round_id: return
		circuit=int(v[0])
		rounds=int(v[1])
		bots=int(v[2])
		host_model=int(v[3])
		if not active:
			opponent=1
			remote_model=game.choice
			names=[decode_text(v.slice(5),12),username]
			enter_room()
		if op==2:
			round_id=int(v[4])
			begin(rounds)
			if relay: relay.send(3,[round_id])
			else: loaded.rpc_id(1)
	elif active and game.mode in ["count","race"]:
		if op==4 and n==2 and v[1]==round_id and game.mode=="count" and game.countdown>10.:
			go()
			game.countdown=clampf(v[0],0.,3.)
		elif op in [7,9] and n>=24+2*(BODY.size()+ENGINE.size()+20):
			if v[2]!=round_id or (op==7 and v[0]<=motion.last_stamp):
				stats.stale+=1
				return
			var mid=3+BODY.size()+ENGINE.size()+20
			var a=v.slice(3,mid)
			var end=2*mid-3
			var b=v.slice(mid,end)
			for i in 2:
				if end>=n: return
				var length=int(v[end])
				end+=1
				if length<10 or end+length>n: return
				if v[end+1]>game.sim.cars[i].damage_version: handle(8,v.slice(end,end+length))
				end+=length
			if n-end!=bots*BOT_FIELDS.size(): return
			stats.mark()
			motion.before_snapshot(game.sim)
			for bot in game.sim.cars.slice(2):
				for k in BOT_FIELDS:
					bot.set(k,type_convert(v[end],typeof(bot.get(k))))
					end+=1
			for car in [a,b]:
				var gear=int(car[BODY.size()+3])
				if gear==0 or gear< -1 or gear>6: return
			if game.mode=="count":
				deadline=0.
				game.mode="race"
			unpack(game.sim.cars[0],a)
			unpack(game.sim.cars[1],b)
			motion.reconcile(game.sim,v[0],op==9)
			record_lap()
			stats.peak=maxf(stats.peak,motion.correction)
			if op==9:
				game.social.options=false
				game.mode="finish"
				if relay: relay.send(17,[round_id])
		elif op==8 and not server and n>=10 and n<=94 and (n-10)%7==0:
			var hits=[]
			var marks=[]
			for i in range(10,n,7):
				hits.append(Vector3(v[i],v[i+1],v[i+2]))
				marks.append(Vector4(v[i+3],v[i+4],v[i+5],v[i+6]))
			damage(int(v[0]),hits,marks,Vector4(v[2],v[3],v[4],v[5]),Vector4(v[6],v[7],v[8],v[9]),minf(20.,hits[-1].z*36.) if hits else 0.)
			if v[0] in [0.,1.]: game.sim.cars[int(v[0])].damage_version=int(v[1])
func sender():
	return 2 if relay else multiplayer.get_remote_sender_id()
func _ready():
	game=get_parent()
	multiplayer.connected_to_server.connect(connected)
	multiplayer.connection_failed.connect(schedule_failure)
	multiplayer.server_disconnected.connect(schedule_failure)
	multiplayer.peer_disconnected.connect(departed)
	multiplayer.peer_connected.connect(arrived)

func shutdown(reason=""):
	damage_sent.clear()
	stats.log_file=null
	if grid:
		if game.social is RefCounted and "board" in game.social: game.social.board.shown=false
		grid.send(10)
		grid=null
	if relay:
		relay.close()
		relay=null
	motion=preload("res://guest_motion.gd").new()
	if peer:
		multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
		peer.close()
		peer=null
	if active:
		game.menu()
		game.rivals=old_rivals
		game.laps=old_laps
	active=false
	game.social.close()
	game.social.options=false
	messages.clear()
	notice_until=0
	round_id=0
	opponent=0
	message=reason
	panel=reason!=""
	entry=false
	code=""
	deadline=0.
func failed(): shutdown("Connection lost. Check the network and host code.")
# ENet still owns the peer during its disconnect signal. Close it after poll
# returns, ignoring duplicate signals and callbacks from previous rooms.
func schedule_failure():
	if peer: finish_disconnect.call_deferred(peer)
func finish_disconnect(disconnected_peer):
	if peer==disconnected_peer: failed()
func departed(id):
	if id==opponent: schedule_failure()
func arrived(id):
	if server and not opponent:
		if not attempts.allow(1,4) or not Guard.local_ip(peer.get_peer(id).get_remote_address()):
			peer.disconnect_peer(id)
			return
		deadline=6.
func _process(dt):
	if peer and peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED:
		schedule_failure()
		return
	if server and (relay or peer) and not active and Time.get_ticks_msec()>expires_at:
		shutdown("Invite expired. Create a fresh room.")
		return
	var t=Time.get_ticks_usec()
	if grid: grid.poll(dt)
	elif relay: poll_room(dt)
	if active and (relay or peer):
		stats.cpu=maxi(stats.cpu,Time.get_ticks_usec()-t)
		stats.tick(self,dt)
	if server and peer and not opponent and deadline>0. and deadline<=dt:
		for id in multiplayer.get_peers(): peer.disconnect_peer(id)
		deadline=0.
	if deadline>0.:
		deadline-=dt
		if deadline<=0.: failed()
func list_ips():
	addresses=Guard.interfaces()
	selected=0
func invite(ip):
	var result=""
	for part in ip.split("."): result+="%02X"%int(part)
	return result+"%08X"%nonce
func host(index=0):
	list_ips()
	selected=index%addresses.size()
	connect_ms=Time.get_ticks_msec()
	expires_at=connect_ms+600000
	server=true
	peer=ENetMultiplayerPeer.new()
	peer.set_bind_ip(addresses[selected])
	if peer.create_server(PORT,1)!=OK:
		shutdown("UDP 31846 unavailable. Close any other room.")
		return
	multiplayer.multiplayer_peer=peer
	nonce=Crypto.new().generate_random_bytes(4).decode_u32(0)
	code=invite(addresses[selected])
	message="Waiting for a driver"
func join():
	if code.length()==24 and code.is_valid_hex_number():
		connect_room(false)
		return
	if code.length()!=16 or not code.is_valid_hex_number():
		message="Check the code and try again."
		return
	var ip=PackedStringArray()
	for i in 4: ip.append(str(code.substr(i*2,2).hex_to_int()))
	if not Guard.local_ip(".".join(ip)):
		message="LAN requires a private IPv4 address."
		return
	connect_ms=Time.get_ticks_msec()
	nonce=code.right(8).hex_to_int()
	server=false
	entry=false
	peer=ENetMultiplayerPeer.new()
	if peer.create_client(".".join(ip),PORT)!=OK:
		shutdown("Could not open connection.")
		return
	multiplayer.multiplayer_peer=peer
	message="Connecting..."
	deadline=12.
func connected():
	hello.rpc_id(1,nonce,game.choice,game.automatic,username)
@rpc("any_peer","call_remote","reliable")
func hello(key:int,model:int,auto:bool,nick:String):
	if not server or opponent or not peer and not relay: return
	var id=sender()
	if Time.get_ticks_msec()>expires_at or nick.length()>64 or (not relay and key!=nonce) or model<0 or model>3:
		if not peer: return
		peer.disconnect_peer(id)
		deadline=0.
		return
	opponent=id
	host_model=game.choice
	remote_model=model
	remote_auto=auto
	circuit=game.track_id
	rounds=game.laps
	bots=0
	names=[username,clean(nick,12)]
	if names[1].is_empty(): names[1]="Guest"
	enter_room()
	advertise()
func begin(count):
	game.social.close()
	game.social.options=false
	game.touch.clear()
	if game.sim: game.menu()
	if game.track_id!=circuit: game.switch_track(circuit-game.track_id)
	game.laps=count
	active=true
	panel=false
	ack=0
	recorded_lap=0
	final_received=false
	repeat_final=.25
	previous_throttle=-1.
	frames=0
	last_input=Vector3.ZERO
	game.start()
	if server:
		if not grid: game.sim.cars[1].motor.automatic=remote_auto
	else: motion.reset(game.sim)
	game.countdown=30.
	deadline=25.
@rpc("any_peer","call_remote","reliable")
func loaded():
	if server and active and opponent and sender()==opponent and game.mode=="count" and game.countdown>10.:
		deadline=0.
		game.countdown=3.
		if relay: relay.send(4,[3.,round_id])
		else: go.rpc_id(opponent)
@rpc("authority","call_remote","reliable")
func go():
	if not active or game.mode!="count": return
	deadline=0.
	game.countdown=3.
@rpc("any_peer","call_remote","unreliable_ordered",1)
func drive(race_id:int,seq:int,keys:Vector3):
	if race_id!=round_id or (peer and not rpc_limit.allow(120,64)): return
	if not server or not active or game.mode not in ["count","race"] or sender()!=opponent or seq<=ack or not keys.is_finite(): return
	stats.mark()
	ack=seq
	last_input=keys.clamp(-Vector3.ONE,Vector3.ONE)
	elapsed=0.
@rpc("any_peer","call_remote","reliable")
func command(key:int):
	if peer and not rpc_limit.allow(120,64): return
	if not server or not active or game.mode not in ["count","race"] or sender()!=opponent: return
	var c=game.sim.cars[1]
	if c.place: return
	match key:
		KEY_F: game.sim.recover(c)
		KEY_G: c.motor.automatic=not c.motor.automatic
		KEY_E,KEY_Q:
			if not c.motor.automatic: c.motor.shift(1 if key==KEY_E else -1)
const BODY=["d","x","v","lateral","drift","tow","braking","jolt","hit","lap","place","finish","split","lap_time"]
const ENGINE=["speed","rate","yaw","gear","rpm","pitch","roll","height","beta","rack","wheel_input","breakaway","hand","pedal","slide_best","sliding_distance","heave","pitch_speed","roll_speed","counter_time","restoring","shift_time","hand_time","pull","slide_grace","brake_pressure","slide_release","shift_hold","lift_time"]
func pack(c):
	var data=PackedFloat32Array()
	for k in BODY: data.append(float(c.get(k)))
	for k in ENGINE: data.append(float(c.motor.get(k)))
	for k in AXLES: data.append_array(PackedFloat32Array(c.motor.get(k)))
	return data
func unpack(c,data):
	var i=0
	for k in BODY:
		c.set(k,type_convert(data[i],typeof(c.get(k))))
		i+=1
	for k in ENGINE:
		c.motor.set(k,type_convert(data[i],typeof(c.motor.get(k))))
		i+=1
	for k in AXLES:
		var series=c.motor.get(k)
		for j in series.size():
			series[j]=data[i]
			i+=1
var previous_throttle=-1.
func prelaunch():
	if grid: return
	if not relay or server or game.countdown>1.: return
	var pedal=game.gas()
	if previous_throttle!=pedal or frames%12==0:
		relay.send(12,[pedal,round_id])
		previous_throttle=pedal
	frames+=1
const FINISH_GRACE=90.
# Both protocols already replicate the host clock, places and crossing times.
func finish_remaining():
	var first=INF
	for i in (grid.ids.size() if grid else 2):
		var car=game.sim.cars[i]
		if car.place: first=minf(first,car.finish)
	return -1. if first==INF else clampf(first+FINISH_GRACE-game.sim.clock,0.,FINISH_GRACE)
func race_complete():
	var remaining=finish_remaining()
	if remaining>=0. and remaining<=.000001: return true
	for i in (grid.ids.size() if grid else 2):
		if grid and grid.quit_ids.has(grid.ids[i]): continue
		if not game.sim.cars[i].place: return false
	return true
func race_step(dt,keys):
	var remaining=finish_remaining()
	if remaining<0. or remaining>.000001:
		game.sim.tick(dt if remaining<0. else minf(dt,remaining),keys)
	record_lap()
	return race_complete()
func tick(dt,keys):
	if grid:
		grid.tick(dt,keys)
		return
	var sim=game.sim
	frames+=1
	if server:
		elapsed+=dt
		sim.remote_input=last_input if elapsed<(.7 if relay else .36) else Vector3.ZERO
		if race_step(dt,keys):
			send_state(sim,true)
			game.mode="finish"
			game.social.options=false
		elif frames%(3 if stats.jitter>40. else 2)==0: send_state(sim,false)
	else:
		if relay:
			if frames%3==0 or (frames%2==0 and keys!=last_input):
				relay.send(5,[frames,keys.x,keys.y,keys.z,round_id],true)
				last_input=keys
		else: drive.rpc_id(1,round_id,frames,keys)
		motion.tick(sim,keys)
func visual_yaw(c):
	if not active or server or game.mode!="race": return 0.
	return motion.yaw_errors[c.id]
func apply_damage(c,v):
	c.dents=[]
	c.strikes=[]
	for i in range(10,v.size(),7):
		c.dents.append(Vector3(v[i],v[i+1],v[i+2]))
		c.strikes.append(Vector4(v[i+3],v[i+4],v[i+5],v[i+6]))
	c.wear=Vector4(v[2],v[3],v[4],v[5])
	c.wheel_damage=Vector4(v[6],v[7],v[8],v[9])
	c.engine_scale=1.-c.wear.x*.21-c.wear.w*.035
	c.suspension=Vector2(1.-c.wear.y*.105,1.-c.wear.z*.078)
	c.damage_version=int(v[1])
	c.crash=minf(20.,c.dents[-1].z*36.) if c.dents else 0.
func damage(id:int,dents:Array,strikes:Array,wear:Vector4,wheels:Vector4,hit:float):
	if not active or id<0 or id>1 or dents.size()>12 or strikes.size()!=dents.size(): return
	var c=game.sim.cars[id]
	c.dents=dents
	c.strikes=strikes
	c.wear=wear
	c.wheel_damage=wheels
	c.engine_scale=1.-wear.x*.21-wear.w*.035
	c.suspension=Vector2(1.-wear.y*.105,1.-wear.z*.078)
	c.damage_version+=1
	c.crash=hit
func key(e):
	if not e is InputEventKey or not e.pressed or e.echo: return panel
	var k=e.keycode
	if active:
		if k==KEY_ESCAPE:
			shutdown()
			return true
		if game.mode in ["menu","finish"]: return true
		if not server and (k==KEY_G or (game.mode=="race" and k in [KEY_Q,KEY_E,KEY_F])):
			if grid: grid.send(36,[round_id,k])
			elif relay: relay.send(6,[k,round_id])
			else: command.rpc_id(1,k)
		return k in [KEY_R,KEY_P,KEY_ENTER] or (game.sim.player.place and k in [KEY_F,KEY_Q,KEY_E])
	if not panel: return false
	if k==KEY_ESCAPE: shutdown()
	elif entry:
		if e.ctrl_pressed and k==KEY_V: code=DisplayServer.clipboard_get().strip_edges().replace("-","").replace(" ","").to_upper().left(24)
		elif k==KEY_BACKSPACE: code=code.left(maxi(0,code.length()-1))
		elif k==KEY_ENTER: join()
		elif e.unicode>0 and code.length()<24 and "0123456789ABCDEF".contains(char(e.unicode).to_upper()): code+=char(e.unicode).to_upper()
	elif relay:
		if ready_online and server and k==KEY_C: DisplayServer.clipboard_set(code)
	elif peer and server:
		if k==KEY_TAB:
			var index=selected+1
			shutdown()
			panel=true
			host(index)
		if k==KEY_C: DisplayServer.clipboard_set(code)
	elif not peer:
		if k==KEY_H: connect_room(true)
		elif k==KEY_L: host()
		elif k==KEY_J:
			entry=true
			message="Type the invite or paste with Ctrl + V, then press Enter"
	return true
