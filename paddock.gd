extends RefCounted
# Separate presence channel. Never put a plaintext invite on the public feed.
class Feed extends "res://room_relay.gd":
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
	func retain(topic,id,item):
		if online:
			seq=seq%65535+1
			write(51,field(topic+"/"+id)+PackedByteArray([seq>>8,seq&255])+JSON.stringify(item).to_utf8_buffer())
var cloud=preload("res://cloud_account.gd").new()
func contacts():
	return cloud.contacts if cloud.owner!="" else directory.contacts
func relation_state(id):
	return contacts().get(id,{}).get("state","")
func my_id():
	return cloud.owner if cloud.owner else uid
func live(id):
	for device in people:
		if cloud.aliases.get(device,device)==id: return true
	return false
var directory=preload("res://driver_directory.gd").new()
var prefix="user://driver15"
var friends=false
var confirm=""
var feed
var g
var key
var pub=""
var uid=""
var people={}
var enabled=true
var shown=false
var page=0
var circuit=0
var next=0
var retry=0
var offer={}
var target={}
var sent=0
var expires=0
var topic="nightshift/live/15/drivers"
var status="Connecting"
var crypto=Crypto.new()
var last_invite=0
var republish_at=0
func attach(game):
	g=game
	cloud.attach(self)
	enabled=g.store.get_value("profile","presence",true)
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().has("--touch"): enabled=false
func available():
	return g.mode=="menu" and not g.link.panel and not g.link.active
func self_row():
	var laps=[]
	for i in g.Course.NAMES.size(): laps.append(roundi(g.store.get_value("time","course_%d"%i,0.)*1000.))
	return {"id":uid,"key":pub,"nick":g.link.username,"laps":laps,"free":available(),"time":Time.get_ticks_msec()}
func tick():
	if not enabled and not shown: return
	var now=Time.get_ticks_msec()
	if enabled and key: cloud.tick(now)
	if not feed:
		if now<retry: return
		if not key:
			if not directory.start(prefix):
				status="Profile unavailable"
				enabled=false
				return
			key=directory.key
			pub=directory.pub
			uid=directory.uid
		if not enabled: return
		directory.last_publish=""
		feed=Feed.new()
		feed.connect_feed(topic)
		next=0
		status="Connecting"
	feed.poll(g.get_process_delta_time())
	if feed.error:
		feed.socket.close()
		feed=null
		status="Reconnecting"
		people.clear()
		retry=now+6000
		return
	if not feed.online: return
	status="Live"
	if now>=next:
		next=now+5000
		var row=self_row()
		people[uid]=row
		directory.remember(row)
		var record={"kind":"record","nick":row.nick,"laps":directory.records[uid].laps}
		if record.laps.max()>0 and (directory.last_publish!=JSON.stringify(record) or now>=republish_at):
			directory.last_publish=JSON.stringify(record)
			republish_at=now+60000
			record.ts=Time.get_unix_time_from_system()
			feed.retain(topic,uid,directory.seal(record))
		feed.publish(directory.seal({"kind":"live","nick":row.nick,"laps":row.laps,"free":row.free,"ts":Time.get_unix_time_from_system()}))
	for i in mini(5,feed.events.size()):
		var envelope=feed.events.pop_front()
		var item=directory.unpack(envelope)
		if item:
			receive(item,now,envelope)
	directory.sync(feed,people,now)
	for id in people.keys():
		if now-people[id].time>16500: people.erase(id)
	if offer and (now>offer.until or not available()): offer={}
	if target:
		if (g.link.active and not g.link.grid) or (not g.link.relay and not is_instance_valid(g.link.warning)) or now>expires or now>g.link.expires_at:
			target={}
		elif g.link.relay and g.link.ready_online and now>=sent:
			sent=now+4500
			var recipient=CryptoKey.new()
			if recipient.load_from_string(target.key,true)==OK:
				var sealed=crypto.encrypt(recipient,g.link.code.to_utf8_buffer())
				feed.publish(directory.seal({"kind":"invite","to":target.id,"invite":Marshalls.raw_to_base64(sealed),"ts":Time.get_unix_time_from_system()}))
