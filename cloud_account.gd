extends RefCounted
const ENDPOINT="https://nightshift-racing-31.playfulcuckoo256.chatgpt.site/v1"
var source
var board:
	get: return source.get_ref()
var request
var owner=""
var aliases={}
var profiles={}
var contacts={}
var status="Connecting"
var panel=false
var code=""
var expires=0
var next=0
var queue=[]
var inflight={}
var synced_name=""
var config=ConfigFile.new()
var field=LineEdit.new()
var filename="user://account16.cfg"
var initialized=false
var ready=false
func attach(b):
	source=weakref(b)
	request=HTTPRequest.new()
	request.timeout=12.
	request.body_size_limit=2000000
	board.g.add_child(request)
	request.request_completed.connect(completed)
	board.g.ui.add_child(field)
	field.position=Vector2(144,310)
	field.size=Vector2(613,85)
	field.add_theme_font_size_override("font_size",32)
	field.placeholder_text="16-character link code"
	field.max_length=19
	field.hide()
	field.text_submitted.connect(func(_text): link())
func tick(now):
	if not board.key or board.topic!="nightshift/live/15/drivers": return
	if not initialized:
		initialized=true
		config.load(filename)
		owner=config.get_value("account","id","")
		synced_name=config.get_value("account","nick","")
		contacts=config.get_value("account","friends",{})
		queue=config.get_value("account","pending",[])
		if owner.is_empty() and queue.is_empty():
			var friends=[]
			for id in board.directory.contacts:
				if board.directory.state(id) in ["friend","sent"]: friends.append(id)
			queue.append({"op":"import","friends":friends})
	if now<next or inflight or (board.g.mode in ["count","race"] and not queue): return
	inflight=queue.front().duplicate() if queue else {"op":"sync"}
	var body=inflight.duplicate()
	body.scope="nightshift-account-v1"
	body.nonce=board.crypto.generate_random_bytes(16).hex_encode()
	body.ts=int(Time.get_unix_time_from_system())
	body.nick=board.g.link.username
	body.rename=synced_name!="" and body.nick!=synced_name and body.op!="link"
	body.laps=board.self_row().laps
	var payload=JSON.stringify(board.directory.seal(body))
	if request.request(ENDPOINT,["Content-Type: application/json"],HTTPClient.METHOD_POST,payload)!=OK:
		inflight={}
		next=now+10000
		status="Offline · retrying"
func persist():
	config.set_value("account","id",owner)
	config.set_value("account","nick",synced_name)
	config.set_value("account","friends",contacts)
	config.set_value("account","pending",queue.filter(func(x): return x.op in ["add","remove","import"]))
	config.save(filename)
func completed(result,http,_headers,bytes):
	var action=inflight
	inflight={}
	var now=Time.get_ticks_msec()
	next=now+8000
	var data=JSON.parse_string(bytes.get_string_from_utf8()) if result==HTTPRequest.RESULT_SUCCESS else null
	if http!=200 or not data is Dictionary or not data.has("owner"):
		status="Service unavailable · retrying"
		if http in [400,401,409] and data is Dictionary:
			status=str(data.get("error","Check connection"))
			if action.op=="link" and queue: queue.pop_front()
		return
	if action.op!="sync" and queue: queue.pop_front()
	if queue: next=0
	owner=data.owner
	ready=true
	status="Synced"
	if action.op=="pair":
		code=data.code.to_upper()
		expires=now+300000
	elif action.op=="link":
		field.clear()
		field.release_focus()
		code=""
		status="Devices linked"
	var g=board.g
	if synced_name=="" or g.link.username==synced_name or action.op=="link":
		if g.link.username!=data.nick:
			g.link.rename_driver(data.nick)
			g.store.set_value("profile","name",data.nick)
			g.store.save("user://touring.cfg")
	synced_name=data.nick
	var changed=false
	for i in data.laps.size():
		var t=float(data.laps[i])*.001
		var k="course_%d"%i
		var old=g.store.get_value("time",k,0.)
		if t>0 and (not old or t<old):
			changed=true
			g.store.set_value("time",k,t)
			if i==g.track_id: g.best=t
	if changed: g.store.save("user://touring.cfg")
	aliases.clear()
	for a in data.aliases: aliases[a.id]=a.owner
	profiles.clear()
	for d in data.drivers:
		d.free=false
		profiles[d.id]=d
	contacts.clear()
	for c in data.contacts:
		var id=c.dst if c.src==owner else c.src
		if id==owner: continue
		contacts[id]={"state":"friend" if contacts.has(id) else ("sent" if c.src==owner else "incoming"),"nick":profiles.get(id,{}).get("nick","Driver")}
	persist()
func enqueue(item):
	if queue.size()>=64: return
	queue.append(item)
	next=0
	status="Syncing…"
	persist()
func pair():
	if not board.enabled: return
	if not queue: enqueue({"op":"pair"})
func link():
	if not board.enabled: return
	var text=field.text.replace(" ","").replace("-","").to_lower()
	if text.length()!=16 or not text.is_valid_hex_number():
		status="Enter 16 hex characters"
		return
	if not queue: enqueue({"op":"link","code":text})
func toggle():
	panel=not panel
	field.visible=panel
	if not panel:
		field.clear()
		field.release_focus()
		code=""
func draw(s):
	var g=board.g
	g.rect(0,0,1280,720,Color("0c1023"))
	s.btn(38,24,176,74,"BACK",toggle)
	g.label("DRIVER ACCOUNT",253,75,36,g.ICE,true)
	g.label(status if board.enabled else "Hidden · go online from Leaderboard",1230,70,21,g.SMOKE,false,2)
	g.label(g.link.username+"     #"+owner.left(8),145,153,27,Color.WHITE,true)
	s.btn(143,184,433,81,"CREATE LINK CODE",pair,g.Y)
	if code and Time.get_ticks_msec()<expires:
		g.label(code,631,239,34,g.ICE,true)
	else: g.label("Valid for 5 minutes · single use",631,234,23,g.SMOKE)
	s.btn(787,310,347,85,"LINK THIS DEVICE",link,g.ICE)
	g.label("Create a code on your main device. Enter it on the other one.",145,470,24)
	g.label("Linking switches this device to the main profile and keeps the faster laps.",145,521,22,g.SMOKE)
	g.label("Keep the code secret. Anyone with it can access this driver account.",145,570,22,g.Y)
	g.label("Your friends and personal bests sync while online and visible.",145,619,22,g.SMOKE)
