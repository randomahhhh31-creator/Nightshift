extends RefCounted
# MQTT 3.1.1 over TLS. Two ephemeral topics, no retained data. The invite
# is a room capability. Each direction has separate keys.
const URL="wss://broker.emqx.io:8084/mqtt"
const Guard=preload("res://network/net_guard.gd")
var ingress=Guard.new()
var volume=Guard.new()
var events_limit=Guard.new()
var limits={}
var rejected=0
var direct_allowed=false
var socket=WebSocketPeer.new()
var crypto=Crypto.new()
var inbox:PackedByteArray
var outbox:PackedByteArray
var enc=[]
var mac=[]
var online=false
var error=""
var phase=0
var incoming=PackedByteArray()
var seq=0
var last=0
var shared=false
var sequences={}
var ping=0.
var pong=0.
var packets=[]
var direct=preload("res://network/direct_path.gd").new()
var game_seq=0
var arrivals={}
var dropped=0
var tx=0
var rx=0
var tx_bytes=0
var rx_bytes=0
var max_payload=0
var available_us=0
var budget=18000 if "--low-bandwidth" in OS.get_cmdline_user_args() else 64000

func configure(code,host):
	for direction in (["host","guest"] if host else ["guest","host"]):
		var secret="nightshift-air-5/"+direction+"/"+code
		enc.append(("cipher/"+secret).sha256_buffer())
		mac.append(("auth/"+secret).sha256_buffer())
		var topic=field("nightshift/air/5/"+("path/"+secret).sha256_text().left(32))
		if enc.size()==1: outbox=topic
		else: inbox=topic
	return
func start(code,host):
	configure(code,host)
	open_socket()
func open_socket():
	socket.supported_protocols=PackedStringArray(["mqtt"])
	socket.inbound_buffer_size=65536
	socket.outbound_buffer_size=32768
	if socket.connect_to_url(URL)!=OK: error="Cannot reach the relay."
func field(s):
	var b=s.to_utf8_buffer()
	return PackedByteArray([b.size()>>8,b.size()&255])+b
func write(kind,body):
	var head=PackedByteArray([kind])
	var n=body.size()
	while n>=128:
		head.append((n&127)|128)
		n=n>>7
	head.append(n)
	if socket.send(head+body)!=OK: error="Network connection stalled."
func poll(dt):
	socket.poll()
	if socket.get_ready_state()==WebSocketPeer.STATE_CONNECTING: return
	if socket.get_ready_state()!=WebSocketPeer.STATE_OPEN:
		error="Relay offline. Try hosting again."
		return
	if phase==0:
		socket.set_no_delay(true)
		write(16,field("MQTT")+PackedByteArray([4,2,0,30])+field("ns"+crypto.generate_random_bytes(9).hex_encode()))
		phase=1
	ping+=dt
	pong+=dt
	if ping>10.:
		ping=0.
		write(192,PackedByteArray())
	if pong>28.: error="Relay timed out."
	for i in mini(64,socket.get_available_packet_count()):
		incoming.append_array(socket.get_packet())
		if incoming.size()>65536:
			error="Relay buffer exceeded."
			return
		while incoming.size()>=2:
			var pos=1
			var size=0
			while true:
				if pos>4:
					error="Invalid frame."
					return
				if pos>=incoming.size(): return
				var b=incoming[pos]
				size|=(b&127)<<((pos-1)*7)
				pos+=1
				if b<128: break
			if size>4096:
				error="Oversized relay frame."
				return
			if pos+size>incoming.size(): break
			if not events_limit.allow(300 if shared else 180,128):
				rejected+=1
				incoming=incoming.slice(pos+size)
				continue
			parse(incoming[0],incoming.slice(pos,pos+size))
			incoming=incoming.slice(pos+size)
func parse(kind,data):
	if kind==32 and phase==1:
		if data!=PackedByteArray([0,0]):
			error="Relay refused connection."
			return
		write(130,PackedByteArray([0,1])+inbox+PackedByteArray([0]))
		phase=2
	elif kind==144 and phase==2:
		if data!=PackedByteArray([0,1,0]):
			error="Room unavailable."
			return
		phase=3
		online=true
	elif kind==208: pong=0.
	elif kind==48 and online and data.size()>inbox.size() and data.slice(0,inbox.size())==inbox:
		receive(data.slice(inbox.size()))
