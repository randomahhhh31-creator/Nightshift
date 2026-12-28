extends PanelContainer
var game
var chat_box
var chat_log
var board_log
var name_input
var status_label
var sc=ScrollContainer.new()
func field(hint,limit):
	var input=LineEdit.new()
	input.placeholder_text=hint
	input.max_length=limit
	input.custom_minimum_size.y=44
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return input
func log_view(h):
	var view=RichTextLabel.new()
	view.custom_minimum_size.y=h
	view.selection_enabled=true
	view.bbcode_enabled=false
	rows.add_child(view)
	return view
func focus_chat():
	if is_instance_valid(chat_box):
		sc.scroll_vertical=0
		chat_box.grab_focus()
func update_chat():
	if is_instance_valid(chat_log):
		chat_log.text="\n".join(game.pilots.history.slice(-30))
		chat_log.call_deferred("scroll_to_line",maxi(0,chat_log.get_line_count()-1))
func send_chat():
	if not game.net.joined:
		chat_log.text="Waiting for another pilot to join."
		return
	game.pilots.post(chat_box.text)
	chat_box.clear()
	chat_box.grab_focus()
func update_board():
	if not is_instance_valid(board_log): return
	var p=game.pilots
	var live=[]
	var scores=[]
	for row in p.board:
		if row.online: live.append(str(row.nick))
		if row.best>0: scores.append("%02d    %-14s    %06d   %s"%[scores.size()+1,row.nick,int(row.best),"ONLINE" if row.online else ""])
	status_label.text="%s    /    BEST %d    /    %d ONLINE"%[p.status,p.best,live.size()]
	if not name_input.has_focus(): name_input.text=p.nick
	board_log.text="ONLINE    "+(",  ".join(live) if live else "—")+"\n\nGLOBAL     /     BEST MATCH SCORES\n"+"\n".join(scores)
	if p.pairing: status_label.text+="    LINK   "+p.pairing
	var f=p.friends
	status_label.text+="   "+f.notice
	for child in people_rows.get_children():
		people_rows.remove_child(child)
		child.queue_free()
	var entries=p.board.duplicate()
	for key in f.contacts:
		if not entries.any(func(item):return item.get("id")==key):
			entries.append({"id":key,"nick":f.names.get(key,"Pilot "+key.left(5)),"online":false})
	for entry in entries:
		if not entry.has("id") or not f.owner or entry.id==f.owner: continue
		var id=entry.id
		var row=HBoxContainer.new()
		people_rows.add_child(row)
		var relation=f.contacts.get(id,"")
		var tag=label(row,str(entry.nick)+("    •    Online" if entry.online else "    •    Offline")+"    "+relation)
		tag.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if relation=="friend" and entry.online:
			if f.invite.get("from")==id: row.add_child(button("JOIN DUEL",f.accept))
			else: row.add_child(button("INVITE",func():
				f.send_invite(id)
				update_board()))
		if relation=="incoming" or relation=="": row.add_child(button("ACCEPT" if relation else "ADD FRIEND",func():f.action(id,"add")))
		if relation: row.add_child(button("REMOVE" if relation=="friend" else "CANCEL",func():f.action(id,"remove")))
func chat_page():
	if game.net.started:
		chat_log=log_view(398)
		var chat=HBoxContainer.new()
		rows.add_child(chat)
		chat_box=field("Message room · Enter sends",100)
		chat.add_child(chat_box)
		chat_box.text_submitted.connect(func(_text):send_chat())
		chat.add_child(button("SEND",send_chat))
		update_chat()
func social():
	copy("Trusted duels only","Inviting or joining a pilot shares your public IP with them over direct UDP.")
	var p=game.pilots
	var row=HBoxContainer.new()
	rows.add_child(row)
	name_input=field("Pilot username",12)
	name_input.text=p.nick
	row.add_child(name_input)
	name_input.text_submitted.connect(p.rename_pilot)
	row.add_child(button("SET USERNAME",func():p.rename_pilot(name_input.text)))
	row.add_child(button("REFRESH",func():p.sync()))
	status_label=Label.new()
	status_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.x=790
	rows.add_child(status_label)
	board_log=log_view(166)
	people_rows=VBoxContainer.new()
	rows.add_child(people_rows)
	update_board()
	var account=HBoxContainer.new()
	rows.add_child(account)
	var code=field("16-character account link code",16)
	account.add_child(code)
	account.add_child(button("LINK",func():p.sync("link",code.text)))
	account.add_child(button("GET CODE",func():p.sync("pair")))
