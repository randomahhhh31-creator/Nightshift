extends RefCounted
# A player-hosted star of direct connections. Guests connect only to the host, so guests learn
# the host's address and the host learns theirs, but guests do not learn each other's.
# Setup travels over signal messages. Everything after that is peer to peer.
const Config=preload("res://p2p/config.gd")
const Native=preload("res://p2p/native.gd")
const Mqtt=preload("res://p2p/mqtt.gd")
const Seal=preload("res://p2p/seal.gd")
const Peer=preload("res://p2p/peer.gd")
const Bucket=preload("res://p2p/bucket.gd")
const PROTOCOL=1
# Operations 3 to 15 belong to the room. Games use 16 and up.
const WELCOME=3
const CONFIRM=4
const BYE=5
const FIRST_GAME_OP=16
const ATTEMPT_MS=10000
const ATTEMPTS=3
const SILENCE_MS=5000
const GRACE_MS=25000
class Seat:
	var peer
	var spare # Replacement connection being set up while the old one may still recover.
	var token=PackedByteArray()
	var offered=PackedByteArray()
	var joined=false
	var since=0
var app=""
var host=false
var me=0
var limit=11
var accepting=true
var signal_link
var seal
var seats={}
var packets=[]
var events=[]
var error=""
var message="Connecting to the signaling server"
var attempts=0
var retired_sids={}
var admission=Bucket.new()
var answered=false
var lost_since=0
var crypto=Crypto.new()
var closed_at=0
func make_signal(): return Mqtt.new()
func open(application,code,as_host,max_guests=11):
	app=application
	host=as_host
	limit=max_guests
	me=0 if host else randi_range(2,16777215)
	if not Native.ready():
		error="Direct play is unavailable. "+Native.problem
		return
	seal=Seal.new(app,code,host)
	signal_link=make_signal()
	var c=Config.all()
	signal_link.user=c.broker_user
	signal_link.password=c.broker_password
	signal_link.open(c.broker,seal.topics[1],seal.topics[0])
	if not host:
		seats[0]=Seat.new()
		seats[0].since=Time.get_ticks_msec()
func connected(id=0): return seats.has(id) and seats[id].joined and seats[id].peer and seats[id].peer.is_open()
func ids():
	return seats.keys().filter(func(id): return seats[id].joined)
func quiet_for(id=0):
	return Time.get_ticks_msec()-seats[id].peer.heard if seats.has(id) and seats[id].peer else 1<<30
func send(id,op,payload,reliable=true):
	if not seats.has(id) or not seats[id].joined or not seats[id].peer: return false
	return seats[id].peer.send_event(op,payload) if reliable else seats[id].peer.send_state(op,payload)
func broadcast(op,payload,reliable=true):
	for id in ids(): send(id,op,payload,reliable)
func poll(dt):
	if error!="" or not signal_link: return
	signal_link.poll(dt)
	if not signal_link.ever_online and signal_link.failures>=4:
		error="Cannot reach the signaling server. Check your internet connection."
		return
	if host and not seats: message="Waiting for players" if signal_link.online else "Connecting to the signaling server"
	var now=Time.get_ticks_msec()
	while signal_link.inbound:
		var item=seal.open(signal_link.inbound.pop_front())
		if item: signaled(item,now)
	for id in seats.keys():
		var seat=seats[id]
		for peer in [seat.peer,seat.spare]:
			if not peer: continue
			peer.poll(now)
			pump(id,peer,now)
		if seat.spare and seat.spare.is_open(): promote(id,seat)
		if seat.peer: drain(id,seat,now)
		if not seats.has(id) or error!="": continue
		if host: tend_guest(id,seat,now)
		else: tend_host(seat,now)
func promote(_id,seat):
	if seat.peer: seat.peer.close()
	seat.peer=seat.spare
	seat.spare=null
	if host: welcome(seat)
func welcome(seat):
	seat.offered=crypto.generate_random_bytes(16)
	seat.peer.send_event(WELCOME,seat.offered)
func drain(id,seat,now):
	var peer=seat.peer
	while peer.inbound:
		var item=peer.inbound.pop_front()
		match item[0]:
			WELCOME:
				if host or item[2] or item[1].size()!=16: continue
				seat.token=item[1]
				peer.send_event(CONFIRM,PackedByteArray())
				arrive(id,seat)
			CONFIRM:
				if not host or item[2] or not seat.offered: continue
				seat.token=seat.offered
				seat.offered=PackedByteArray()
				arrive(id,seat)
			BYE:
				if host: depart(id)
				else: error="The host closed the room."
				return
			_:
				if item[0]>=FIRST_GAME_OP and seat.joined and packets.size()<4096: packets.append([id,item[0],item[1],item[2]])
	if peer.is_open() and now-peer.heard<SILENCE_MS: seat.since=now
func arrive(id,seat):
	events.append(["resumed" if seat.joined else "joined",id])
	seat.joined=true
	attempts=0
	message="Connected directly"
func depart(id):
	var seat=seats[id]
	for peer in [seat.peer,seat.spare]:
		if peer: peer.close()
	seats.erase(id)
	if seat.joined: events.append(["left",id])
# Host side: keep a seat through short outages, then release it.
func tend_guest(id,seat,now):
	if seat.spare and (seat.spare.broken or now-seat.spare.born>ATTEMPT_MS+4000):
		seat.spare.close()
		seat.spare=null
	if now-seat.since>(GRACE_MS if seat.joined else ATTEMPT_MS+4000): depart(id)
