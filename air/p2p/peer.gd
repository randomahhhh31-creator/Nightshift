extends RefCounted
# One direct WebRTC connection with two channels. "state" is unordered and never waits for
# lost packets. "events" is reliable and ordered. DTLS encrypts both.
const Flow=preload("res://p2p/flow.gd")
const Bucket=preload("res://p2p/bucket.gd")
const OPEN=WebRTCDataChannel.STATE_OPEN
# Above this a datagram would be split, and losing either half loses both.
const MAX_STATE=1130
const MAX_EVENT=8192
const PING=1
const PONG=2
# Partial reliability for state. A lifetime also drops data that is still waiting to be sent when the
# network backs up, which a retransmit limit of zero does not.
static var delivery={"maxPacketLifeTime":60}
static var allow_loopback="--net-loopback" in OS.get_cmdline_user_args()
var sid=""
var pc
var state_channel
var event_channel
var offerer=false
var description=""
var candidates=[]
var known={}
var remote_set=false
var early=[]
var broken=false
var opened=0
var born=Time.get_ticks_msec()
var heard=0
var dirty=0
var repeat=0
var inbound=[]
var flow=Flow.new()
var seq=0
var intake=Bucket.new()
var volume=Bucket.new()
var rejected=0
var skipped=0
var tx_packets=0
var rx_packets=0
var tx_bytes=0
var rx_bytes=0
var pings={}
var ping_id=0
var next_ping=0
var answered_at=0
var trickle=0
var rtts=[]
var rtt=-1.
var jitter=0.
var far_loss=0.
var timeouts=0
var probes=0
func start(ice,as_offerer,id):
	sid=id
	offerer=as_offerer
	pc=WebRTCPeerConnection.new()
	if pc.initialize({"iceServers":ice})!=OK:
		broken=true
		return
	pc.session_description_created.connect(described)
	pc.ice_candidate_created.connect(gathered)
	state_channel=pc.create_data_channel("state",{"negotiated":true,"id":1,"ordered":false}.merged(delivery))
	event_channel=pc.create_data_channel("events",{"negotiated":true,"id":2})
	if not state_channel or not event_channel: broken=true
	elif offerer and pc.create_offer()!=OK: broken=true
func described(kind,sdp):
	pc.set_local_description(kind,sdp)
	description=sdp
	dirty=Time.get_ticks_msec()+60
func gathered(media,index,text):
	if candidates.size()>=24 or not usable(text): return
	candidates.append([media,index,text])
	if not dirty: dirty=Time.get_ticks_msec()+60
# The other side chooses these addresses, so accept only plain UDP unicast endpoints.
static func usable(text):
	var f=text.trim_prefix("a=").split(" ",false)
	if text.length()>300 or f.size()<8 or not f[0].begins_with("candidate:") or f[1]!="1" or f[2].to_upper()!="UDP" or f[6]!="typ": return false
	if f[7] not in ["host","srflx","prflx","relay"] or not f[5].is_valid_int() or int(f[5])<1 or int(f[5])>65535: return false
	var ip=f[4].to_lower()
	if not ip.is_valid_ip_address(): return false
	if ip.contains(":"): return not ip.begins_with("ff") and ip!="::" and (allow_loopback or ip!="::1")
	var first=int(ip.split(".")[0])
	return first>0 and first<224 and (allow_loopback or first!=127)
func remote(sdp,list):
	if broken: return
	if not remote_set:
		if not sdp is String or sdp.length()>6000 or not sdp.contains("a=fingerprint:"): return
		var lines=[]
		for line in sdp.split("\n"):
			if not line.begins_with("a=candidate:") or usable(line.strip_edges()): lines.append(line)
		remote_set=true
		if pc.set_remote_description("answer" if offerer else "offer","\n".join(lines))!=OK:
			broken=true
			return
	if not list is Array: return
	for item in list:
		if known.size()>=24: return
		if not item is Array or item.size()!=3 or not item[0] is String or not item[2] is String or known.has(item[2]): continue
		if item[0].length()>16 or not usable(item[2]): continue
		known[item[2]]=true
		pc.add_ice_candidate(item[0],int(item[1]),item[2])
