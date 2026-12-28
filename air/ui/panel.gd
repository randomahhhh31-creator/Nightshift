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
	btn.add_theme_stylebox_override("normal",style("0d1713e0","35503f"))
	btn.add_theme_stylebox_override("hover",style("2b2410","ffb058"))
	btn.add_theme_font_size_override("font_size",17)
	btn.custom_minimum_size.y=42
	btn.add_theme_color_override("font_color",Color("b9f5c4"))
	btn.add_theme_color_override("font_hover_color",Color("ffcf94"))
	btn.add_theme_stylebox_override("focus",style("00000000","ffb058"))
	btn.pressed.connect(cb)
	return btn
func group(pairs):
	var row=HBoxContainer.new()
	rows.add_child(row)
	for name in pairs:
		var btn=button(name,pairs[name])
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(btn)
func param(obj,k,lo,hi,step,title=""):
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
	var show_value=func(v): text.text=(title if title else k.replace("_"," ").capitalize())+"     "+str(snappedf(v,.001))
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
const PAGES=["Briefing","Hangar","Test range","Multiplayer","Pilots","Chat","Weapons","Controls","Settings"]
func style(fill,border):
	var box=StyleBoxFlat.new()
	box.bg_color=Color(fill)
	box.border_color=Color(border)
	box.set_border_width_all(1)
	box.set_corner_radius_all(0)
	box.set_content_margin_all(8.)
	return box
func page(name):
	tab=name
	refresh()
	sc.scroll_vertical=0
func label(parent,text,sz=18,color="b7d2bd"):
	var l=Label.new()
	l.text=text
	l.add_theme_font_size_override("font_size",sz)
	l.add_theme_color_override("font_color",Color(color))
	parent.add_child(l)
	return l
func copy(title,desc):
	label(rows,title,21,"ffb058")
	var l=label(rows,desc)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x=748
func setup(g):
	game=g
	theme=Theme.new()
	theme.default_font=preload("res://assets/hud.ttf")
	theme.default_font_size=17
	position=Vector2(69,41)
	size=Vector2(1142,638)
	add_theme_stylebox_override("panel",style("060b0af4","4a6b55"))
	var grid=HBoxContainer.new()
	grid.add_theme_constant_override("separation",30)
	add_child(grid)
	grid.add_child(nav)
	nav.custom_minimum_size.x=245
	nav.add_theme_constant_override("separation",5)
	grid.add_child(sc)
	sc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sc.follow_focus=true
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(rows)
	rows.custom_minimum_size.x=810
	rows.add_theme_constant_override("separation",10)
	hide()
	load_preset()
