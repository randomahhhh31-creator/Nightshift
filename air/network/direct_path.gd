extends RefCounted
# IPv4 STUN binding discovery. Only exchange candidates inside an active room.
var ipv6=PacketPeerUDP.new()
var local6=[]
var remote6=[]
var using6=false
var via6=false
var forced=false
var sent=0
var received=0
var up=0
var down=0
var duplicates=0
var reordered=0
var stale=0
var missing=0
var confirmed=0
var window={}
var latest={}
var retired=0
func accept(n,op):
	if n<=retired:
		stale+=1
		return false
	if window.has(n):
		duplicates+=1
		return false
	if n<last_seq: reordered+=1
	window[n]=true
	last_seq=maxi(last_seq,n)
	var floor_seq=maxi(0,last_seq-64)
	if floor_seq>retired:
		var count=0
		for x in window.keys():
			if x<=floor_seq:
				count+=1
				window.erase(x)
		missing+=floor_seq-retired-count
		confirmed+=floor_seq-retired
		retired=floor_seq
	if n<=latest.get(op,0) and op in [5,7]:
		stale+=1
		return false
	latest[op]=maxi(n,latest.get(op,0))
	return true
func describe():
	if forced: return "SIGNAL TEST ONLY"
	if ready: return "DIRECT UDP6" if using6 else "DIRECT UDP4"
	if not udp.is_bound(): return "UDP BIND FAILED"
	if not local and not local6: return "STUN WAIT %d"%attempts
	if remote=="" and not remote6: return "WAIT CANDIDATE"
	return "UDP PROBING"
func words(ip):
	if not ip.is_valid_ip_address() or not ip.contains(":") or ip.contains("."): return []
	var halves=ip.split("::")
	var a=Array(halves[0].split(":",false))
	if halves.size()==2:
		var b=Array(halves[1].split(":",false))
		while a.size()+b.size()<8: a.append("0")
		a.append_array(b)
	if a.size()!=8: return []
	return a.map(func(x): return x.hex_to_int())
var udp=PacketPeerUDP.new()
var query=-1
var stun=""
var binding=PackedByteArray()
var local=[]
var remote=""
var port=0
var elapsed=0.
var next_binding=0.
var next_offer=0.
var next_probe=0.
var last_echo=-100.
var probes={}
var ready=false
var loopback=false
var started=false
var attempts=0
var last_seq=0
var seq=0
func start(test=false):
	if started: return
	started=true
	forced="--signal-only" in OS.get_cmdline_user_args()
	if forced: return
	if udp.bind(0,"127.0.0.1" if test else "0.0.0.0",262144)!=OK: return
	loopback=test
	if test:
		local=[127,0,0,1,udp.get_local_port()]
		return
	for ip in IP.get_local_addresses():
		var a=words(ip)
		if a and a[0]>=8192 and a[0]<16384 and ipv6.bind(0,"::",262144)==OK:
			local6=a+[ipv6.get_local_port()]
			break
	query=IP.resolve_hostname_queue_item("stun.l.google.com",IP.TYPE_IPV4)
	binding=PackedByteArray([0,1,0,0,33,18,164,66])+Crypto.new().generate_random_bytes(12)
func mapped(b):
	if b.size()>1024 or b.size()<32 or b[0]!=1 or b[1]!=1 or b.slice(4,20)!=binding.slice(4): return
	var i=20
	while i+4<=b.size():
		var kind=b[i]*256+b[i+1]
		var size=b[i+2]*256+b[i+3]
		i+=4
		if i+size>b.size(): return
		if kind in [1,32] and size==8 and b[i+1]==1:
			var result=[]
			for j in 4: result.append(b[i+4+j]^(binding[4+j] if kind==32 else 0))
			result.append((b[i+2]*256+b[i+3])^(0x2112 if kind==32 else 0))
			local=result
			return
		i+=(size+3)&~3