func receive(row,now,envelope={}):
	if row.get("kind")=="friend" and row.get("to")==uid:
		if not people.has(row.id) or not row.get("message") is String or row.message.length()!=344: return
		var encrypted=Marshalls.base64_to_raw(row.message)
		if encrypted.size()!=256: return
		var relation=JSON.parse_string(crypto.decrypt(key,encrypted).get_string_from_utf8())
		if relation is Dictionary:
			relation.id=row.id
			directory.handle(relation,people[row.id].nick)
		return
	if row.get("to")==uid and available() and people.has(row.id) and now>=last_invite:
		var raw=row.get("invite")
		if not raw is String or raw.length()!=344: return
		last_invite=now+2000
		var data=Marshalls.base64_to_raw(raw)
		if data.size()!=256: return
		var code=crypto.decrypt(key,data).get_string_from_utf8()
		if code.length()==24 and code.is_valid_hex_number() and code!=ignored:
			offer={"nick":people[row.id].nick,"code":code,"until":now+15000}
		return
	var id=row.get("id")
	if not id is String or id==uid or id.length()!=20: return
	if row.get("kind")=="bye":
		people.erase(id)
		return
	if not row.get("key") is String or row.key.length()>550 or row.key.sha256_text().left(20)!=id: return
	if not row.get("nick") is String or row.get("kind") not in ["live","record"]: return
	if not row.get("laps") is Array or row.laps.size()!=g.Course.NAMES.size(): return
	for t in row.laps:
		if not t is float or not is_finite(t) or t<0 or t>3600000: return
	row.nick=g.link.clean(row.nick,12)
	if row.nick.is_empty() or (row.kind=="live" and people.size()>=512 and not people.has(id)): return
	if row.kind=="record" and directory.versions.get(id,-1.)>float(row.get("ts",0.) if row.get("ts") is float else 0.): return
	directory.remember(row)
	if row.kind=="record":
		directory.keep_score(row,envelope)
		return
	if row.kind!="live" or not row.get("free") is bool: return
	row.time=now
	if not people.has(id): directory.share_missing(people,now)
	people[id]=row
func invite(row):
	if not (available() or (g.link.grid and g.link.server and g.mode=="menu")) or not feed or not feed.online: return
	if g.link.grid and Time.get_ticks_msec()>g.link.expires_at:
		status="Invite expired. Reopen the room."
		return
	target=row.duplicate()
	target.id=row.get("device",row.id)
	sent=0
	expires=Time.get_ticks_msec()+45000
	shown=false
	if g.link.grid: return
	g.link.panel=true
	g.link.connect_room(true,true)
	next=0
var ignored=""
func decline():
	if offer: ignored=offer.code
	offer={}
func accept():
	if not offer or not available(): return
	g.link.code=offer.code
	decline()
	shown=false
	g.link.panel=true
	g.link.join()
	next=0
func toggle():
	enabled=not enabled
	g.store.set_value("profile","presence",enabled)
	g.store.save("user://touring.cfg")
	if not enabled:
		if feed:
			feed.publish(directory.seal({"kind":"bye","ts":Time.get_unix_time_from_system()}))
			feed.socket.poll()
			feed.socket.close()
			feed=null
		people.clear()
		offer={}
		status="Hidden"
		target={}
	else: retry=0
func browse(show_friends=false):
	friends=show_friends
	confirm=""
	shown=not shown
	page=0
	circuit=g.track_id
func turn(dir):
	circuit=posmod(circuit+dir,g.Course.NAMES.size())
	page=0
func switch_list():
	friends=not friends
	confirm=""
	page=0
func relation(row,action):
	if action=="remove" and relation_state(row.id)=="friend" and confirm!=row.id:
		confirm=row.id
		return
	confirm=""
	if cloud.owner:
		cloud.enqueue({"op":"remove" if action=="remove" else "add","target":row.id})
		if action=="remove": cloud.contacts.erase(row.id)
		else: cloud.contacts[row.id]={"state":"sent" if action=="request" else "friend","nick":row.nick}
	else: directory.change(row,action)
func rows_for_board():
	var all=directory.records.duplicate()
	for id in cloud.aliases: all.erase(id)
	for id in cloud.profiles: all[id]=cloud.profiles[id]
	for id in people:
		var row=people[id].duplicate()
		row.device=id
		row.id=cloud.aliases.get(id,id)
		if all.has(row.id): row.laps=all[row.id].laps
		if not all.has(row.id) or row.free or not all[row.id].free: all[row.id]=row
	if not friends:
		for id in all.keys():
			if not live(id) and all[id].laps[circuit]==0: all.erase(id)
	if friends:
		for id in contacts():
			if not all.has(id):
				all[id]={"id":id,"nick":contacts()[id].nick,"free":false,"laps":[0,0,0,0,0,0,0]}
		for id in all.keys():
			if relation_state(id) in ["","removed"]: all.erase(id)
	var rows=all.values()
	rows.sort_custom(func(a,b):
		if friends:
			var priority=func(id): return 0 if relation_state(id)=="incoming" else (1 if live(id) else 2)
			if priority.call(a.id)!=priority.call(b.id): return priority.call(a.id)<priority.call(b.id)
		var x=a.laps[circuit]
		var y=b.laps[circuit]
		if x==y: return a.id<b.id
		return x>0 and (y==0 or x<y))
	return rows
