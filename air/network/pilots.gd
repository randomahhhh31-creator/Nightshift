extends Node
const API="https://nightshift-racing-31.playfulcuckoo256.chatgpt.site/v1"
var g
var friends=preload("res://network/friends.gd").new()
var identity=preload("res://network/identity.gd").new()
var http=HTTPRequest.new()
var online=false
var next=0
var busy=false
var nick="RAVEN"
var rename_pending=false
var best=0
var board=[]
var history=[]

var status="Connecting"
var pairing=""
var names={}
var last_chat={}
var announced=""
var sync_at=0
var cfg=ConfigFile.new()
func setup(game):
	g=game
	cfg.load("user://pilot.cfg")
	nick=cfg.get_value("pilot","nick","RAVEN"+str(randi_range(100,999)))
	best=cfg.get_value("pilot","best",0)
	rename_pending=cfg.get_value("pilot","rename",false)
	g.player.callsign=nick
	board=cfg.get_value("pilot","scores",[])
	for row in board: row.online=0
	add_child(http)
	friends.attach(self)
	if g.smoke or DisplayServer.get_name()=="headless": return
	http.timeout=10
	http.request_completed.connect(received)
	online=identity.start("user://pilot_identity")
	save()
func save():
	cfg.set_value("pilot","nick",nick)
	cfg.set_value("pilot","best",best)
	cfg.set_value("pilot","rename",rename_pending)
	cfg.set_value("pilot","scores",board)
	cfg.save("user://pilot.cfg")
func rename_pilot(raw):
	var name_clean=clean(raw,12)
	if name_clean=="" or name_clean==nick: return
	nick=name_clean
	g.player.callsign=nick
	rename_pending=true
	next=0
	save()
func sync(op="sync",code=""):
	if busy or not online: return
	var data={"scope":"nightshift-account-v1","air":true,"op":op,"code":code.strip_edges().to_lower(),"nick":nick,"rename":rename_pending and op!="link","best":best,"ts":int(Time.get_unix_time_from_system()),"nonce":identity.crypto.generate_random_bytes(16).hex_encode()}
	next=Time.get_ticks_msec()+18000
	busy=http.request(API,["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify(identity.seal(data)))==OK
	http.set_meta("name",nick)
	status="Syncing" if busy else "Offline"
func received(result,response,_headers,body):
	busy=false
	var data=JSON.parse_string(body.get_string_from_utf8()) if result==HTTPRequest.RESULT_SUCCESS else null
	if response!=200 or not data is Dictionary or not data.has("pilots"):
		status="Link expired or invalid" if response in [400,409] else "Offline / retrying"
		for row in board: row.online=0
	else:
		board=data.pilots
		if nick==http.get_meta("name"):
			rename_pending=false
			nick=clean(data.nick,12)
			g.player.callsign=nick
		best=maxi(best,int(data.best))
		if data.code!="": pairing=data.code
		status="Connected"
		save()
	if g.panel.visible: g.panel.update_board()
func _process(_dt):
	if not g: return
	var now=Time.get_ticks_msec()
	if g.player.kills*100>best and not g.safe:
		best=g.player.kills*100
		if online: save()
		next=mini(next,now+3000)
	if online:
		friends.tick(now,_dt)
		if now>=next: sync()
	if g.net.joined and (now>=sync_at or announced!=nick):
		announced=nick
		sync_at=now+8000
		if g.net.server: roster()
		else:
			send(1,30,encode_text(nick))
			send(1,37,[g.airframe,g.kit_of(g.airframe)])
func send(id,op,v):
	var n=g.net
	if n.room: n.send_to(id,op,v)
	elif n.relay:
		n.relay.send(op,v)
	elif n.lan:
		n.lan.transfer_mode=MultiplayerPeer.TRANSFER_MODE_RELIABLE
		n.lan.transfer_channel=1
		n.send_to(id,op,v)
		n.lan.transfer_channel=0
		n.lan.transfer_mode=MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
func broadcast(op,v):
	for id in g.net.slots: send(id,op,v)
func roster():
	broadcast(38,[g.weather.sky])
	for i in g.actors.size():
		if not g.actors[i].get_meta("ai",false): broadcast(31,[i]+encode_text(g.actors[i].callsign))
func log_line(text):
	history.append(text)
	if history.size()>30: history.pop_front()
	g.comms.hear(text)
	if g.panel.visible: g.panel.update_chat()
func post(text):
	var line=clean(text,100)
	if line=="" or not g.net.joined: return
	if g.net.server: deliver(1,nick,line)
	else: send(1,32,encode_text(line))
func deliver(id,who,line):
	var now=Time.get_ticks_msec()
	if now-last_chat.get(id,-1000)<600 or line=="": return
	last_chat[id]=now
	var msg=who+"  ›  "+line
	log_line(msg)
	broadcast(33,encode_text(msg))
func handle(id,op,v):
	if g.net.server:
		if not g.net.slots.has(id): return
		var j=g.net.slots[id].jet
		if op==30:
			var name_clean=decode_text(v,12)
			if name_clean!="" and j.callsign!=name_clean:
				j.callsign=name_clean
				sync_at=0
		elif op==37 and v.size()==2 and v[1]>=0 and v[1]<32768 and v[0]>=0 and v[0]<g.Jet.FRAMES.size():
			var kit=g.Jet.Stores.clean(g.Jet.FRAMES[int(v[0])],int(v[1])) # Never trust what a guest says it can carry
			j.set_meta("frame",int(v[0]))
			j.set_meta("kit",kit)
			if (j.frame_id!=int(v[0]) or j.stores.kit!=kit) and (g.net.waiting or g.scenario<j.get_meta("fresh",0.)): # Too late once it has flown a while
				if j.frame_id!=int(v[0]): g.refit(j,int(v[0]))
				j.stores.fit(j.frame,j.hull,kit)
				j.skin.hang()
		elif op==32: deliver(id,j.callsign,decode_text(v,100))
	elif (g.net.relay or id==1) and v.size()>0:
		if op==31 and v[0]>=0 and v[0]<12: names[int(v[0])]=decode_text(v.slice(1),12)
		if op==38 and v.size()==1: g.weather.sky=clampi(int(v[0]),0,g.weather.SKIES.size()-1)
		if op==33: log_line(decode_text(v,120))
		if op==39 and v.size()==1: g.arena.seekers.heard(int(v[0]))
		if op==36 and v.size()==3: g.arena.confirm(clampi(int(v[1]),0,7),v[2]>.5)
		if op==40 and v.size()>1: g.player.set_meta("death",{"by":clampi(int(v[0]),-2,g.actors.size()-1),"range":maxf(0.,v[1]),"weapon":decode_text(v.slice(2),24)})
func clean(value,limit):
	var result=""
	for ch in value:
		var u=ch.unicode_at(0)
		if u>=32 and u!=127 and not (u>=0x200b and u<=0x200f) and not (u>=0x2028 and u<=0x202e) and not (u>=0x2066 and u<=0x2069):
			result+=ch
		if result.length()>=limit: break
	return result.strip_edges()
func encode_text(value):
	return Array(value.to_utf8_buffer())
func decode_text(data,limit):
	if data.size()>limit*4: return ""
	var bytes=PackedByteArray()
	for x in data:
		if x<0 or x>255: return ""
		bytes.append(int(x))
	return clean(bytes.get_string_from_utf8(),limit)
