extends Node
# Online rooms use outbound WebSockets. Direct ENet remains available for LAN.
const PORT=31846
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
var history=[]
var last_input=Vector3.ZERO
var sent_damage=[-1,-1]
var old_laps=0
var old_rivals=0

const AXLES=["travel","stroke_rate","tire_force","axle_load","spin","wheel_angle"]
var relay
var ready_online=false
var idle=0.
var retry=0.
func connect_room(as_host):
	server=as_host
	entry=false
	if server: code=Crypto.new().generate_random_bytes(12).hex_encode().to_upper()
	relay=preload("res://room_relay.gd").new()
	ready_online=false
	deadline=20.
	idle=0.
	retry=0.
	message="Connecting to online relay..."
	relay.start(code,server)
func poll_room(dt):
	relay.poll(dt)
	if relay.error!="":
		shutdown(relay.error)
		return
	if not relay.online: return
	if not ready_online:
		ready_online=true
		message="Waiting for a driver" if server else "Joining room..."
		deadline=0. if server else 18.
	idle+=dt
	retry-=dt
	if retry<=0.:
		retry=1.
		if not active:
			if not server: relay.send(1,[game.choice,int(game.automatic)])
		elif game.mode=="count" and game.countdown>10.:
			if server: relay.send(2,[game.track_id,game.laps,host_model])
			else: relay.send(3)
		elif game.mode=="finish" and server:
			send_state(game.sim,true)
		else: relay.send(11)
	if active and game.mode!="finish" and idle>14.:
		failed()
		return
	while relay and relay.packets.size():
		var packet=relay.packets.pop_front()
		handle(packet[0],packet[1])
func send_state(sim,final):
	var data=PackedFloat32Array([sim.clock,ack])
	data.append_array(pack(sim.cars[0]))
	data.append_array(pack(sim.cars[1]))
	for c in sim.cars:
		var details=pack_damage(c)
		data.append(details.size())
		data.append_array(details)
	relay.send(9 if final else 7,data,not final)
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
	if op==10:
		if game.mode!="finish": shutdown("Other driver left the room.")
		elif relay:
			relay.close()
			relay=null
		return
	if server:
		if op==1 and not active and n==2 and v[0]>=0 and v[0]<=3:
			hello(0,int(v[0]),v[1]>.5)
		elif active:
			if op==3 and game.mode=="count":
				if game.countdown>10.: loaded()
				else: relay.send(4,[game.countdown])
			elif op==12 and n==1 and game.mode=="count":
				last_input=Vector3(0,clampf(v[0],0.,1.),0)
				elapsed=0.
			elif op==5 and n==4: drive(int(v[0]),Vector3(v[1],v[2],v[3]))
			elif op==6 and n==1: command(int(v[0]))
		return
	if op==2 and n==3 and not active:
		setup(int(v[0]),int(v[1]),int(v[2]))
	elif active:
		if op==4 and n==1 and game.mode=="count" and game.countdown>10.:
			go()
			game.countdown=clampf(v[0],0.,3.)
		elif op in [7,9] and n>=24+2*(BODY.size()+ENGINE.size()+20):
			var mid=2+BODY.size()+ENGINE.size()+20
			var a=v.slice(2,mid)
			var end=2*mid-2
			var b=v.slice(mid,end)
			for i in 2:
				if end>=n: return
				var length=int(v[end])
				end+=1
				if length<10 or end+length>n: return
				if v[end+1]>game.sim.cars[i].damage_version: handle(8,v.slice(end,end+length))
				end+=length
			for car in [a,b]:
				var gear=int(car[BODY.size()+3])
				if gear==0 or gear< -1 or gear>6: return
			if game.mode=="count":
				deadline=0.
				game.mode="race"
			if op==9: results(v[0],a,b)
			else: snapshot(v[0],int(v[1]),a,b)
		elif op==8 and n>=10 and n<=94 and (n-10)%7==0:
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
	multiplayer.connection_failed.connect(failed)
	multiplayer.server_disconnected.connect(failed)
	multiplayer.peer_disconnected.connect(departed)
	multiplayer.peer_connected.connect(arrived)

func shutdown(reason=""):
	if relay:
		relay.close()
		relay=null
	if peer:
		multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
		peer.close()
		peer=null
	if active:
		game.menu()
		game.rivals=old_rivals
		game.laps=old_laps
	active=false
	opponent=0
	message=reason
	panel=reason!=""
	entry=false
	code=""
	deadline=0.
	history.clear()