func is_open(): return not broken and event_channel and event_channel.get_ready_state()==OPEN and state_channel.get_ready_state()==OPEN
# No answer for a while means state is piling up somewhere on the path. Keep only a trickle
# until answers return, so an outage or a full router queue does not replay old positions.
func choked(now):
	return answered_at>0 and now-answered_at>450+3*maxf(0.,rtt)
func send_state(op,payload):
	if not is_open(): return false
	var now=Time.get_ticks_msec()
	if op>PONG and choked(now):
		if now<trickle:
			skipped+=1
			return false
		trickle=now+200
	if payload.size()>MAX_STATE or state_channel.get_buffered_amount()>4096:
		skipped+=1
		return false
	seq+=1
	var head=PackedByteArray()
	head.resize(5)
	head[0]=op
	head.encode_u32(1,seq)
	return put(state_channel,head+payload)
func send_event(op,payload):
	if not is_open() or payload.size()>MAX_EVENT or event_channel.get_buffered_amount()>262144: return false
	return put(event_channel,PackedByteArray([op])+payload)
func put(channel,bytes):
	if channel.put_packet(bytes)!=OK: return false
	tx_packets+=1
	tx_bytes+=bytes.size()
	return true
func poll(now):
	if broken: return
	pc.poll()
	if not opened and is_open():
		opened=now
		heard=now
	# Read first. A closing peer's last message arrives together with the close.
	if opened: read(now)
	var link=pc.get_connection_state()
	if link==WebRTCPeerConnection.STATE_FAILED or link==WebRTCPeerConnection.STATE_CLOSED or (opened and not is_open()):
		broken=true
		return
	if not opened: return
	if now>=next_ping:
		next_ping=now+200
		ping_id=(ping_id+1)&65535
		probes+=1
		var body=PackedByteArray([0,0,0])
		body.encode_u16(0,ping_id)
		body[2]=clampi(roundi(flow.percent(now)*2.),0,255)
		if send_state(PING,body): pings[ping_id]=Time.get_ticks_usec()
		for id in pings.keys():
			if Time.get_ticks_usec()-pings[id]>2000000:
				pings.erase(id)
				timeouts+=1
func read(now):
	for channel in [event_channel,state_channel]:
		for i in mini(512,channel.get_available_packet_count()):
			var bytes=channel.get_packet()
			if not intake.allow(500,400) or not volume.allow(400000,400000,bytes.size()):
				rejected+=1
				continue
			receive(bytes,channel==state_channel,now)
func receive(bytes,numbered,now):
	var head=5 if numbered else 1
	if bytes.size()<head or bytes.size()>MAX_EVENT+1:
		rejected+=1
		return
	heard=now
	rx_packets+=1
	rx_bytes+=bytes.size()
	var op=bytes[0]
	if numbered and not flow.accept(bytes.decode_u32(1),op,op>PONG): return
	var payload=bytes.slice(head)
	if op==PING and payload.size()==3:
		far_loss=payload[2]*.5
		send_state(PONG,payload.slice(0,2))
	elif op==PONG and payload.size()==2:
		var id=payload.decode_u16(0)
		if pings.has(id):
			var ms=(Time.get_ticks_usec()-pings[id])*.001
			pings.erase(id)
			answered_at=now
			if rtts: jitter+=(absf(ms-rtts[-1])-jitter)/16.
			rtts.append(ms)
			if rtts.size()>150: rtts.pop_front()
			rtt=ms if rtt<0. else lerpf(rtt,minf(ms,1000.),.125)
	elif op>PONG and inbound.size()<512: inbound.append([op,payload,numbered])
# Percentile of recent round trips. Includes the time both games take to reach their next frame.
func quantile(q):
	if not rtts: return -1.
	var sorted=rtts.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(sorted.size()*q)-1,0,sorted.size()-1)]
func close():
	broken=true
	if pc: pc.close()