var rows=VBoxContainer.new()
var address=""
var prefs=ConfigFile.new()
func button(text,cb):
	var btn=Button.new()
	btn.text=text
	btn.add_theme_stylebox_override("normal",style("142d40","28495d"))
	btn.add_theme_stylebox_override("hover",style("215166","76dddf"))
	btn.add_theme_font_size_override("font_size",17)
	btn.custom_minimum_size.y=44
	btn.pressed.connect(cb)
	return btn
func group(pairs):
	var row=HBoxContainer.new()
	rows.add_child(row)
	for name in pairs:
		var btn=button(name,pairs[name])
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(btn)
func param(obj,k,lo,hi,step):
	var row=HBoxContainer.new()
	rows.add_child(row)
	var text=Label.new()
	text.custom_minimum_size=Vector2(280,36)
	var bar=HSlider.new()
	bar.custom_minimum_size.x=420
	bar.min_value=lo
	bar.max_value=hi
	bar.step=step
	bar.value=obj[k]
	var show_value=func(v): text.text=k.replace("_"," ").capitalize()+"     "+str(snappedf(v,.001))
	show_value.call(obj[k])
	bar.value_changed.connect(func(v):
		obj[k]=v
		show_value.call(v))
	row.add_child(text)
	row.add_child(bar)
var tab="Briefing"
var nav=VBoxContainer.new()
var people_rows
var flight_label
const PAGES=["Briefing","Multiplayer","Pilots","Chat","Weapons","Controls","Settings"]
func style(fill,border):
	var box=StyleBoxFlat.new()
	box.bg_color=Color(fill)
	box.border_color=Color(border)
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(9.)
	return box
func page(name):
	tab=name
	refresh()
	sc.scroll_vertical=0
func label(parent,text,sz=18,color="c4d5e5"):
	var l=Label.new()
	l.text=text
	l.add_theme_font_size_override("font_size",sz)
	l.add_theme_color_override("font_color",Color(color))
	parent.add_child(l)
	return l
func copy(title,desc):
	label(rows,title,21,"78eddb")
	var l=label(rows,desc)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x=748
func setup(g):
	game=g
	position=Vector2(69,41)
	size=Vector2(1142,638)
	add_theme_stylebox_override("panel",style("081624fa","486578"))
	var grid=HBoxContainer.new()
	grid.add_theme_constant_override("separation",30)
	add_child(grid)
	grid.add_child(nav)
	nav.custom_minimum_size.x=245
	nav.add_theme_constant_override("separation",8)
	grid.add_child(sc)
	sc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sc.follow_focus=true
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(rows)
	rows.custom_minimum_size.x=810
	rows.add_theme_constant_override("separation",10)
	hide()
	load_preset()
func _process(_delta):
	if visible and is_instance_valid(flight_label): flight_label.text=(str(game.net.slots.size()+1)+" pilots    " if game.net.server else "")+game.net.status+"    "+game.net.metrics()
