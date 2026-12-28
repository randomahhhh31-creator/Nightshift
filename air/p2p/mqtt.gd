extends RefCounted
# Minimal MQTT 3.1.1 client over WebSocket, QoS 0, one topic in and one out.
# Carries connection setup only. It reconnects by itself, so losing the broker never
# ends a match that is already connected directly.
const Bucket=preload("res://p2p/bucket.gd")
const LIMIT=4096
var url=""
var user=""
var password=""
var inbox
var outbox
var socket
var phase=0
var online=false
var ever_online=false
var problem=""
var inbound=[]
var queue=[]
var buffer=PackedByteArray()
var pace=Bucket.new()
var intake=Bucket.new()
var quiet=0.
var beat=0.
var wait=0.
var failures=0
var sent=0
var sent_bytes=0
func open(address,topic_in,topic_out):
	url=address
	inbox=field(topic_in)
	outbox=field(topic_out)
	connect_socket()
func connect_socket():
	socket=WebSocketPeer.new()
	socket.supported_protocols=PackedStringArray(["mqtt"])
	socket.inbound_buffer_size=65536
	socket.outbound_buffer_size=65536
	phase=0
	quiet=0.
	beat=0.
	buffer.clear()
	if socket.connect_to_url(url)!=OK: fail("Signaling address is not valid.")
func fail(text):
	problem=text
	online=false
	if socket: socket.close()
	socket=null
	failures+=1
	wait=minf(10.,.5*pow(2.,failures))*randf_range(.8,1.2)
func field(value):
	var b=value.to_utf8_buffer()
	return PackedByteArray([b.size()>>8,b.size()&255])+b
func write(kind,body):
	var head=PackedByteArray([kind])
	var n=body.size()
	while n>=128:
		head.append((n&127)|128)
		n=n>>7
	head.append(n)
	if socket.send(head+body)!=OK: fail("Signaling connection stalled.")
# Only the newest message per key matters, because each one repeats the full setup state.
func publish(key,payload):
	for item in queue:
		if item[0]==key:
			item[1]=payload
			return
	if queue.size()<64: queue.append([key,payload])
func poll(dt):
	if not socket:
		wait-=dt
		if wait<=0. and url!="": connect_socket()
		return
	socket.poll()
	quiet+=dt
	var state=socket.get_ready_state()
	if state==WebSocketPeer.STATE_CONNECTING:
		if quiet>12.: fail("Signaling server did not answer.")
		return
	if state!=WebSocketPeer.STATE_OPEN:
		fail("Signaling server closed the connection.")
		return
	if phase==0:
		socket.set_no_delay(true)
		var flags=2|(128 if user else 0)|(64 if user and password else 0)
		var body=field("MQTT")+PackedByteArray([4,flags,0,30])+field("ns"+Crypto.new().generate_random_bytes(9).hex_encode())
		if user: body+=field(user)
		if user and password: body+=field(password)
		write(16,body)
		phase=1
	beat+=dt
	if socket and beat>10.:
		beat=0.
		write(192,PackedByteArray())
	if quiet>28.:
		fail("Signaling server timed out.")
		return
	while socket and online and queue and pace.allow(8,6):
		var payload=queue.pop_front()[1]
		sent+=1
		sent_bytes+=payload.size()
		write(48,outbox+payload)
	for i in 64:
		if not socket or socket.get_available_packet_count()==0: return
		buffer.append_array(socket.get_packet())
		if buffer.size()>65536:
			fail("Signaling buffer exceeded.")
			return
		take_frames()
func take_frames():
	while socket and buffer.size()>=2:
		var pos=1
		var size=0
		while true:
			if pos>4:
				fail("Invalid signaling frame.")
				return
			if pos>=buffer.size(): return
			var b=buffer[pos]
			size|=(b&127)<<((pos-1)*7)
			pos+=1
			if b<128: break
		if size>LIMIT:
			fail("Oversized signaling frame.")
			return
		if pos+size>buffer.size(): return
		var kind=buffer[0]
		var data=buffer.slice(pos,pos+size)
		buffer=buffer.slice(pos+size)
		handle(kind,data)
func handle(kind,data):
	quiet=0.
	if kind==32 and phase==1:
		if data!=PackedByteArray([0,0]):
			fail("Signaling server refused the connection.")
			return
		write(130,PackedByteArray([0,1])+inbox+PackedByteArray([0]))
		phase=2
	elif kind==144 and phase==2:
		if data!=PackedByteArray([0,1,0]):
			fail("Signaling topic unavailable.")
			return
		phase=3
		online=true
		ever_online=true
		failures=0
		problem=""
	elif kind==48 and online and data.size()>inbox.size() and data.slice(0,inbox.size())==inbox:
		if inbound.size()<64 and intake.allow(60,60): inbound.append(data.slice(inbox.size()))
func close():
	if online and socket:
		for item in queue: write(48,outbox+item[1])
	if online and socket:
		write(224,PackedByteArray())
		socket.poll()
	if socket: socket.close()
	socket=null
	url=""
	online=false
	queue.clear()