func failed(): shutdown("Connection lost. Check the network and host code.")
func departed(id):
	if id==opponent: failed()
func arrived(id):
	if server and not opponent: deadline=6.
func _process(dt):
	if relay: poll_room(dt)
	if server and peer and not opponent and deadline>0. and deadline<=dt:
		for id in multiplayer.get_peers(): peer.disconnect_peer(id)
		deadline=0.
	if deadline>0.:
		deadline-=dt
		if deadline<=0.: failed()
func list_ips():
	addresses.clear()
	for ip in IP.get_local_addresses():
		if ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169."): continue
		if ip.begins_with("100."): addresses.push_front(ip)
		else: addresses.append(ip)
	if addresses.is_empty(): addresses.append("127.0.0.1")
	selected=0
func invite(ip):
	var result=""
	for part in ip.split("."): result+="%02X"%int(part)
	return result+"%08X"%nonce
func host():
	list_ips()
	server=true
	peer=ENetMultiplayerPeer.new()
	if peer.create_server(PORT,1)!=OK:
		shutdown("UDP 31846 unavailable. Close any other room.")
		return
	multiplayer.multiplayer_peer=peer
	nonce=Crypto.new().generate_random_bytes(4).decode_u32(0)
	code=invite(addresses[0])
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
	hello.rpc_id(1,nonce,game.choice,game.automatic)
@rpc("any_peer","call_remote","reliable")
func hello(key:int,model:int,auto:bool):
	if not server or opponent: return
	var id=sender()
	if (not relay and key!=nonce) or model<0 or model>3:
		peer.disconnect_peer(id)
		deadline=0.
		return
	opponent=id
	deadline=20.
	host_model=game.choice
	remote_model=model
	message="Setting up race..."
	if relay: relay.send(2,[game.track_id,game.laps,host_model])
	else: setup.rpc_id(id,game.track_id,game.laps,host_model)
	begin(game.laps)
	game.sim.cars[1].motor.automatic=auto
	game.countdown=30.
@rpc("authority","call_remote","reliable")
func setup(track:int,laps:int,model:int):
	if active or track<0 or track>=game.Course.NAMES.size() or laps<1 or laps>5 or model<0 or model>3: return
	opponent=1
	host_model=model
	remote_model=game.choice
	if game.track_id!=track: game.switch_track(track-game.track_id)
	begin(laps)
	game.countdown=30.
	if relay: relay.send(3)
	else: loaded.rpc_id(1)
func begin(rounds):
	old_laps=game.laps
	old_rivals=game.rivals
	game.laps=rounds
	active=true
	panel=false
	ack=0
	frames=0
	sent_damage=[-1,-1]
	last_input=Vector3.ZERO
	game.start()
@rpc("any_peer","call_remote","reliable")
func loaded():
	if server and sender()==opponent and game.countdown>10.:
		deadline=0.
		game.countdown=3.
		if relay: relay.send(4,[3.])
		else: go.rpc_id(opponent)
@rpc("authority","call_remote","reliable")
func go():
	deadline=0.
	game.countdown=3.
@rpc("any_peer","call_remote","unreliable_ordered",1)
func drive(seq:int,keys:Vector3):
	if not server or not active or sender()!=opponent or seq<=ack or not keys.is_finite(): return
	ack=seq
	last_input=keys.clamp(-Vector3.ONE,Vector3.ONE)
	elapsed=0.
@rpc("any_peer","call_remote","reliable")
func command(key:int):
	if not server or not active or sender()!=opponent: return
	var c=game.sim.cars[1]
	if c.place: return
	match key:
		KEY_F: game.sim.recover(c)
		KEY_G: c.motor.automatic=not c.motor.automatic
		KEY_E,KEY_Q:
			if not c.motor.automatic: c.motor.shift(1 if key==KEY_E else -1)
const BODY=["d","x","v","lateral","drift","tow","braking","jolt","hit","lap","place","finish","split","lap_time"]
const ENGINE=["speed","rate","yaw","gear","rpm","pitch","roll","height","beta","rack","wheel_input","breakaway","hand","pedal","slide_best","sliding_distance","heave","pitch_speed","roll_speed","counter_time","restoring","shift_time","hand_time","pull","slide_grace","brake_pressure","slide_release","shift_hold"]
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
	if not relay or server or game.countdown>1.: return
	var pedal=game.gas()
	if previous_throttle!=pedal or frames%12==0:
		relay.send(12,[pedal])
		previous_throttle=pedal
	frames+=1