func refresh():
	game.pilot.controls.pending=""
	binding_buttons.clear()
	for box in [rows,nav]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	board_log=null
	chat_log=null
	chat_box=null
	people_rows=null
	flight_label=null
	var g=game
	var p=g.pilot
	label(nav,"  NIGHTSHIFT",26,"f2f6ff")
	label(nav,"   A I R    /    0 7",17,"78eddb")
	for entry in PAGES:
		var btn=button("   "+entry,func():page(entry))
		btn.alignment=HORIZONTAL_ALIGNMENT_LEFT
		if entry==tab: btn.add_theme_stylebox_override("normal",style("175455","68edde"))
		nav.add_child(btn)
	var fly=button("RESUME" if g.scenario>0.1 else "FLY",g.toggle)
	fly.add_theme_stylebox_override("normal",style("175455","68edde"))
	nav.add_child(fly)
	nav.add_child(button("EXIT GAME",func():g.get_tree().quit()))
	label(rows,tab.to_upper(),30,"ffffff")
	if visible and p.using_pad: nav.get_child(2+PAGES.find(tab)).grab_focus()
	match tab:
		"Briefing":
			if not g.net.started: label(rows,"Free flight   /   No enemies, ground launchers or time limit.",18,"ffcc86")
			copy("05:00   /   FREE FOR ALL" if g.duration==300 else "FREE FOR ALL","Score 100 points per kill. Highest score when the clock runs out wins. Downed pilots return after four seconds.")
			copy("First sortie","Move the mouse to point the steering ring. Let the jet catch up. Keep the smaller nose sight on the lead marker for guns. See Controls for target selection and weapon bindings.")
			copy("Rate fighting","Hold Boost for afterburner. Watch Mach and turn rate. A tight pull costs speed. Relax the turn until your speed stabilizes. Try Mach 0.8 at 4,570 m.")
			if not g.net.started:
				group({"FREE FLIGHT":func():g.solo(true),"SOLO COMBAT":func():g.solo(false),"HOST OR JOIN":func():page("Multiplayer")})
				if not g.free_flight: group({"ADD BOT":g.arena.bot,"REFILL":g.arena.refill,"RESET JET":g.reset,"NEW MATCH":g.restart})
				var ai=g.arena.tactics
				rows.add_child(button("BOT SKILL    /    "+ai.LEVELS[ai.skill],func():
					ai.skill=(ai.skill+1)%ai.LEVELS.size()
					refresh()))
			else: copy("Connected","Multiplayer continues while this menu is open. Use Chat to talk to the room.")
			if g.pilots.friends.invite: rows.add_child(button("DUEL INVITE   /   VIEW PILOTS",func():page("Pilots")))
		"Multiplayer":
			flight_label=label(rows,"",19,"ffcc86")
			copy("Online room","Host to choose AI fighters and SAMs before starting, or enter a friend's code. Up to 12 pilots connect directly to the host for the lowest delay, so players in a room can see each other's IP address. If a connection cannot be made, try another network. Use Pilots to invite a friend.")
			room()
		"Pilots": social()
		"Chat":
			if not g.net.started: copy("Room chat","Join a multiplayer match to send messages.")
			else: chat_page()
		"Settings":
			group({"SAVE":save_preset,"RELOAD":load_preset})
			settings(g,p)
		"Weapons":
			copy("01    Cannon    /    640 rounds","Select a target. Aim the nose sight at the small lead circle, then hold fire in short bursts. No missile lock is needed.")
			copy("02    Heat    /    4.5 km","Select an aircraft and point the nose within 30°. Stay clear of dense cloud for 0.66 s. Fire on READY. Flares break heat guidance.")
			copy("03    Radar    /    8.2 km","Select an aircraft with T. Hold the nose within 30° for 1.25 s. Radar works in cloud. Fire on READY. The missile guides itself after launch. Chaff breaks guidance. A distant retreating jet may outrun it.")
			copy("04    Bomb    /    145 m blast","Fly toward a ground site. Release when the predicted impact circle overlaps the site. Clear the blast area.")
			copy("Tracking is a camera mode","L follows a target without steering or locking a weapon. Incoming HEAT means use flares. RADAR means use chaff.")
		"Controls":
			binding_page(p.controls)
			copy("Touch","SYS  menu    •    Tap sky to aim or drag to steer    •    STICK  switch mode\nLeft pad  steer    •    Vertical bar  throttle    •    Bottom arrows  yaw\nUse VIEW, TRACK and ZOOM for camera. Hold LOOK and drag for free look. Move action buttons in Settings.")