func candidate(v):
	if not udp.is_bound() or v.size() not in [5,9]: return
	for x in v:
		if not is_finite(x) or x!=floor(x): return
	if v.size()==9 and not remote6 and local6 and v[0]>=8192 and v[0]<16384 and v[8]>=1024 and v[8]<=65535:
		for x in v:
			if x<0 or x>65535 or x!=floor(x): return
		remote6=Array(v).map(func(x): return int(x))
		return
	if v.size()!=5 or remote!="" or v[4]<1024 or v[4]>65535: return
	for i in 4:
		if v[i]<0 or v[i]>255: return
	var ip="%d.%d.%d.%d"%[v[0],v[1],v[2],v[3]]
	if loopback:
		if ip!="127.0.0.1": return
	elif v[0] in [0.,10.,127.] or v[0]>=224 or (v[0]==169 and v[1]==254) or (v[0]==100 and v[1]>=64 and v[1]<=127) or (v[0]==172 and v[1]>=16 and v[1]<=31) or (v[0]==192 and v[1]==168): return
	remote=ip
	port=int(v[4])
func send(bytes):
	if via6 and remote6:
		var ip="%x:%x:%x:%x:%x:%x:%x:%x"%remote6.slice(0,8)
		if ipv6.set_dest_address(ip,int(remote6[8]))!=OK: return false
		return ipv6.put_packet(bytes)==OK
	if remote=="" or not udp.is_bound(): return false
	if udp.set_dest_address(remote,port)!=OK: return false
	return udp.put_packet(bytes)==OK
func poll(dt,bus):
	if not udp.is_bound(): return
	elapsed+=dt
	if query!=-1 and IP.get_resolve_item_status(query)!=IP.RESOLVER_STATUS_WAITING:
		if IP.get_resolve_item_status(query)==IP.RESOLVER_STATUS_DONE: stun=IP.get_resolve_item_address(query)
		IP.erase_resolve_item(query)
		query=-1
	if stun!="" and local.is_empty() and elapsed>=next_binding :
		next_binding=elapsed+(1.5 if attempts<5 else 15.)
		attempts+=1
		udp.set_dest_address(stun,19302)
		udp.put_packet(binding)
	if (local or local6) and elapsed>=next_offer and (not ready or elapsed<9.):
		next_offer=elapsed+(2. if elapsed<22. else 8.)
		if local: bus.send(22,local)
		if local6: bus.send(22,local6)
	if ipv6.is_bound() and remote6:
		for i in mini(96,ipv6.get_available_packet_count()):
			var data=ipv6.get_packet()
			if words(ipv6.get_packet_ip())==remote6.slice(0,8) and ipv6.get_packet_port()==remote6[8]:
				via6=true
				bus.receive(data,true)
	via6=false
	for i in mini(96,udp.get_available_packet_count()):
		var data=udp.get_packet()
		var ip=udp.get_packet_ip()
		if stun!="" and local.is_empty() and ip==stun and udp.get_packet_port()==19302: mapped(data)
		elif ip==remote and udp.get_packet_port()==port: bus.receive(data,true)
	ready=elapsed-last_echo<2.2
	if (remote!="" or remote6) and elapsed>=next_probe:
		next_probe=elapsed+(.32 if ready else (.25 if elapsed<24. else 1.))
		var token=Crypto.new().generate_random_bytes(2).decode_u16(0)
		probes[token]=elapsed
		if probes.size()>10: probes.erase(probes.keys()[0])
		if remote!="" and (not ready or not using6): bus.send(23,[token],false,true)
		if remote6 and (not ready or using6):
			via6=true
			bus.send(23,[token],false,true)
	via6=using6
var ping_ms=0.
func echo(token):
	if probes.has(token):
		var ms=1000.*(elapsed-probes[token])
		ping_ms=lerpf(ping_ms,ms,.3) if ping_ms else ms
		probes.erase(token)
		using6=via6
		last_echo=elapsed
func close():
	if query!=-1: IP.erase_resolve_item(query)
	query=-1
	udp.close()
	ipv6.close()