# Guest side: start, retry and give up with a reason the player can act on.
func tend_host(seat,now):
	var healthy=seat.peer and seat.peer.is_open() and now-seat.peer.heard<SILENCE_MS
	if healthy:
		if seat.spare:
			seat.spare.close()
			seat.spare=null
		attempts=0
		lost_since=0
		return
	if seat.joined:
		if not lost_since:
			lost_since=now
			message="Connection interrupted. Reconnecting"
		if now-lost_since>GRACE_MS:
			error="Connection to the host was lost."
			return
	if not signal_link.online:
		if not seat.joined and not seat.spare: message="Connecting to the signaling server"
		if not seat.spare: return
	if seat.spare and not seat.spare.broken and now-seat.spare.born<ATTEMPT_MS: return
	if seat.spare:
		seat.spare.close()
		seat.spare=null
	if not seat.joined and attempts>=(2 if answered else ATTEMPTS):
		error=("The networks blocked a direct connection. Try another network such as a phone hotspot on either side, or swap who hosts." if answered else "No answer from the host. Check the code and that the room is still open.")
		return
	attempts+=1
	if not seat.joined: message="Looking for the host" if attempts==1 else "Trying again (%d of %d)"%[attempts,2 if answered else ATTEMPTS]
	seat.spare=Peer.new()
	seat.spare.start(Config.ice_servers(),true,crypto.generate_random_bytes(8).hex_encode())
# Each message repeats the whole setup state, so a lost one only costs time.
func pump(id,peer,now):
	if peer.opened or peer.broken or peer.description=="" or (now<peer.repeat and not (peer.dirty and now>=peer.dirty)): return
	peer.dirty=0
	peer.repeat=now+(2000 if host else 1500)
	var item={"v":PROTOCOL,"g":id if host else me,"s":peer.sid,"d":peer.description,"c":peer.candidates}
	if not host and seats[0].token: item.r=proof(seats[0].token,peer.sid)
	tell(peer.sid,item)
func tell(key,item):
	var payload=seal.close(item)
	while payload.size()>Seal.LIMIT and item.c.size()>1:
		item.c=item.c.slice(0,-1)
		payload=seal.close(item)
	signal_link.publish(key,payload)
# Ties a reconnect to the seat it belongs to. Only that guest and the host ever see the token.
func proof(token,sid): return crypto.hmac_digest(HashingContext.HASH_SHA256,token,sid.to_utf8_buffer()).hex_encode()
func signaled(m,now):
	if not m.get("s") is String or m.s.length()!=16 or not m.get("g") is float: return
	var id=int(m.g)
	if host: offered(id,m,now)
	elif id==me and seats[0].spare and seats[0].spare.sid==m.s:
		if m.get("no") is String:
			match m.no:
				"full": error="The room is full."
				"closed": error="The room is no longer accepting drivers." if app=="racing" else "The room is no longer accepting pilots."
				"version": error="Different game versions. Both players need the same build."
				_: error="The host refused the connection."
			return
		answered=true
		if not seats[0].joined: message="Host found. Opening a direct connection"
		seats[0].spare.remote(m.get("d"),m.get("c"))
func offered(id,m,now):
	if id<2 or id>16777215: return
	var seat=seats.get(id)
	if seat:
		for peer in [seat.spare,seat.peer]:
			if peer and peer.sid==m.s:
				peer.remote(m.get("d"),m.get("c"))
				return
	if retired_sids.has(m.s) or not admission.allow(4,14): return
	if m.get("v")!=float(PROTOCOL):
		refuse(id,m.s,"version")
		return
	if seat and seat.joined:
		if not m.get("r") is String or not crypto.constant_time_compare(proof(seat.token,m.s).to_utf8_buffer(),m.r.to_utf8_buffer()): return
	elif not seat:
		if not accepting:
			refuse(id,m.s,"closed")
			return
		if seats.size()>=limit:
			refuse(id,m.s,"full")
			return
		seat=Seat.new()
		seats[id]=seat
	if retired_sids.size()>=512: retired_sids.erase(retired_sids.keys()[0])
	retired_sids[m.s]=true
	if not seat.joined: seat.since=now
	if seat.spare: seat.spare.close()
	seat.spare=Peer.new()
	seat.spare.start(Config.ice_servers(),false,m.s)
	seat.spare.remote(m.get("d"),m.get("c"))
func refuse(id,sid,why): signal_link.publish(sid,seal.close({"v":PROTOCOL,"g":id,"s":sid,"no":why}))
func close():
	for id in seats.keys():
		var seat=seats[id]
		if seat.joined and seat.peer: seat.peer.send_event(BYE,PackedByteArray())
		for peer in [seat.peer,seat.spare]:
			if peer: peer.close()
	seats.clear()
	if signal_link: signal_link.close()
	if error=="": error="Closed"
# Totals and quality for one connection, for the HUD, logs and tests.
func stats(id=0):
	if not seats.has(id) or not seats[id].peer: return {}
	var p=seats[id].peer
	return {"rtt":p.rtt,"p50":p.quantile(.5),"p95":p.quantile(.95),"p99":p.quantile(.99),"jitter":p.jitter,
		"loss_in":p.flow.percent(Time.get_ticks_msec()),"loss_out":p.far_loss,"tx_bytes":p.tx_bytes,"rx_bytes":p.rx_bytes,
		"tx_packets":p.tx_packets,"rx_packets":p.rx_packets,"skipped":p.skipped,"rejected":p.rejected,"reordered":p.flow.reordered,
		"duplicates":p.flow.duplicates,"stale":p.flow.stale,"missing":p.flow.missing,"confirmed":p.flow.confirmed,"timeouts":p.timeouts,"probes":p.probes}