var binding_buttons={}
var binding_notice
func binding_page(c):
	binding_buttons.clear()
	copy("Flight bindings","Select a slot and press a key, click a mouse button or move a stick or trigger. Duplicate inputs swap. Delete clears a slot. Esc cancels or opens the menu. Changes save automatically.")
	group({"RESET BINDINGS":func():
		c.reset()
		refresh()
		store_controls(),"MOUSE X   /   "+("INVERTED" if c.invert_x else "NORMAL"):func():
		c.invert_x=not c.invert_x
		c.save(prefs)
		refresh(),"MOUSE Y   /   "+("INVERTED" if c.invert_y else "NORMAL"):func():
		c.invert_y=not c.invert_y
		c.save(prefs)
		refresh()})
	binding_notice=label(rows,"Mouse steers the aim cursor. With Track unbound on pad, tap Look to track.",16)
	var header=HBoxContainer.new()
	rows.add_child(header)
	for heading in ["ACTION","KEY / MOUSE","ALTERNATE","CONTROLLER"]:
		label(header,heading,15,"78eddb").custom_minimum_size.x=194
	for action in c.map:
		var row=HBoxContainer.new()
		rows.add_child(row)
		label(row,action.capitalize(),17).custom_minimum_size.x=194
		binding_buttons[action]=[]
		for i in 3:
			var slot_button=button(c.title(c.map[action][i]),listen.bind(action,i))
			slot_button.custom_minimum_size.x=194
			slot_button.clip_text=true
			row.add_child(slot_button)
			binding_buttons[action].append(slot_button)
func listen(action,column):
	var c=game.pilot.controls
	c.pending=action
	c.slot=column
	binding_buttons[action][column].text="Move pad…" if column==2 else "Press key / mouse…"
func update_slots():
	var c=game.pilot.controls
	for action in binding_buttons:
		for i in 3: binding_buttons[action][i].text=c.title(c.map[action][i])
func store_controls():
	update_slots()
	binding_notice.text="Bindings saved" if game.pilot.controls.save(prefs)==OK else "Could not save controls"
func capture(e,cancel):
	var c=game.pilot.controls
	if cancel:
		c.pending=""
		update_slots()
		return
	if e is InputEventKey and e.pressed and e.keycode==KEY_DELETE:
		c.assign(c.pending,c.slot,"" if c.slot==2 else 0)
	else:
		var code=c.detect(e)
		if not code or (c.slot==2)!=(code is String): return
		c.assign(c.pending,c.slot,code)
	c.pending=""
	store_controls()
func settings(g,p):
	group({"TELEMETRY":func(): g.debug=not g.debug,"VIEW  /  "+p.view_name():func():
		p.cycle_view()
		refresh()})
	group({"PAD  /  "+("MANUAL" if p.pad_manual else "CURSOR"):func():
		p.switch_mode(g,true)
		refresh(),"TOUCH  /  "+("MANUAL" if p.touch_manual else "CURSOR"):func():
		p.touch_manual=not p.touch_manual
		if p.touch and not p.using_pad: p.set_manual(g,p.touch_manual)
		refresh()})
	group({"RESET CAMERA":func():
		p.reset_camera()
		refresh()})
	param(p,"chase_distance",12.,40.,.5)
	param(p,"camera_height",1.,8.,.25)
	param(p,"smoothing",3.,22.,.5)
	param(p,"fov",45.,92.,1.)
	param(p,"mouse_gain",.25,2.5,.05)
	group({"Vibration    "+("ON" if p.shake else "OFF"):func():
		p.shake=not p.shake
		refresh()})
	label(rows,"Match and display",19,"78eddb")
	for k in (["detail","snap"] if g.net.started else ["sams","safe","evasive","detail","snap"]):
		rows.add_child(button({"sams":"Ground launchers","safe":"Invulnerability","evasive":"Evasive AI","detail":"Terrain detail","snap":"Retro vertex snapping"}[k]+"    "+("ON" if g[k] else "OFF"),func():
			g[k]=not g[k]
			refresh()))
	if not g.net.started: param(g,"duration",60.,1200.,30.)
	if not g.net.started: param(g.arena,"sam_interval",4.,45.,1.)
	label(rows,"Audio and graphics",19,"78eddb")
	for k in ["music","effects","engine"]: param(g.audio,k,0.,1.,.05)
	param(g,"scale3d",.4,1.,.05)
	param(g,"clouds",0.,1.,.25)
	param(g,"retro",0.,1.,.2)
	param(g,"distance",7000.,24000.,1000.)
	param(g,"particles",0.,1.,.1)
	if not g.net.started:
		label(rows,"Advanced flight tuning   /   Solo only",19,"78eddb")
		var t=g.player.tune
		for k in t: param(t,k,g.Jet.DEFAULT[k]*.4,g.Jet.DEFAULT[k]*2.,g.Jet.DEFAULT[k]*.01)
	label(rows,"Input and button layout",19,"78eddb")
	param(p,"sensitivity",.3,2.5,.05)
	param(p,"dead",.03,.4,.01)
	param(p,"size",.65,1.45,.05)
	group({"MOVE TOUCH BUTTONS / MENU TO EXIT":func():
		p.touch=true
		hide()
		p.edit=true})
	rows.add_child(button("EDIT KEYBOARD, MOUSE AND CONTROLLER",func(): page("Controls")))
	var credits=log_view(310)
	credits.hide()
	rows.add_child(button("CREDITS AND LICENSES",func():
		if credits.text=="":
			for path in ["THIRD_PARTY_NOTICES.md","ASSET_MANIFEST.md","vendor/Godot-LICENSE.txt","vendor/GodotComponents-LICENSE.txt"]:
				credits.text+=FileAccess.get_file_as_string("res://"+path)+"\n"
		credits.visible=not credits.visible))