func draw(s):
	if cloud.panel:
		cloud.draw(s)
		return
	if not shown:
		s.btn(800,209,454,62,"ACCOUNT    /    "+(cloud.owner.left(8) if cloud.owner else "LINK DEVICES"),cloud.toggle,g.front.PANEL,19)
		var requests=contacts().values().filter(func(c): return c.state=="incoming").size()
		s.btn(550,520,335,55,"GLOBAL LEADERBOARD",browse,g.front.PANEL,18)
		s.btn(893,520,233,55,"FRIENDS"+("  +%d"%requests if requests else ""),browse.bind(true),g.ICE,18)
		if offer:
			s.panel(555,388,695,115)
			g.label(offer.nick+" invites you to race",578,423,22,g.ICE,true)
			s.btn(572,438,310,55,"ACCEPT",accept,g.Y)
			s.btn(895,438,330,55,"DECLINE",decline)
		return
	g.rect(0,0,1280,720,Color(.024,.03,.08,.98))
	s.btn(34,22,157,72,"BACK",browse)
	if offer:
		s.btn(615,110,610,70,offer.nick+"   /   ACCEPT INVITE",accept,g.Y,19)
	g.label("FRIENDS" if friends else "GLOBAL   /   "+str(people.size())+" ONLINE",220,68,28,g.ICE,true)
	s.btn(660,22,276,72,"LEADERBOARD" if friends else "FRIENDS",switch_list)
	s.btn(951,22,291,72,"VISIBLE" if enabled else "GO ONLINE",toggle,g.ICE if enabled else g.front.BUTTON)
	s.btn(35,111,93,69,"‹",turn.bind(-1))
	s.btn(503,111,93,69,"›",turn.bind(1))
	g.label(g.Course.NAMES[circuit],317,155,26,g.Y,true,1)
	if not offer: g.label((status if enabled else "Hidden")+"    /    ALL-TIME BEST LAPS",1239,153,18,g.SMOKE,true,2)
	var rows=rows_for_board()
	if rows.is_empty():
		g.label("Add drivers from the global leaderboard" if friends else "Waiting for lap records",640,357,29,g.SMOKE,true,1)
	page=clampi(page,0,maxi(0,(rows.size()-1)/5))
	for i in range(page*5,mini(rows.size(),page*5+5)):
		var row=rows[i]
		var y=197+(i%5)*79
		s.panel(36,y,1205,72)
		g.label("%02d"%(i+1),62,y+46,24,g.Y,true)
		g.label(s.fit(row.nick,285,24),139,y+46,24,g.ICE if row.id==my_id() else Color.WHITE)
		g.label("#"+row.id.left(5),438,y+45,18,g.SMOKE)
		g.label(g.fmt(row.laps[circuit]*.001) if row.laps[circuit] else "—",624,y+46,24,Color.WHITE,true)
		var rel=relation_state(row.id)
		var live=live(row.id)
		g.ui.draw_circle(Vector2(119,y+38),6,g.ICE if live else g.SMOKE)
		if row.id==my_id(): g.label("YOU",1098,y+45,21,g.SMOKE,true,1)
		elif rel=="incoming":
			s.btn(801,y+4,205,64,"ACCEPT",relation.bind(row,"accept"),g.ICE,18)
			s.btn(1015,y+4,205,64,"DECLINE",relation.bind(row,"remove"),g.front.BUTTON,18)
		else:
			if rel=="friend" and not friends: g.label("FRIEND",908,y+45,18,g.ICE,true,1)
			elif rel=="friend": s.btn(801,y+4,205,64,"CONFIRM?" if confirm==row.id else "REMOVE",relation.bind(row,"remove"),g.front.BUTTON,17)
			elif rel=="sent": s.btn(801,y+4,205,64,"CANCEL REQUEST",relation.bind(row,"remove"),g.front.BUTTON,16)
			else: s.btn(801,y+4,205,64,"+ FRIEND",relation.bind(row,"request"),g.front.BUTTON,18)
			if live and row.free: s.btn(1015,y+4,205,64,"INVITE",invite.bind(row),g.Y,19)
			else: g.label("RACING" if live else "OFFLINE",1117,y+45,18,g.SMOKE,true,1)
	g.label("Times are self-reported. A teal dot means the driver is online.",38,635,18,g.SMOKE)
	g.label("Friend requests sync when both drivers are visible. P2P shares IPs.",38,670,18,g.SMOKE)
	s.btn(937,612,132,72,"PREV",func(): page-=1)
	s.btn(1082,612,157,72,"NEXT",func(): page+=1)