func _process(delta):
	if visible and is_instance_valid(stage): stage.rotation.y+=delta*.5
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
	label(nav,"NIGHTSHIFT",30,"e9f5ea")
	label(nav,"AIR   //   TACTICAL",15,"ffb058")
	for entry in PAGES:
		var btn=button("   "+entry,func():page(entry))
		btn.alignment=HORIZONTAL_ALIGNMENT_LEFT
		if entry==tab: btn.add_theme_stylebox_override("normal",style("3a2208","ffb058"))
		nav.add_child(btn)
	var fly=button("RESUME" if g.scenario>0.1 else "FLY",g.toggle)
	fly.add_theme_stylebox_override("normal",style("3a2208","ffb058"))
	nav.add_child(fly)
	nav.add_child(button("EXIT GAME",func():g.get_tree().quit()))
	label(rows,tab.to_upper(),30,"ffffff")
	if visible and p.using_pad: nav.get_child(2+PAGES.find(tab)).grab_focus()
	match tab:
		"Briefing":
			if not g.net.started: label(rows,"Free flight   /   No enemies, ground launchers or time limit.",18,"ffcc86")
			copy("05:00   /   FREE FOR ALL" if g.duration==300 else "FREE FOR ALL","Score 100 points per kill. Highest score when the clock runs out wins. Downed pilots return after four seconds.")
			copy("First sortie","Move the mouse to turn the pale ring anywhere, even behind you. The view follows it and the flight computer flies the jet after it. W and S pitch, A and D roll, Q and E yaw. Each takes over its own axis while held. For guns, put the green cross on the amber circle and fire in short bursts.")
			copy("Marks on the glass","PALE RING  where you want to fly    •    GREEN CROSS  nose and guns, with ticks for shell drop at 450 and 900 m\nSMALL BLUE CIRCLE  where the jet is really moving    •    AMBER CIRCLE  where to put the green cross to hit")
			copy("Throttle and afterburner","Hold Shift and Ctrl for more and less throttle. At 100% press Shift again to light the afterburner and Ctrl to put it out. It overheats after 12 to 22 seconds depending on the aircraft, then must cool. The bar beside the throttle shows what is left.")
			copy("Energy","A hard turn costs speed, and a slow jet turns badly. Ease off, dive or use the afterburner to get speed back. If the airflow breaks away, ease the turn and let the nose drop.")
			copy("Damage","Hits break the part they strike. A torn wing pulls to one side, a hit tail turns slowly, a hit engine loses thrust and a holed tank leaks and may burn. A fast dive blows a fire out. Stop on the runway to repair and rearm.")
			if not g.net.started:
				group({"TEST FLIGHT":func():g.solo(true),"SOLO COMBAT":func():g.solo(false),"HOST OR JOIN":func():page("Multiplayer")})
				if not g.free_flight: group({"ADD BOT":g.arena.bot,"REFILL":g.arena.refill,"RESET JET":g.reset,"NEW MATCH":g.restart})
				var ai=g.arena.tactics
				rows.add_child(button("BOT SKILL    /    "+ai.LEVELS[ai.skill],func():
					ai.skill=(ai.skill+1)%ai.LEVELS.size()
					refresh()))
			else: copy("Connected","Multiplayer continues while this menu is open. Use Chat to talk to the room.")
			if g.pilots.friends.invite: rows.add_child(button("DUEL INVITE   /   VIEW PILOTS",func():page("Pilots")))
		"Hangar": hangar(g)
		"Test range": test_range(g,p)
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
			copy("01    Cannon","Rounds drop and take time to arrive. Shells fall about 5 m at 500 m and 16 m at 900 m. The amber lead circle allows for drop, flight time and the turn the target is in. Its arc fills as the range closes. Best inside 900 m. The Gnat carries few rounds that hit twice as hard.")
			copy("02    Heat    /    4.5 km","Select an aircraft and point the nose within 30°. Stay clear of dense cloud for 0.66 s. Fire on READY. Flares may pull it away, unless the target is running its afterburner.")
			copy("03    Radar    /    8.2 km","Select an aircraft with T. Hold the nose within 30° for 1.25 s. Radar works in cloud. Fire on READY. The missile guides itself after launch. Chaff works best against it from the side. A distant retreating jet may outrun it.")
			copy("Defending","A decoy is a chance, not an escape. Against HEAT put the afterburner out, turn across the missile and drop several flares. Against RADAR turn until the missile is off your wing and drop chaff. A fooled missile may find you again. You carry ten of each.")
			copy("04    Bomb    /    145 m blast","Fly toward a ground site. Release when the predicted impact circle overlaps the site. Clear the blast area.")
			copy("Tracking is a camera mode","L follows a target without steering or locking a weapon.")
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
	group({"PITCH KEYS   /   "+("INVERTED" if c.invert_keys else "NORMAL"):func():
		c.invert_keys=not c.invert_keys
		c.save(prefs)
		refresh(),"PITCH STICK   /   "+("INVERTED" if c.invert_stick else "NORMAL"):func():
		c.invert_stick=not c.invert_stick
		c.save(prefs)
		refresh()})
	label(rows,"NORMAL: W or stick up raises the nose. INVERTED: S or stick back raises it.",15)
	binding_notice=label(rows,"Mouse turns the aim. With Track unbound on pad, tap Look to track.",16)
	var header=HBoxContainer.new()
	rows.add_child(header)
	for heading in ["ACTION","KEY / MOUSE","ALTERNATE","CONTROLLER"]:
		label(header,heading,15,"ffb058").custom_minimum_size.x=194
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
	graphics(g)
	label(rows,"Flight and camera",19,"ffb058")
	group({"LIMITER   /   "+("ON" if p.assist else "OFF"):func():
		p.assist=not p.assist
		refresh(),"AUTO GEAR   /   "+("ON" if p.auto_gear else "OFF"):func():
		p.auto_gear=not p.auto_gear
		refresh(),"TELEMETRY":func(): g.debug=not g.debug,"VIEW  /  "+p.view_name():func():
		p.cycle_view()
		refresh()})
	group({"PAD  /  "+("DIRECT" if p.pad_manual else "ASSISTED"):func():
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
	group({"Camera shake and vibration    "+("ON" if p.shake else "OFF"):func():
		p.shake=not p.shake
		refresh()})
	label(rows,"Match and display",19,"ffb058")
	group({"MARK NAMES   /   "+["OFF","FIRST 45 S","ALWAYS"][g.marker_names]:func():
		g.marker_names=(g.marker_names+1)%3
		refresh(),"AI STATE TAGS   /   "+("ON" if g.tactics_tags else "OFF"):func():
		g.tactics_tags=not g.tactics_tags
		refresh(),"AI DECISIONS   /   "+("ON" if g.minds else "OFF"):func():
		g.minds=not g.minds
		refresh()})
	for k in (["snap"] if g.net.started else ["sams","safe","evasive","snap"]):
		rows.add_child(button({"sams":"Ground launchers","safe":"Invulnerability","evasive":"Evasive AI","snap":"Retro vertex snapping"}[k]+"    "+("ON" if g[k] else "OFF"),func():
			g[k]=not g[k]
			refresh()))
	if not g.net.started: param(g,"duration",60.,1200.,30.)
	if not g.net.started: param(g.arena,"sam_interval",4.,45.,1.)
	label(rows,"Audio",19,"ffb058")
	for k in ["music","effects","engine"]: param(g.audio,k,0.,1.,.05)
	if not g.net.started:
		label(rows,"Advanced flight tuning   /   Solo only",19,"ffb058")
		var t=g.player.tune
		for k in t: param(t,k,g.Jet.DEFAULT[k]*.4,g.Jet.DEFAULT[k]*2.,g.Jet.DEFAULT[k]*.01)
	label(rows,"Input and button layout",19,"ffb058")
	param(p,"sensitivity",.3,2.5,.05)
	label(rows,"Controller sticks. Curve 1 is linear. Separation keeps a pull from leaking into roll.",15)
	param(p,"dead",.0,.4,.01,"Dead zone")
	param(p,"curve",1.,3.,.05,"Response curve")
	param(p,"pad_gain",.5,1.5,.05,"Stick sensitivity")
	param(p,"pad_smooth",.0,.3,.01,"Stick smoothing, s")
	param(p,"separation",.0,.4,.01,"Axis separation")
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
	prefs.set_value("flight","model",4)
	prefs.set_value("flight","airframe",game.airframe)
	if not game.net.started: prefs.set_value("flight","tune",game.player.tune)
	for k in ["music","effects","engine"]: prefs.set_value("audio",k,game.audio[k])
	prefs.set_value("display","model",2)
	for k in ["level","scale3d","retro","particles","snap","crt","tactics_tags","marker_names"]: prefs.set_value("display",k,game[k])
	for k in ["shake","assist","auto_gear","mouse_gain","sensitivity","dead","curve","pad_gain","pad_smooth","separation","chase_distance","camera_height","smoothing","fov","size","spots","pad_manual","touch_manual"]: prefs.set_value("pad",k,game.pilot[k])
	game.pilot.controls.save(prefs)
func load_preset():
	if prefs.load("user://preset.cfg")==OK:
		game.arena.tactics.skill=clampi(int(prefs.get_value("flight","skill",2)),0,3)
		for k in ["music","effects","engine"]: game.audio[k]=prefs.get_value("audio",k,game.audio[k])
		# Settings from 1.9.0 used other cloud and distance scales, so only the new ones are read.
		if prefs.get_value("display","model",1)==2:
			game.apply_level(int(prefs.get_value("display","level",game.level)))
			for k in ["scale3d","retro","particles","snap","crt","tactics_tags","marker_names"]: game[k]=prefs.get_value("display",k,game[k])
		game.airframe=clampi(int(prefs.get_value("flight","airframe",0)),0,game.Jet.FRAMES.size()-1)
		if not game.net.started and game.player.frame_id!=game.airframe:
			game.player.set_meta("frame",game.airframe)
			game.refit(game.player,game.airframe)
		if not game.net.started and prefs.get_value("flight","model",1)==4: game.player.tune.merge(prefs.get_value("flight","tune",{}),true)
		for k in prefs.get_section_keys("pad") if prefs.has_section("pad") else []:
			# Before the new layout the pad steered a cursor and used a wider dead zone.
			if k in ["pad_manual","dead"] and int(prefs.get_value("controls","version",1))<2: continue
			if k in game.pilot and k!="controls": game.pilot[k]=prefs.get_value("pad",k)
		game.pilot.controls.read_config(prefs)
	if visible: refresh()
func room():
	var g=game
	if g.net.started:
		group({"DISCONNECT":g.net.close})
		if g.net.server and g.net.waiting:
			copy("Host setup","Choose opponents and weather, then start when your friend is connected. Both options default to off.")
			group({"AI FIGHTER   /   "+("ON" if g.host_ai else "OFF"):func():
				g.host_ai=not g.host_ai
				refresh(),"SAM SITES   /   "+("ON" if g.host_sams else "OFF"):func():
				g.host_sams=not g.host_sams
				refresh()})
			sky_button(g)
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
func sky_button(g):
	rows.add_child(button("WEATHER   /   "+g.weather.SKIES[g.weather.sky].title,func():
		g.weather.sky=(g.weather.sky+1)%g.weather.SKIES.size()
		g.pilots.sync_at=0
		refresh()))
func graphics(g):
	label(rows,"Graphics",19,"ffb058")
	var picks={}
	for i in 4: picks[("[ %s ]" if g.level==i else "%s")%g.GRAPHICS[i]]=func():
		g.apply_level(i)
		refresh()
	group(picks)
	label(rows,"Every level shows the same clouds, haze and range. Lower levels only draw them more coarsely.",15)
	param(g,"scale3d",.4,1.,.05)
	param(g,"particles",.2,1.,.1)
	param(g,"retro",0.,1.,.1)
	param(g,"crt",0.,1.,.05)
# One turning model and the numbers that make it fly the way it does.
var stage
func hangar(g):
	var f=g.Jet.FRAMES[g.airframe]
	var picks={}
	for i in g.Jet.FRAMES.size(): picks[("[ %s ]" if g.airframe==i else "%s")%g.Jet.FRAMES[i].title]=func():
		g.choose_airframe(i)
		prefs.set_value("flight","airframe",i)
		save_preset()
		refresh()
	group(picks)
	var row=HBoxContainer.new()
	row.add_theme_constant_override("separation",22)
	rows.add_child(row)
	var box=SubViewportContainer.new()
	box.custom_minimum_size=Vector2(440,300)
	box.stretch=true
	row.add_child(box)
	var view=SubViewport.new()
	view.own_world_3d=true
	view.transparent_bg=true
	view.msaa_3d=Viewport.MSAA_2X
	box.add_child(view)
	stage=f.model.instantiate()
	view.add_child(stage)
	var paint=g.player.skin.mat.duplicate()
	if g.player.frame_id!=g.airframe:
		paint.set_shader_parameter("paint",f.tint)
		paint.set_shader_parameter("textured",false)
	paint.set_shader_parameter("wear",PackedFloat32Array([0,0,0,0,0,0,0,0]))
	for m in stage.find_children("*","MeshInstance3D"):
		if m.mesh.surface_get_material(0) is BaseMaterial3D and m.mesh.surface_get_material(0).albedo_texture:
			paint.set_shader_parameter("textured",true)
			paint.set_shader_parameter("albedo_texture",m.mesh.surface_get_material(0).albedo_texture)
		m.material_override=paint
	var eye=Camera3D.new()
	eye.position=Vector3(0,f.span*.38,-f.span*1.05-3.5)
	view.add_child(eye)
	eye.look_at_from_position(eye.position,Vector3(0,.2,0))
	eye.fov=46.
	eye.environment=Environment.new()
	eye.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	eye.environment.ambient_light_color=Color("7f9aa0")
	eye.environment.ambient_light_energy=1.1
	for lamp in [[Vector3(-50,-35,0),"ffc98a",2.2],[Vector3(-15,150,0),"5f8fa8",1.4]]:
		var l=DirectionalLight3D.new()
		l.rotation_degrees=lamp[0]
		l.light_color=Color(lamp[1])
		l.light_energy=lamp[2]
		view.add_child(l)
	var facts=VBoxContainer.new()
	facts.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(facts)
	label(facts,f.title+"   /   "+f.role,21,"ffb058")
	var about=label(facts,f.brief,15)
	about.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size.x=330
	var top=f.thrust*(1.+.3*f.afterburner)/(f.mass*9.81)
	for bar in [["Thrust",top/1.45],["Turn, slow",f.lift_max*f.area/f.mass/.0066],["Roll",f.roll_rate/3.3],["Toughness",f.armor/1.45],["Guns",f.gun_damage*.38+f.guns.size()*.09],["Missiles",(f.heat+f.radar)/17.],["Afterburner",f.burner_time/24.]]:
		var line=HBoxContainer.new()
		facts.add_child(line)
		label(line,bar[0],15).custom_minimum_size.x=112
		var gauge=ProgressBar.new()
		gauge.show_percentage=false
		gauge.max_value=1.
		gauge.value=clampf(bar[1],.04,1.)
		gauge.custom_minimum_size=Vector2(200,12)
		gauge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		gauge.add_theme_stylebox_override("background",style("0a120e","35503f"))
		var fill=StyleBoxFlat.new()
		fill.bg_color=Color("b9f5c4")
		gauge.add_theme_stylebox_override("fill",fill)
		line.add_child(gauge)
	label(rows,"%.1f t      %d rounds      %d heat   %d radar   %d bombs      %.0f g      afterburner %.0f s"%[f.mass/1000.,f.rounds,f.heat,f.radar,f.bombs,f.max_g,f.burner_time],16)
	if g.net.started and not g.net.waiting: label(rows,"In a match the new aircraft is ready the next time you respawn.",15,"ffcc86")
func test_range(g,p):
	if g.net.started:
		copy("Solo only","Leave the room to use the test range.")
		return
	copy("Airfield, power plant and radar array","Everything here is for trying things out: takeoff and landing, gunnery on the trucks and boards beside the runway, dogfights and damage.")
	group({"TEST FLIGHT, IN THE AIR":func():
		g.from_runway=false
		g.solo(true),"TEST FLIGHT, ON THE RUNWAY":func():
		g.from_runway=true
		g.solo(true)})
	group({"DOGFIGHT":func():
		g.from_runway=false
		g.solo(false),"ADD OPPONENT":g.arena.bot,"SKILL   /   "+g.arena.tactics.LEVELS[g.arena.tactics.skill]:func():
		g.arena.tactics.skill=(g.arena.tactics.skill+1)%4
		refresh()})
	sky_button(g)
	group({"TELEMETRY   /   "+("ON" if g.debug else "OFF"):func():
		g.debug=not g.debug
		refresh(),"INVULNERABLE   /   "+("ON" if g.safe else "OFF"):func():
		g.safe=not g.safe
		refresh(),"LAUNCHERS   /   "+("ON" if g.sams else "OFF"):func():
		g.sams=not g.sams
		refresh()})
	label(rows,"Damage your own aircraft",19,"ffb058")
	var h=g.player.hull
	var breaks={"LEFT WING":1,"RIGHT WING":2,"TAIL":3,"FIN":5,"ENGINE":6,"FUEL":7}
	var hits={}
	for name in breaks: hits[name]=func():
		h.hit(breaks[name],24.)
		refresh()
	group(hits)
	label(rows,"Each press is about two cannon hits.",14)
	label(rows,"   ".join(breaks.keys().map(func(k): return "%s %d%%"%[k,int(h.level(breaks[k])*100.)])),14)
	group({"REPAIR AND REARM":func():
		h.reset()
		g.player.hp=100.
		g.arena.refill()
		refresh(),"RESET AIRCRAFT":func():
		g.reset()
		refresh()})