func sign_data(key,data):
	return crypto.hmac_digest(HashingContext.HASH_SHA256,key,data)
func send(op,values=[],fast=false,probe=false):
	if (shared or not direct_allowed) and (probe or op in [22,23,24]): return false
	if not online and not (fast and direct.ready or probe): return false
	if fast and op in [5,7,34,35] and not direct.ready:
		dropped+=1
		return false
	var via_udp=direct_allowed and not shared and (probe or (fast and direct.ready))
	if fast and not via_udp and socket.get_current_outbound_buffered_amount()>3072:
		dropped+=1
		return false
	var frame=PackedFloat32Array(values)
	if via_udp and op in [5,7]: frame.append(game_seq+1)
	var bytes=frame.to_byte_array()
	var body=PackedByteArray()
	body.resize(8)
	if via_udp: direct.seq+=1
	else: seq+=1
	body.encode_u32(0,direct.seq if via_udp else seq)
	body.encode_u16(4,op)
	body.encode_u16(6,bytes.size())
	body.append_array(bytes)
	body.resize((body.size()+15)&~15)
	var iv=crypto.generate_random_bytes(16)
	var aes=AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT,enc[0],iv)
	var sealed=iv+aes.update(body)
	aes.finish()
	var payload=sealed+sign_data(mac[0],sealed)
	if via_udp:
		var now=Time.get_ticks_usec()
		if payload.size()>1200 or (op==7 and now<available_us) or not direct.send(payload):
			direct.seq-=1
			dropped+=1
			return false
		if op in [5,7]: game_seq+=1
		if op==7: available_us=now+ceili(payload.size()*1e6/budget)
	else:
		write(48,outbox+payload)
		if error!="": return false
	tx+=1
	tx_bytes+=payload.size()
	max_payload=maxi(max_payload,payload.size())
	return true
func receive(data,via_udp=false):
	if via_udp and (shared or not direct_allowed or data.size()>1200): return
	if data.size()<64 or data.size()>(3072 if shared else 2048) or data.size()%16!=0: return
	if packets.size()>=128 or not ingress.allow(300 if shared else 150,96) or not volume.allow(196608,98304,data.size()):
		rejected+=1
		return
	var sealed=data.slice(0,data.size()-32)
	if not crypto.constant_time_compare(sign_data(mac[1],sealed),data.slice(data.size()-32)): return
	var aes=AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT,enc[1],sealed.slice(0,16))
	var body=aes.update(sealed.slice(16))
	aes.finish()
	var number=body.decode_u32(0)
	var count=body.decode_u16(6)
	if number==0 or ((count+23)&~15)!=body.size(): return
	if (not via_udp and not shared and number<=last) or count>body.size()-8 or count%4: return
	var values=body.slice(8,count+8).to_float32_array()
	for x in values:
		if not is_finite(x) or absf(x)>100000000.: return
	var op=body.decode_u16(4)
	if shared:
		if op<29 and op!=10 or op>45 or not values.size() or values[0]<0 or values[0]>16777215 or values[0]!=floor(values[0]): return
		var id=int(values[0])
		if number<=sequences.get(id,0) or (not sequences.has(id) and sequences.size()>=128): return
		if not limits.has(id): limits[id]=Guard.new()
		if not limits[id].allow(90,48):
			rejected+=1
			return
		sequences[id]=number
	elif op==22 and not direct_allowed: return
	elif not via_udp and op in [5,7,23,24]: return
	rx+=1
	rx_bytes+=data.size()
	if via_udp:
		if op not in [5,7,9,20,21,23,24]: return
		if op in [5,7]:
			if values.is_empty() or values[-1]!=floor(values[-1]) or values[-1]<=0: return
			var index=int(values[-1])
			if number<=direct.retired or direct.window.has(number):
				direct.accept(number,op)
				return
			if not arrivals.has(op): arrivals[op]=preload("res://network/delivery.gd").new()
			arrivals[op].record(index)
			values=values.slice(0,-1)
		if not direct.accept(number,op): return
		if op==23 and values.size()==1:
			send(24,values,false,true)
			return
		if op==24 and values.size()==1:
			direct.echo(int(values[0]))
			return
	else: last=number
	packets.append([op,values])
func close():
	direct.close()
	if online:
		if not shared: send(10)
		write(224,PackedByteArray())
		socket.poll()
	socket.close()
	online=false
