extends SceneTree
# One end of a transport benchmark. Run a host and a guest as separate processes that share a
# system clock (netlab/lab.sh does this), so one-way delay is exact.
# Args: role=host|guest path=p2p|mqtt code=<24 hex> hz=60 bytes=300 secs=20 guests=1
const Room=preload("res://p2p/room.gd")
const Config=preload("res://p2p/config.gd")
class OldBus extends "res://room_relay.gd":
	func open_socket():
		socket.supported_protocols=PackedStringArray(["mqtt"])
		socket.inbound_buffer_size=65536
		socket.outbound_buffer_size=32768
		if socket.connect_to_url(Config.value("broker"))!=OK: error="connect"
var opt={"role":"host","path":"p2p","code":"","hz":"60","bytes":"300","secs":"20","guests":"1","wait":"60","rtx":"-1","life":"0"}
var room
var bus
var me=0
var ages=[]
var gaps=[]
var got={}
var last={}
var rtts=[]
var pings={}
func _initialize(): call_deferred("run")
func pct(list,q):
	if not list: return -1.
	return snappedf(list[clampi(ceili(list.size()*q)-1,0,list.size()-1)],.1)
func now(): return Time.get_unix_time_from_system()
func up(): return (room.ids().size()>=int(opt.guests) if opt.role=="host" else room.connected()) if room else (bus.online and got.size()>=(int(opt.guests) if opt.role=="host" else 1))
func fault(): return room.error if room else bus.error
func poll(dt):
	if room:
		room.poll(dt)
		for p in room.packets: take(p[0],p[1],p[2])
		room.packets.clear()
	else:
		bus.poll(dt)
		for p in bus.packets:
			if p[0]==(35 if opt.role=="host" else 34): take(int(p[1][0]),20,PackedFloat32Array(p[1].slice(1)).to_byte_array())
		bus.packets.clear()
func take(id,op,b):
	if op!=20: return
	if not got.has(id): got[id]=0
	var stamp=b.decode_u32(0)+b.decode_u32(4)*1e-6 if room else b.decode_float(0)*1000.+b.decode_float(4)
	if stamp<=0.: return
	got[id]+=1
	var t=now() if room else fmod(now(),100000.)
	ages.append((t-stamp)*1000.)
	if last.has(id): gaps.append((t-last[id])*1000.)
	last[id]=t
func emit(real):
	var body=PackedByteArray()
	body.resize(int(opt.bytes))
	var t=now()
	if room:
		body.encode_u32(0,int(t))
		body.encode_u32(4,int((t-floorf(t))*1e6))
		if opt.role=="host": room.broadcast(20,body,false)
		else: room.send(0,20,body,false)
	else:
		# The 1.8.0 packet carries only floats, so split the clock to keep it exact.
		t=fmod(t,100000.)
		body.encode_float(0,floorf(t/1000.) if real else 0.)
		body.encode_float(4,fmod(t,1000.) if real else 0.)
		bus.send(34 if opt.role=="host" else 35,[me]+Array(body.to_float32_array()),true)
func run():
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2 and opt.has(p[0]): opt[p[0]]=p[1]
	if int(opt.rtx)>=0: Room.Peer.delivery={"maxRetransmits":int(opt.rtx)}
	if int(opt.life)>0: Room.Peer.delivery={"maxPacketLifeTime":int(opt.life)}
	var t0=Time.get_ticks_msec()
	var host=opt.role=="host"
	if opt.path=="p2p":
		room=Room.new()
		room.open("bench",opt.code,host)
	else:
		bus=OldBus.new()
		bus.shared=true
		me=0 if host else randi_range(1,16777215)
		bus.start("FA12"+opt.code.right(20),host)
	var hello=0
	while not up():
		poll(1./60.)
		if not room and bus.online and Time.get_ticks_msec()>hello:
			hello=Time.get_ticks_msec()+200
			emit(false)
		if fault()!="" or Time.get_ticks_msec()-t0>int(opt.wait)*1000:
			print("RESULT ",JSON.stringify({"role":opt.role,"path":opt.path,"connected":false,"after_ms":Time.get_ticks_msec()-t0,"reason":fault() if fault()!="" else room.message if room else "wait"}))
			quit(1)
			return
		await process_frame
	var setup=Time.get_ticks_msec()-t0
	for i in 60:
		if not room: emit(false)
		poll(1./60.)
		await process_frame
	ages.clear()
	gaps.clear()
	last.clear()
	for id in got: got[id]=0
	var start=Time.get_ticks_usec()
	var base=[room.stats(room.ids()[0]) if room else {"tx_bytes":bus.tx_bytes,"rx_bytes":bus.rx_bytes}]
	var n=0
	var busy=0
	var prev=start
	var secs=float(opt.secs)
	while true:
		var t=Time.get_ticks_usec()
		var el=(t-start)*1e-6
		if el<secs and el*float(opt.hz)>=n:
			n+=1
			emit(true)
		elif el>secs+1.5: break
		poll((t-prev)*1e-6)
		prev=t
		busy+=Time.get_ticks_usec()-t
		if fault()!="": break
		await process_frame
	ages.sort()
	gaps.sort()
	var total=0
	for id in got: total+=got[id]
	var result={"role":opt.role,"path":opt.path,"connected":true,"setup_ms":setup,"sent":n,"received":total,"expected":n*(int(opt.guests) if host else 1),
		"oneway":[pct(ages,.5),pct(ages,.95),pct(ages,.99),pct(ages,1.)],"gap":[pct(gaps,.5),pct(gaps,.99),pct(gaps,1.)],"busy_pct":snappedf(busy*1e-4/(secs+1.5),.01),"mem_mb":snappedf(OS.get_static_memory_usage()/1048576.,.1),"error":fault()}
	if room and room.ids():
		var s=room.stats(room.ids()[0])
		result.rtt=[snappedf(s.p50,.1),snappedf(s.p95,.1),snappedf(s.p99,.1)]
		result.jitter=snappedf(s.jitter,.1)
		result.loss_pct=[snappedf(s.loss_in,.1),snappedf(s.loss_out,.1)]
		result.tx_Bps=roundi((s.tx_bytes-base[0].tx_bytes)/(secs+1.5))
		result.skipped=s.skipped
		result.stale=s.stale
		result.reordered=s.reordered
	elif bus: result.tx_Bps=roundi((bus.tx_bytes-base[0].tx_bytes)/(secs+1.5))
	print("RESULT ",JSON.stringify(result))
	if room:
		# Let the other side finish its own window first.
		for i in 60:
			poll(1./60.)
			await process_frame
		room.close()
	else: bus.close()
	quit()