func save_preset():
	prefs.set_value("flight","skill",game.arena.tactics.skill)
	prefs.set_value("flight","model",3)
	if not game.net.started: prefs.set_value("flight","tune",game.player.tune)
	for k in ["music","effects","engine"]: prefs.set_value("audio",k,game.audio[k])
	for k in ["scale3d","clouds","retro","distance","particles","snap","detail"]: prefs.set_value("display",k,game[k])
	for k in ["shake","mouse_gain","sensitivity","dead","chase_distance","camera_height","smoothing","fov","size","spots","pad_manual","touch_manual"]: prefs.set_value("pad",k,game.pilot[k])
	game.pilot.controls.save(prefs)
func load_preset():
	if prefs.load("user://preset.cfg")==OK:
		game.arena.tactics.skill=clampi(int(prefs.get_value("flight","skill",2)),0,3)
		for k in ["music","effects","engine"]: game.audio[k]=prefs.get_value("audio",k,game.audio[k])
		for k in ["scale3d","clouds","retro","distance","particles","snap","detail"]: game[k]=prefs.get_value("display",k,game[k])
		if not game.net.started and prefs.get_value("flight","model",1)==3: game.player.tune.merge(prefs.get_value("flight","tune",{}),true)
		for k in prefs.get_section_keys("pad") if prefs.has_section("pad") else []:
			if k in game.pilot and k!="controls": game.pilot[k]=prefs.get_value("pad",k)
		game.pilot.controls.read_config(prefs)
	if visible: refresh()
func room():
	var g=game
	if g.net.started:
		group({"DISCONNECT":g.net.close})
		if g.net.server and g.net.waiting:
			copy("Host setup","Choose opponents, then start when your friend is connected. Both options default to off.")
			group({"AI FIGHTER   /   "+("ON" if g.host_ai else "OFF"):func():
				g.host_ai=not g.host_ai
				refresh(),"SAM SITES   /   "+("ON" if g.host_sams else "OFF"):func():
				g.host_sams=not g.host_sams
				refresh()})
			group({"START MATCH":g.net.begin_match})
		elif g.net.server: group({"RESTART FFA":g.restart})
		else: label(rows,"The host chooses opponents and starts the match.")
		if g.net.code:
			rows.add_child(button("COPY  /  "+g.net.code,func(): DisplayServer.clipboard_set(g.net.code)))
		return
	var adapters=g.net.Guard.interfaces()
	if adapters.size()>1:
		var picker=OptionButton.new()
		for ip in adapters: picker.add_item("LAN host interface   /   "+ip)
		picker.select(maxi(0,adapters.find(g.net.lan_interface)))
		picker.item_selected.connect(func(i):g.net.lan_interface=adapters[i])
		rows.add_child(picker)
	var input=LineEdit.new()
	input.placeholder_text="Private room code or LAN invite (IPv4#code)"
	input.text=address
	input.custom_minimum_size.y=44
	rows.add_child(input)
	input.text_changed.connect(func(v): address=v)
	group({"HOST ONLINE":func(): g.net.open(g,true,true),"JOIN CODE":func(): g.net.open(g,false,true,address),"HOST LAN":func(): g.net.open(g,true,false),"JOIN LAN":func(): g.net.open(g,false,false,address)})
	var msg=Label.new()
	msg.text="Direct duels share IPs. LAN invites expire in 10 minutes. LAN is unencrypted."
	rows.add_child(msg)
