extends SceneTree
# Offline control: two room codecs and a loopback WS forwarder, no external broker.
const Bus=preload("res://room_relay.gd")
var failed=false
func _initialize(): call_deferred("run")
func run():
	for udp in [false,true]:
		await trial(udp)
	quit(int(failed))
func trial(udp):
	var start=Time.get_ticks_usec()
	var server=TCPServer.new()
	assert(server.listen(0,"127.0.0.1")==OK)
	var clients=[Bus.new(),Bus.new()]
	var pipes=[]
	var secret=Crypto.new().generate_random_bytes(12).hex_encode()
	for bus in clients:
		bus.configure(secret,bus==clients[0])
		bus.direct_allowed=udp
		bus.socket.supported_protocols=["mqtt"]
		assert(bus.socket.connect_to_url("ws://127.0.0.1:"+str(server.get_local_port()))==OK)
		bus.phase=3
		bus.online=true
		if udp:
			assert(bus.direct.udp.bind(0,"127.0.0.1")==OK)
			bus.direct.remote="127.0.0.1"
			bus.direct.ready=true
	for i in 1000:
		if server.is_connection_available():
			var ws=WebSocketPeer.new()
			ws.supported_protocols=["mqtt"]
			assert(ws.accept_stream(server.take_connection())==OK)
			pipes.append(ws)
		for pipe in pipes+clients.map(func(b):return b.socket): pipe.poll()
		if pipes.size()==2 and (pipes+[clients[0].socket,clients[1].socket]).all(func(p):return p.get_ready_state()==1): break
		await process_frame
	assert(pipes.size()==2)
	server.stop()
	for i in 2:
		pipes[i].set_no_delay(true)
		clients[i].socket.set_no_delay(true)
		if udp: clients[i].direct.port=clients[1-i].direct.udp.get_local_port()
	var ready=Time.get_ticks_usec()
	var sent=[]
	var times=[]
	var busy=0
	var payload=PackedFloat32Array()
	payload.resize(180)
	var updates=0
	var jitter=0.
	var prev=0.
	var last=0
	var gap=0
	while Time.get_ticks_usec()-ready<6000000:
		var now=Time.get_ticks_usec()
		if sent.size()<150 and now>=ready+sent.size()*33333:
			clients[0].send(7 if udp else 34,payload,true)
			clients[0].send(20,[sent.size()],true)
			sent.append(now)
		for i in 2:
			pipes[i].poll()
			while pipes[i].get_available_packet_count(): pipes[1-i].send(pipes[i].get_packet())
			var bus=clients[i]
			bus.poll(0.)
			var socket=bus.direct.udp
			if udp:
				while socket.get_available_packet_count(): bus.receive(socket.get_packet(),true)
			for packet in bus.packets:
				if packet[0]==20: bus.send(21,packet[1],true)
				elif packet[0]==21:
					var rtt=(Time.get_ticks_usec()-sent[int(packet[1][0])])*.001
					if times: jitter+=absf(rtt-prev)
					prev=rtt
					times.append(rtt)
				else:
					updates+=1
					if last: gap=maxi(gap,now-last)
					last=now
			bus.packets.clear()
		busy+=Time.get_ticks_usec()-now
		if times.size()==150: break
		await process_frame
	var seconds=(Time.get_ticks_usec()-ready)*.000001
	times.sort()
	if times.size()!=150 or updates!=150: failed=true
	print("UDP=",udp," probes=",times.size()," med/p95/p99 ms=", [times[74],times[142],times[148]] if times.size()==150 else []," jitter=",jitter/149," updates=",updates," gap_ms=",gap*.001," sealed_Bps=",(clients[0].tx_bytes+clients[1].tx_bytes)/seconds," setup_ms=",(ready-start)*.001," busy_pct=",busy*.0001/seconds)
	for bus in clients: bus.close()
	for p in pipes: p.close()