func tick(dt,keys):
	var sim=game.sim
	frames+=1
	if server:
		elapsed+=dt
		sim.remote_input=last_input if elapsed<(.7 if relay else .36) else Vector3.ZERO
		sim.tick(dt,keys)
		for c in sim.cars:
			if sent_damage[c.id]!=c.damage_version:
				sent_damage[c.id]=c.damage_version
				if not relay: damage.rpc_id(opponent,c.id,c.dents,c.strikes,c.wear,c.wheel_damage,c.crash)
		if relay:
			if frames%6==0 and sim.finished<2: send_state(sim,false)
		elif frames%2==0 or sim.finished==2:
			snapshot.rpc_id(opponent,sim.clock,ack,pack(sim.cars[0]),pack(sim.cars[1]))
		if sim.finished==2 and game.mode!="finish":
			if relay: send_state(sim,true)
			else: results.rpc_id(opponent,sim.clock,pack(sim.cars[0]),pack(sim.cars[1]))
			game.mode="finish"
	else:
		if relay:
			if frames%6==0 or keys!=last_input:
				relay.send(5,[frames,keys.x,keys.y,keys.z],true)
				last_input=keys
		else: drive.rpc_id(1,frames,keys)
		history.append([frames,keys])
		if history.size()>36: history.pop_front()
		sim.clock+=dt
		var host_car=sim.cars[0]
		if not host_car.place:
			host_car.d+=host_car.v*dt
			host_car.x+=host_car.lateral*dt
		if not sim.player.place: predict(keys)
func predict(keys):
	var sim=game.sim
	sim.player.braking=keys.y<0. or keys.z>.5
	sim.player.jolt=maxf(0.,sim.player.jolt-2.6/60.)
	for i in 3: sim.chassis.step(sim.player,sim.road,1./180.,keys)
@rpc("authority","call_remote","reliable")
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
@rpc("authority","call_remote","unreliable_ordered",2)
func snapshot(clock:float,seq:int,a:PackedFloat32Array,b:PackedFloat32Array):
	if not active or game.mode=="finish": return
	var sim=game.sim
	sim.clock=clock
	unpack(sim.cars[0],a)
	unpack(sim.cars[1],b)
	while history.size() and history[0][0]<=seq: history.pop_front()
	if not sim.player.place:
		for pair in history: predict(pair[1])
@rpc("authority","call_remote","reliable")
func results(clock:float,a:PackedFloat32Array,b:PackedFloat32Array):
	snapshot(clock,frames,a,b)
	game.mode="finish"

func key(e):
	if not e is InputEventKey or not e.pressed or e.echo: return panel
	var k=e.keycode
	if active:
		if k==KEY_ESCAPE:
			shutdown()
			return true
		if not server and (k==KEY_G or (game.mode=="race" and k in [KEY_Q,KEY_E,KEY_F])):
			if relay: relay.send(6,[k])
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
			selected=(selected+1)%addresses.size()
			code=invite(addresses[selected])
		if k==KEY_C: DisplayServer.clipboard_set(code)
	elif not peer:
		if k==KEY_H: connect_room(true)
		elif k==KEY_L: host()
		elif k==KEY_J:
			entry=true
			message="Type the invite or paste with Ctrl + V, then press Enter"
	return true
func draw():
	game.rect(0,0,1280,720,Color(.02,.025,.065,.84))
	game.slant(236,133,795,446,game.DARK)
	game.label("HEAD TO HEAD",640,211,46,game.Y,true,1)
	game.label(message,640,266,20,Color.WHITE,false,1)
	if relay or peer or entry:
		if not relay or ready_online:
			var shown=""
			for j in code.length():
				if j and j%4==0: shown+=" "
				shown+=code[j]
			game.label(shown+("_" if entry else ""),640,342,29,game.ICE,true,1)
		if relay and server and ready_online:
			game.label("C    /    Copy private room code",640,404,22,game.Y,true,1)
		if peer and server:
			game.label("C   Copy invite      TAB   Change network      "+addresses[selected],640,393,18,Color.WHITE,false,1)
			game.label("Direct LAN room   /   Both players on the same network",640,430,16,game.SMOKE,false,1)
	else:
		game.label("H    HOST ONLINE       /       J    JOIN CODE",640,344,27,game.ICE,true,1)
		game.label("Choose your cars first. Host sets circuit and laps.",640,397,19,Color.WHITE,false,1)
	game.label("L   Host on LAN      ·      Online via EMQX public relay      ·      Keep your code private.",640,486,17,game.SMOKE,false,1)
	game.label("ESC    /    BACK",640,541,17,game.Y,true,1)




