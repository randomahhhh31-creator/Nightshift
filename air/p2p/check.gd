extends Node
# Run a game with "-- --net-check" to see whether this network can host or join online rooms.
# The result names no address, so it is safe to share. It is also saved to user://net-check.txt.
const Config=preload("res://p2p/config.gd")
const Native=preload("res://p2p/native.gd")
const Mqtt=preload("res://p2p/mqtt.gd")
const MAGIC=[33,18,164,66]
signal finished(text)
var quiet=false # Tests read the result themselves.
var verdict=""
static func wanted(): return "--net-check" in OS.get_cmdline_user_args()
static func question():
	var b=PackedByteArray([0,1,0,0]+MAGIC)
	b.append_array(Crypto.new().generate_random_bytes(12))
	return b
# The public port a STUN server saw, or 0.
static func seen_port(b,asked):
	if b.size()<20 or b.size()>1024 or b[0]!=1 or b[1]!=1 or b.slice(4,20)!=asked.slice(4): return 0
	var i=20
	while i+4<=b.size():
		var kind=b[i]*256+b[i+1]
		var size=b[i+2]*256+b[i+3]
		if i+4+size>b.size(): return 0
		if kind in [1,32] and size>=8: return (b[i+6]*256+b[i+7])^(0x2112 if kind==32 else 0)
		i+=4+((size+3)&~3)
	return 0
func _ready(): run()
func run():
	var lines=["Nightshift connection check"]
	lines.append("Direct play library: "+("OK" if Native.ready() else Native.problem))
	var broker=Mqtt.new()
	broker.user=Config.value("broker_user")
	broker.password=Config.value("broker_password")
	var topic="nightshift/p2p/1/check"+Crypto.new().generate_random_bytes(8).hex_encode()
	broker.open(Config.value("broker"),topic,topic)
	# One local socket asks two servers. A router that shows them different ports makes a new
	# mapping per destination, and a friend cannot guess which one to use.
	var udp=PacketPeerUDP.new()
	var bound=udp.bind(0,"0.0.0.0")==OK
	var servers=[]
	for url in Config.list(Config.value("stun")).slice(0,2):
		var part=url.trim_prefix("stun:").split(":")
		servers.append({"host":part[0],"port":int(part[1]) if part.size()>1 else 3478,"query":IP.resolve_hostname_queue_item(part[0],IP.TYPE_IPV4),"ip":"","ask":question(),"seen":0})
	var began=Time.get_ticks_msec()
	var next=0
	while Time.get_ticks_msec()-began<8000:
		await get_tree().process_frame
		broker.poll(get_process_delta_time())
		var now=Time.get_ticks_msec()
		for s in servers:
			if s.ip=="" and s.query!=-1 and IP.get_resolve_item_status(s.query)!=IP.RESOLVER_STATUS_WAITING:
				s.ip=IP.get_resolve_item_address(s.query)
				IP.erase_resolve_item(s.query)
				s.query=-1
			if bound and s.ip!="" and s.seen==0 and now>=next:
				udp.set_dest_address(s.ip,s.port)
				udp.put_packet(s.ask)
		if now>=next: next=now+500
		while bound and udp.get_available_packet_count():
			var b=udp.get_packet()
			for s in servers:
				if s.seen==0: s.seen=seen_port(b,s.ask)
		if broker.online and servers.all(func(s): return s.seen!=0): break
	lines.append("Signaling server: "+("OK" if broker.online else "NOT REACHED"))
	var ports=servers.map(func(s): return s.seen).filter(func(x): return x!=0)
	if not ports: verdict="blocked"
	elif ports.size()<2: verdict="unsure"
	else: verdict="easy" if ports[0]==ports[1] else "strict"
	lines.append({
		"blocked":"UDP: NO ANSWER. This network appears to block it, so online rooms will not connect here. Try another network or a phone hotspot.",
		"unsure":"UDP: OK. Only one test server answered, so the router type is unknown.",
		"easy":"UDP: OK. This router keeps one public port, which works with most other networks.",
		"strict":"UDP: OK, but this router uses a new port for every destination. Rooms work with friends whose routers do not. Two such routers cannot connect without a TURN relay."}[verdict])
	broker.close()
	udp.close()
	for s in servers:
		if s.query!=-1: IP.erase_resolve_item(s.query)
	var text="\n".join(lines)
	var out=FileAccess.open("user://net-check.txt",FileAccess.WRITE)
	if out: out.store_string(text+"\n")
	finished.emit(text)
	if quiet: return
	print(text)
	if DisplayServer.get_name()!="headless": OS.alert(text,"Nightshift")
	get_tree().quit()
