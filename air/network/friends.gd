extends RefCounted
# Separate presence channel. Never put a plaintext invite on the public feed.
class Feed extends "res://network/room_relay.gd":
	var events=[]
	func connect_feed(topic):
		inbox=field(topic+"/+")
		outbox=field(topic+"/live")
		socket.supported_protocols=PackedStringArray(["mqtt"])
		socket.inbound_buffer_size=131072
		if socket.connect_to_url(URL)!=OK: error="Unavailable"
	func parse(kind,data):
		if kind not in [48,49]:
			super.parse(kind,data)
		elif online and data.size()>2:
			var offset=2+data[0]*256+data[1]
			if offset<data.size(): receive(data.slice(offset))
	func receive(data,_udp=false):
		if data.size()>2500 or events.size()>=128 or not ingress.allow(50,100): return
		var item=JSON.parse_string(data.get_string_from_utf8())
		if item is Dictionary: events.append(item)
	func publish(item):
		if online: write(48,outbox+JSON.stringify(item).to_utf8_buffer())
var p
var owner=""
var aliases={}
var contacts={}
var names={}
var people={}
var feed
var request=HTTPRequest.new()
var pending=[]
var due=0
var retry=0
var next_live=0
var invite={}
var notice=""
var syncing=false
func attach(pilots):
	p=pilots
	p.add_child(request)
	request.timeout=10
	request.request_completed.connect(done)
func action(id,op):
	if pending.size()<10: pending.append({"op":op,"target":id})
	due=0
	notice="Syncing friends…"
func done(result,code,_headers,bytes):
	syncing=false
	var d=JSON.parse_string(bytes.get_string_from_utf8()) if result==0 else null
	if code!=200 or not d is Dictionary or not d.has("contacts"):
		notice="Friends unavailable · retrying"
		return
	if request.get_meta("action") and pending: pending.pop_front()
	if pending: due=0
	owner=d.owner
	aliases.clear()
	for a in d.aliases: aliases[a.id]=a.owner
	contacts.clear()
	names.clear()
	for driver in d.drivers: names[driver.id]=driver.nick
	for c in d.contacts:
		var id=c.dst if c.src==owner else c.src
		if id!=owner: contacts[id]="friend" if contacts.has(id) else ("sent" if c.src==owner else "incoming")
	if notice.begins_with("Syncing") or notice.begins_with("Friends unavailable"): notice=""
	if p.g.panel.visible: p.g.panel.update_board()
func tick(now,dt):
	if not syncing and now>=due:
		var body=pending.front().duplicate() if pending else {"op":"sync"}
		body.merge({"scope":"nightshift-account-v1","nick":p.nick,"ts":int(Time.get_unix_time_from_system()),"nonce":p.identity.crypto.generate_random_bytes(16).hex_encode()})
		request.set_meta("action",not pending.is_empty())
		syncing=request.request(p.API,["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify(p.identity.seal(body)))==OK
		due=now+12000
	if invite and invite.until<now: invite.clear()
	if not feed:
		if now<retry: return
		feed=Feed.new()
		feed.connect_feed("nightshift/air/5/pilots")
	feed.poll(dt)
	if feed.error:
		feed.socket.close()
		feed=null
		retry=now+9000
		return
	if not feed.online: return
	if now>=next_live:
		feed.publish(p.identity.seal({"kind":"live","ts":Time.get_unix_time_from_system()}))
		next_live=now+4500
		for id in people.keys():
			if people[id].until<now: people.erase(id)
	for i in mini(4,feed.events.size()):
		var row=p.identity.unpack(feed.events.pop_front())
		if row: receive(row,now)
func receive(row,now):
	var id=aliases.get(row.id,row.id)
	if contacts.get(id)!="friend": return
	if row.get("kind")=="live": people[row.id]={"key":row.key,"until":now+15500}
	elif row.get("kind")=="invite" and row.get("invite") is String:
		var cipher=Marshalls.base64_to_raw(row.invite)
		if cipher.size()!=256: return
		var code=p.identity.crypto.decrypt(p.identity.key,cipher).get_string_from_utf8()
		if code.length()!=24 or not code.is_valid_hex_number(): return
		if code==refused or (p.g.net.started and code==p.g.net.code): return
		invite={"from":id,"code":code,"until":now+45000}
		p.g.comms.ring()
		p.g.panel.update_board()
var refused="" # The code of the last invite that was turned down
func decline():
	if invite: refused=invite.code
	invite.clear()
	p.g.panel.update_board()
func called(id):
	for row in p.board:
		if row.get("id")==id: return p.clean(str(row.nick),12)
	return p.clean(str(names.get(id,"Pilot "+str(id).left(5))),12)
func send_invite(id):
	var n=p.g.net
	if not feed or not feed.online or contacts.get(id)!="friend":
		notice="Waiting for invite connection"
		return
	if n.started and Time.get_ticks_msec()>n.expires:
		notice="Invite expired. Reopen the room."
		return
	if n.started and (not n.server or not n.online or (n.joined and not n.room)):
		notice="Leave your current match first"
		return
	var sent=false
	for device in people:
		if aliases.get(device,device)!=id or people[device].until<Time.get_ticks_msec(): continue
		var key=CryptoKey.new()
		if key.load_from_string(people[device].key,true)!=OK: continue
		if not n.started: n.open(p.g,true,true)
		if n.code=="":
			notice="Read the note about online play, then invite again"
			return
		var encrypted=p.identity.crypto.encrypt(key,n.code.to_utf8_buffer())
		feed.publish(p.identity.seal({"kind":"invite","to":device,"invite":Marshalls.raw_to_base64(encrypted),"ts":Time.get_unix_time_from_system()}))
		sent=true
	notice="Invite sent · waiting for pilot" if sent else "Friend not connected yet · retry in a few seconds"
func accept():
	if invite and invite.until>Time.get_ticks_msec() and contacts.get(invite.from)=="friend" and not p.g.net.started:
		p.g.net.open(p.g,false,true,invite.code)
		invite.clear()
		p.g.panel.page("Multiplayer")
