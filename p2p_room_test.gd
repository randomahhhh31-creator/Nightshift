extends SceneTree
# Real WebRTC connections on this computer. Only the signaling broker is replaced, by an
# in-memory wire that can lose, repeat and record setup messages.
const Room=preload("res://p2p/room.gd")
const Peer=preload("res://p2p/peer.gd")
const Seal=preload("res://p2p/seal.gd")
class Wire:
	static var all=[]
	static var loss=0.
	static var log=[]
	var user=""
	var password=""
	var online=false
	var ever_online=false
	var failures=0
	var inbound=[]
	var a=""
	var b=""
	func open(_url,topic_in,topic_out):
		a=topic_in
		b=topic_out
		online=true
		ever_online=true
		all.append(self)
	func publish(_key,payload):
		log.append([b,payload])
		if randf()<loss: return
		for w in all:
			if w.a==b: w.inbound.append(payload)
	func poll(_dt): pass
	func close():
		online=false
		all.erase(self)
class TestRoom extends Room:
	func make_signal(): return Wire.new()
var rooms=[]
func _initialize(): call_deferred("run")
func room(code,host,limit=11):
	var r=TestRoom.new()
	r.open("racing",code,host,limit)
	rooms.append(r)
	return r
func until(test,ms):
	var end=Time.get_ticks_msec()+ms
	while Time.get_ticks_msec()<end:
		for r in rooms: r.poll(1./60.)
		if test.call(): return true
		await process_frame
	return false
func check(ok,what):
	if ok: return
	print("P2P ROOM FAILED ",what," ",rooms.map(func(r): return [r.message,r.error,r.events]))
	quit(1)
	OS.kill(OS.get_process_id())
func names(r): return r.events.map(func(e): return e[0])
func run():
	seed(7)
	Peer.allow_loopback=true
	var code="AB".repeat(12)
	# Setup survives heavy signaling loss, and eleven guests fill the room.
	Wire.loss=.3
	var host=room(code,true,11)
	var guests=[]
	for i in 11: guests.append(room(code,false))
	var t=Time.get_ticks_msec()
	check(await until(func(): return host.ids().size()==11 and guests.all(func(g): return g.connected()),25000),"join")
	print("11 guests joined in ",Time.get_ticks_msec()-t," ms with 30% setup loss, ",Wire.log.size()," setup messages")
	Wire.loss=0.
	var late=room(code,false)
	check(await until(func(): return late.error!="",9000) and late.error.contains("full"),"full room")
	rooms.erase(late)
	late.close()
	# Both channels, both directions, and nothing more on the signaling wire.
	var setup=Wire.log.size()
	for g in guests:
		for i in 40: g.send(0,20,PackedByteArray([i]))
		g.send(0,21,PackedByteArray([1,2,3]),false)
	host.broadcast(22,PackedByteArray([9,9]))
	check(await until(func(): return host.packets.size()>=11*41 and guests.all(func(g): return g.packets.size()==1),4000),"delivery")
	for id in host.ids():
		var ordered=host.packets.filter(func(p): return p[0]==id and p[1]==20).map(func(p): return p[2][0])
		check(ordered==range(40),"event order")
	check(Wire.log.size()==setup,"game data reached the signaling wire")
	var huge=PackedByteArray()
	huge.resize(2000)
	check(not host.send(host.ids()[0],23,huge,false),"oversized state accepted")
	# A lost link keeps its seat and resumes with proof. A thief without the token does not.
	var victim=guests[0]
	var id=victim.me
	host.events.clear()
	victim.events.clear()
	var thief=room(code,false)
	thief.me=id
	await until(func(): return false,2500)
	check(not thief.connected() and victim.connected(),"seat theft")
	thief.error="done"
	rooms.erase(thief)
	thief.close()
	victim.seats[0].peer.close()
	t=Time.get_ticks_msec()
	check(await until(func(): return names(victim).has("resumed") and names(host).has("resumed"),9000),"resume")
	check(not names(host).has("left") and host.ids().size()==11,"seat kept")
	print("resumed in ",Time.get_ticks_msec()-t," ms")
	# Replayed setup traffic must not create or disturb connections.
	var old=Wire.log.duplicate()
	var before=host.seats.size()
	for item in old:
		for w in Wire.all:
			if w.a==item[0] and w.inbound.size()<64: w.inbound.append(item[1])
	await until(func(): return false,600)
	check(host.seats.size()==before and host.ids().size()==11 and guests.all(func(g): return g.connected()),"replay")
	# Clean leave, then host closing.
	host.events.clear()
	guests[1].close()
	rooms.erase(guests[1])
	check(await until(func(): return names(host).has("left"),3000),"leave")
	host.close()
	rooms.erase(host)
	guests.remove_at(1)
	check(await until(func(): return guests.all(func(g): return g.error.contains("closed")),3000),"host close")
	for g in guests: g.close()
	rooms.clear()
	# Sealing and candidate policy.
	var one=Seal.new("racing",code,true)
	var two=Seal.new("racing",code,false)
	var bytes=one.close({"s":"x"})
	check(two.open(bytes)=={"s":"x"} and one.open(bytes)==null and Seal.new("air",code,false).open(bytes)==null,"keys")
	bytes[20]^=1
	check(two.open(bytes)==null and two.open(PackedByteArray([1,2]))==null,"tamper")
	Peer.allow_loopback=false
	var c="candidate:1 1 UDP 2122 %s 5000 typ host"
	check(Peer.usable(c%"192.168.1.4") and Peer.usable(c%"2401::5"),"candidate")
	for bad in ["127.0.0.1","0.0.0.0","239.1.1.1","::1","ff02::1","evil.example","255.255.255.255"]: check(not Peer.usable(c%bad),"candidate "+bad)
	check(not Peer.usable("candidate:1 1 TCP 1 10.0.0.1 9 typ host"),"tcp candidate")
	# Both games must carry the same transport.
	if DirAccess.dir_exists_absolute("res://air/p2p"):
		for name in DirAccess.get_files_at("res://p2p"):
			if name.ends_with(".gd"): check(FileAccess.get_sha256("res://p2p/"+name)==FileAccess.get_sha256("res://air/p2p/"+name),"air/p2p/"+name+" differs")
	print("P2P ROOM PASS")
	quit()
