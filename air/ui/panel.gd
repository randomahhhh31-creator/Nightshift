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
const PAGES=["Briefing","Hangar","Custom battle","Test range","Multiplayer","Pilots","Chat","Weapons","Controls","Settings"]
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
# Rebuilding a page must not take the keyboard or controller off the button that was just pressed.
func focus_list(): return rows.find_children("*","Control",true,false).filter(func(c): return c.focus_mode==Control.FOCUS_ALL)
var shown=""
func refresh():
	game.pilot.controls.pending=""
	var held=focus_list().find(get_viewport().gui_get_focus_owner()) if is_inside_tree() and shown==tab else -1
	shown=tab
	rebuild()
	if held>=0:
		var list=focus_list()
		if list: list[mini(held,list.size()-1)].grab_focus()
func rebuild():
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
			copy("First sortie","Move the mouse to turn the pale ring anywhere, even behind you. The view follows it and the flight computer flies the jet after it. W and S pitch, A and D roll, Q and E yaw. Each takes over its own axis while held, and the ring goes along with a pull, so the nose stays where you leave it. For guns, put the green cross on the amber circle and fire in short bursts.")
			copy("Choosing a target","%s takes the enemy nearest to where you point: the pale ring, or the middle of the picture in free look. Press it again within two seconds for the next nearest."%p.controls.hint("target"))
			copy("Marks on the glass","PALE RING  where you want to fly    •    GREEN CROSS  nose and guns, with ticks for shell drop at 450 and 900 m\nSMALL BLUE CIRCLE  where the jet is really moving    •    AMBER CIRCLE  where to put the green cross to hit")
			copy("Throttle and afterburner","Hold Shift and Ctrl for more and less throttle. Held past 100% it runs on into the afterburner, and Ctrl puts it out. Jets never overheat: what limits them is fuel, shown beside the throttle, and a dry tank stops the engine. Land and stop on the runway to refuel. Propeller aircraft have emergency power instead, which overheats and must cool.")
			copy("Thrust vectoring   /   Spectre and Boreal","The engines point where you want the nose to go, so these two still obey when they are far too slow to fly. Hold %s and your pitch and roll controls (%s %s %s %s) turn the nozzles themselves, both together to pitch, one up and one down to roll. Below about 600 km/h the nose then swings far past the stall, all the way round if you keep pulling. Faster, turning broadside would break the g limit, so the nozzles stay locked and the screen says TVC LOCKED and the speed to slow down to. It costs speed you will miss, so keep the throttle up. On a controller hold LB and RB and use the stick. %s switches it off."%["vector","pitch_up","pitch_down","roll_left","roll_right","vectoring"].map(p.controls.hint))
			copy("Stealth   /   Spectre, Shrike, Longbow and Boreal","With the bays shut nobody can mark, lock or see them on radar from further than 3 to 4 km. Opening a bay or firing a missile shows them to everyone for five seconds. The words under your speed say how you stand: STEALTH, SEEN or BAY OPEN. Ground launchers and the AI follow the same rule.")
			copy("Energy","A hard turn costs speed, and a slow jet turns badly. Ease off, dive or use the afterburner to get speed back. If the airflow breaks away, ease the turn and let the nose drop.")
			copy("Damage","Hits break the part they strike. A torn wing pulls to one side, a hit tail turns slowly, a hit engine loses thrust and a holed tank leaks and may burn. A fast dive blows a fire out. Stop on the runway to repair and rearm.")
			if not g.net.started:
				group({"TEST FLIGHT":func():g.solo(true),"SOLO COMBAT":func():g.solo(false),"CUSTOM BATTLE":func():page("Custom battle"),"HOST OR JOIN":func():page("Multiplayer")})
				if not g.free_flight: group({"ADD BOT":g.arena.bot,"REFILL":g.arena.refill,"RESET JET":g.reset,"NEW MATCH":g.restart})
				var ai=g.arena.tactics
				rows.add_child(button("BOT SKILL    /    "+ai.LEVELS[ai.skill],func():
					ai.skill=(ai.skill+1)%ai.LEVELS.size()
					refresh()))
			else: copy("Connected","Multiplayer continues while this menu is open. In flight %s writes to the room and messages show at the top left."%p.controls.hint("chat"))
			if g.pilots.friends.invite: rows.add_child(button("DUEL INVITE   /   VIEW PILOTS",func():page("Pilots")))
		"Hangar": hangar(g)
		"Custom battle": battle_page(g)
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
			copy("Guns and cannon","Shells take time to arrive and fall on the way. Put the green cross on the amber circle, which allows for both and turns bright inside the gun's useful range. Some aircraft carry machine guns and cannon: %s changes between both together, only the first and only the second. On a controller hold the weapon button, on a touch screen tap the gun box. An empty gun reloads after 18 seconds."%p.controls.hint("guns"))
			for f in ["mg_light","mg_heavy","cannon_20","cannon_30_short","cannon_23","cannon_37","rotary_20","rotary_25","cannon_30"]:
				var gun=load("res://combat/guns/%s.tres"%f)
				copy(gun.title+"    /    "+["MACHINE GUN","CANNON"][gun.kind],"%s\nUseful range %d m    •    %d m/s    •    damage %d each    •    on %s"%[gun.brief,gun.reach,gun.muzzle_speed,gun.damage,", ".join(g.Jet.FRAMES.filter(func(x): return x.gun==gun or x.cannon==gun).map(func(x): return x.title.capitalize()))])
			copy("Warning tones","A growl is your own heat seeker: low while it looks, high once it has locked. Pings and a chirp are your own radar. A slow low buzz means a heat seeker is locked on you, the same buzz fast means its missile is coming. A two-note warble means a radar has locked you, a hammering high beep means a radar missile is coming.")
			copy("Missiles","Hold the target near your nose until the tone changes, then fire. Every missile hangs on your aircraft and leaves from where it hung. Empty stations are reloaded one by one in flight, faster on the runway. A lost wing takes its weapons with it.")
			copy("Beating a missile","Every missile has a meter. Fill it and the missile is gone. Nothing is luck.\n1.  WAIT. The warning shows the seconds to impact running into a green window.\n2.  In the window drop the right decoy: FLARE for heat, CHAFF for radar. Early or late counts for less than half.\n3.  Heat: put the afterburner OUT, better still pull the throttle back. Radar: fly ACROSS the missile's path.\n4.  Last second: turn as hard as you can. That fills the rest.\nThe message afterwards tells you what was wrong. Decoys come back slowly, so do not waste them.")
			copy("Old radar missiles","BEAGLE and LANCE follow your own radar. Keep your nose toward the target until they hit. The same is true for the enemy: shoot him or make him turn away and his missile is lost.")
			for id in [4,1,6,7,8,9,2,10,11,3]:
				var m=g.arena.Arsenal.LIST[id]
				copy(m.title+"    /    "+m.era,missile_text(m))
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
	group({"THRUST VECTORING   /   "+g.player.VECTOR_NAMES[p.vectoring]:func():
		p.vectoring=(p.vectoring+1)%2
		refresh()})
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
		var usual=g.player.frame.numbers()
		for k in t: param(t,k,usual[k]*.4,usual[k]*2.,usual[k]*.01)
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
# The window is kept apart from the other settings, so a change survives without SAVE.
func put_window():
	prefs.set_value("window","mode",game.layout.mode)
	prefs.set_value("window","sizes",game.layout.chosen)
func keep_window():
	put_window()
	prefs.save("user://preset.cfg")
func save_preset():
	prefs.set_value("flight","skill",game.arena.tactics.skill)
	prefs.set_value("flight","model",4)
	prefs.set_value("flight","airframe",game.airframe)
	prefs.set_value("flight","kits",game.kits)
	if not game.net.started:
		prefs.set_value("flight","tune",game.player.tune)
		prefs.set_value("flight","tune_for",game.player.frame_id)
	for k in ["music","effects","engine"]: prefs.set_value("audio",k,game.audio[k])
	prefs.set_value("display","model",2)
	put_window()
	for k in ["level","scale3d","retro","particles","snap","crt","tactics_tags","marker_names"]: prefs.set_value("display",k,game[k])
	for k in ["shake","assist","auto_gear","mouse_gain","sensitivity","dead","curve","pad_gain","pad_smooth","separation","chase_distance","camera_height","smoothing","fov","size","spots","pad_manual","touch_manual","vectoring"]: prefs.set_value("pad",k,game.pilot[k])
	game.pilot.controls.save(prefs)
func load_preset():
	if prefs.load("user://preset.cfg")==OK:
		# Started from the editor, the tuning resources win over values saved by the in-game menu.
		var studio=EngineDebugger.is_active() and preload("res://tuning/editor_play.tres").inspector_overrides_saved_settings
		var tuned=["shake","assist","auto_gear","mouse_gain","sensitivity","dead","curve","pad_gain","pad_smooth","separation","chase_distance","camera_height","smoothing","fov"] if studio else []
		if not studio:
			game.arena.tactics.skill=clampi(int(prefs.get_value("flight","skill",2)),0,3)
			for k in ["music","effects","engine"]: game.audio[k]=prefs.get_value("audio",k,game.audio[k])
		# Settings from 1.9.0 used other cloud and distance scales, so only the new ones are read.
		if prefs.get_value("display","model",1)==2:
			game.apply_level(int(prefs.get_value("display","level",game.level)))
			for k in ["scale3d","retro","particles","snap","crt","tactics_tags","marker_names"]:
				if not (studio and k=="crt"): game[k]=prefs.get_value("display",k,game[k])
		game.airframe=clampi(int(prefs.get_value("flight","airframe",0)),0,game.Jet.FRAMES.size()-1)
		var kits=prefs.get_value("flight","kits",{})
		if kits is Dictionary:
			for k in kits:
				if k is int and kits[k] is int and k>=0 and k<game.Jet.FRAMES.size(): game.kits[k]=game.Jet.Stores.clean(game.Jet.FRAMES[k],kits[k])
		if not game.net.started and game.player.frame_id!=game.airframe:
			game.player.set_meta("frame",game.airframe)
			game.refit(game.player,game.airframe)
		if not game.net.started:
			game.player.set_meta("kit",game.kit_of(game.airframe))
			game.player.stores.fit(game.player.frame,game.player.hull,game.kit_of(game.airframe))
			game.player.skin.hang()
		if not studio and not game.net.started and prefs.get_value("flight","model",1)==4: if int(prefs.get_value("flight","tune_for",-1))==game.airframe: game.player.tune.merge(prefs.get_value("flight","tune",{}),true)
		for k in prefs.get_section_keys("pad") if prefs.has_section("pad") else []:
			# Before the new layout the pad steered a cursor and used a wider dead zone.
			if k in ["pad_manual","dead"] and int(prefs.get_value("controls","version",1))<2: continue
			if k in game.pilot and k!="controls" and not k in tuned: game.pilot[k]=prefs.get_value("pad",k)
		game.pilot.controls.read_config(prefs)
		# A layout saved before a button existed gets that button in its usual place.
		var usual=preload("res://flight/pilot.gd").new().spots
		if game.pilot.spots.size()<usual.size(): game.pilot.spots=game.pilot.spots+usual.slice(game.pilot.spots.size())
		game.pilot.vectoring=1 if int(game.pilot.vectoring)==1 and prefs.get_value("controls","version",1)>=3 else 0
		var sizes=prefs.get_value("window","sizes",[])
		if sizes is Array and sizes.size()==2 and sizes.all(func(v): return v is Vector2i and v.x>=0 and v.y>=0): game.layout.chosen=sizes.duplicate()
		game.layout.mode=clampi(int(prefs.get_value("window","mode",0)),0,2)
		if prefs.has_section("window"): game.layout.apply(game.get_window())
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
func screen_page(g):
	var place=g.layout
	if not place.ours():
		if Engine.is_embedded_in_editor(): label(rows,"The editor holds this window. Resize the Game tab, or make it float, to try other sizes.",15)
		return
	label(rows,"Screen",19,"ffb058")
	var change=func():
		place.apply(g.get_window())
		keep_window()
		refresh()
	var modes={}
	for i in 3: modes[("[ %s ]" if place.mode==i else "%s")%place.MODES[i]]=func():
		place.mode=i
		change.call()
	group(modes)
	var list=place.offers(g.get_window())
	var names=[]
	if place.mode==0:
		var now=g.get_window().size
		names=["AS IT IS   %d × %d"%[now.x,now.y]]
	else: names=["SAME AS THE SCREEN"]
	names+=list.map(func(s): return "%d × %d"%[s.x,s.y])
	var at=list.find(place.size)+1
	choose("Resolution",names,at,func(i):
		place.size=list[i-1] if i else Vector2i.ZERO
		change.call())
	label(rows,"%s changes between window and full screen. A window can also be dragged to any size.%s"%[g.pilot.controls.hint("full_screen")," In full screen the resolution is that of the 3D view, and the instruments stay sharp." if place.mode else ""],15).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
func graphics(g):
	screen_page(g)
	label(rows,"Graphics",19,"ffb058")
	var picks={}
	for i in 4: picks[("[ %s ]" if g.level==i else "%s")%g.GRAPHICS[i]]=func():
		g.apply_level(i)
		refresh()
	group(picks)
	label(rows,"Every level shows the same clouds, haze and range. Lower levels only draw them more coarsely.",15)
	param(g,"scale3d",.4,1.,.05,"3D sharpness")
	param(g,"particles",.2,1.,.1)
	param(g,"retro",0.,1.,.1)
	param(g,"crt",0.,1.,.05)
func missile_text(m):
	var facts=["%.1f km"%(m.reach*.001)]
	if m.seeks(): facts+=["locks in %.1f s"%m.lock,"%d m/s"%int(m.top_speed),["turns poorly","turns well","turns very well"][int(m.turn>.9)+int(m.turn>1.5)],"%s good decoy%s to beat it"%[snappedf(m.grip,.1),"" if m.grip<=1. else "s"]]
	return m.brief+"\n+  "+m.good+"      –  "+m.bad+"\n"+"    •    ".join(facts)
# One line with a value and an arrow on each side. Works with mouse, touch, keys and controller.
func choose(title,options,index,done,wide=330.):
	var row=HBoxContainer.new()
	rows.add_child(row)
	label(row,title,17).custom_minimum_size.x=250
	var at=[clampi(index,0,options.size()-1)]
	var value=button(options[at[0]],func(): pass)
	var move=func(step):
		at[0]=posmod(at[0]+step,options.size())
		value.text=options[at[0]]
		done.call(at[0])
	value.pressed.connect(func(): move.call(1))
	value.custom_minimum_size.x=wide
	value.clip_text=true
	var back=button("◀",func(): move.call(-1))
	var next=button("▶",func(): move.call(1))
	for b in [back,next]: b.custom_minimum_size.x=58
	row.add_child(back)
	row.add_child(value)
	row.add_child(next)
	return value
func frame_names(g): return g.Jet.FRAMES.map(func(f): return f.title+"   /   "+["PROP","EARLY JET","3RD GEN","4TH GEN","STEALTH"][f.era])
func battle_page(g):
	if g.net.started:
		copy("Solo only","Leave the room to set up a battle.")
		return
	var b=g.plan
	if not b.has_meta("read"):
		b.set_meta("read",true)
		b.read()
	var start=func():
		b.write()
		b.begin(g)
	var go=button("START BATTLE",start)
	go.add_theme_stylebox_override("normal",style("3a2208","ffb058"))
	rows.add_child(go)
	label(rows,"Ready-made",19,"ffb058")
	var grid=GridContainer.new()
	grid.columns=3
	rows.add_child(grid)
	for i in b.PRESETS.size():
		var pick=button(b.PRESETS[i][0],func():
			b.preset(i)
			start.call())
		pick.tooltip_text=b.PRESETS[i][1]
		pick.custom_minimum_size.x=262
		grid.add_child(pick)
	fold(label(rows,"A press starts it at once. Afterwards the values below show what it used, to change as you like.",14))
	var names=frame_names(g)
	label(rows,"You",19,"ffb058")
	choose("Aircraft",names,b.frame,func(i):
		b.frame=i
		b.kit=g.kit_of(i)
		refresh())
	kit_rows(g.Jet.FRAMES[b.frame],b.kit,func(k):
		b.kit=k
		g.kits[b.frame]=k)
	label(rows,"Enemies",19,"ffb058")
	choose("Aircraft",["MIXED"]+names,b.foe+1,func(i): b.foe=i-1)
	choose("Weapons",["USUAL"]+g.Jet.Stores.MIXES,b.foe_kit+1,func(i): b.foe_kit=i-1)
	count_row("Number",b,"foes",1,11)
	choose("Skill",["CADET","REGULAR","ACE"],b.skill-1,func(i): b.skill=i+1)
	choose("Behaviour",["THEY FIGHT","TARGETS ONLY"],int(b.idle),func(i): b.idle=i==1)
	label(rows,"Your side",19,"ffb058")
	count_row("Allies",b,"allies",0,8)
	choose("Aircraft",["SAME AS YOU","MIXED"]+names,b.ally+2,func(i): b.ally=i-2)
	choose("Weapons",["USUAL"]+g.Jet.Stores.MIXES,b.ally_kit+1,func(i): b.ally_kit=i-1)
	label(rows,"The fight",19,"ffb058")
	choose("Everyone may use",b.RULES,b.rule,func(i): b.rule=i)
	choose("Start",b.STARTS,b.start,func(i): b.start=i)
	param(b,"height",600.,6000.,100.,"Height, m")
	param(b,"gap",800.,40000.,100.,"Distance, m")
	choose("Time limit",["NONE","3 MINUTES","5 MINUTES","10 MINUTES"],[0.,180.,300.,600.].find(b.seconds),func(i): b.seconds=[0.,180.,300.,600.][i])
	choose("Weather",["AS IT IS"]+g.weather.SKIES.map(func(s): return s.title),b.sky+1,func(i): b.sky=i-1)
	for k in [["respawn","Lost aircraft return"],["rearm","Reload in flight"],["sams","Ground launchers"]]: choose(k[1],["NO","YES"],int(b[k[0]]),func(i): b[k[0]]=i==1)
	var last=button("START BATTLE",start)
	last.add_theme_stylebox_override("normal",style("3a2208","ffb058"))
	rows.add_child(last)
	var c=g.pilot.controls
	fold(label(rows,"In the air:  %s  start again    •    %s  %s  change aircraft    •    %s  change weapons"%["again","last_jet","next_jet","next_kit"].map(c.hint),15))
func fold(l):
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x=780
func count_row(title,b,k,lo,hi): choose(title,range(lo,hi+1).map(func(i): return str(i)),b[k]-lo,func(i): b[k]=i+lo)
# Mix and one weapon of each kind, with what each is good and bad at.
func kit_rows(f,kit,done):
	var Stores=game.Jet.Stores
	var k=[Stores.clean(f,kit)]
	var notes=label(rows,"",15)
	var lines=label(rows,"",15,"e9f5ea")
	for l in [notes,lines]: fold(l)
	var tell=func():
		var sum=[0,0,0,0]
		for id in Stores.fill(f,k[0]): sum[game.arena.Arsenal.slot(id)]+=1
		notes.text="%s      %d heat      %d radar      %d bombs or rockets      %d flares      %d chaff"%["      ".join([[f.gun,f.gun_rounds],[f.cannon,f.cannon_rounds]].filter(func(x): return x[0]!=null).map(func(x): return "%d × %s"%[x[1],x[0].title])),sum[1],sum[2],sum[3],f.flares,f.chaff]
		var text=[]
		for slot in [1,2,3]:
			var m=game.arena.Arsenal.get_one(Stores.part(k[0],slot))
			if m and sum[slot]: text.append("%s   %s   +%s   –%s"%[m.title,m.brief,m.good,m.bad])
		lines.text="\n".join(text)
	var mixes=[0]
	for i in [1,2,3,4]:
		if i==1 or f.choices([0,0,1,2,3][i]): mixes.append(i)
	choose("Load",mixes.map(func(i): return Stores.MIXES[i]),mixes.find(Stores.part(k[0],0)),func(i):
		k[0]=(k[0]&~7)|mixes[i]
		tell.call()
		done.call(k[0]))
	for slot in [1,2,3]:
		var ids=f.choices(slot)
		if ids.size()<1: continue
		choose(["","Heat seeker","Radar missile","Bomb or rocket"][slot],ids.map(func(id): return game.arena.Arsenal.LIST[id].title+"   /   "+game.arena.Arsenal.LIST[id].era),ids.find(Stores.part(k[0],slot)),func(i):
			k[0]=(k[0]&~(15<<(slot*4-1)))|(ids[i]<<(slot*4-1))
			tell.call()
			done.call(k[0]))
	rows.move_child(notes,-1)
	rows.move_child(lines,-1)
	tell.call()
# One turning model and the numbers that make it fly the way it does.
var stage
func hangar(g):
	var f=g.Jet.FRAMES[g.airframe]
	for era in 5:
		var line=HBoxContainer.new()
		rows.add_child(line)
		label(line,["PROPELLER","EARLY JET","3RD GENERATION","4TH GENERATION","STEALTH"][era],14).custom_minimum_size.x=150
		for i in g.Jet.FRAMES.size():
			if g.Jet.FRAMES[i].era!=era: continue
			var pick=button(g.Jet.FRAMES[i].title,func():
				g.choose_airframe(i)
				save_preset()
				refresh())
			pick.custom_minimum_size=Vector2(152,34)
			if i==g.airframe: pick.add_theme_stylebox_override("normal",style("3a2208","ffb058"))
			line.add_child(pick)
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
	stage=preload("res://ui/model_stand.gd").new()
	stage.show_frame(g,g.airframe,g.kit_of(g.airframe))
	view.add_child(stage)
	var eye=Camera3D.new()
	view.add_child(eye)
	var big=maxf(f.span,f.length())
	eye.look_at_from_position(Vector3(0,big*.27,-big*.86-1.),Vector3(0,-.1,0))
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
	label(facts,f.ERAS[f.era]+"   /   "+f.engine_name,14)
	var about=label(facts,f.brief,15)
	about.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size.x=330
	if f.stealth_range>0.: label(facts,"STEALTH   /   HIDDEN BEYOND %.1f KM"%(f.stealth_range*.001),14,"8fd0ff")
	if f.vector_pitch>0.: label(facts,"THRUST VECTORING   /   "+("ALL WAYS" if f.vector_yaw>0. else "UP AND DOWN"),14,"8fd0ff")
	for bar in f.ratings():
		var line=HBoxContainer.new()
		facts.add_child(line)
		label(line,bar[0],15).custom_minimum_size.x=122
		var gauge=ProgressBar.new()
		gauge.show_percentage=false
		gauge.max_value=1.
		gauge.step=.01
		gauge.value=clampf(bar[1],.04,1.)
		gauge.custom_minimum_size=Vector2(190,12)
		gauge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		gauge.add_theme_stylebox_override("background",style("0a120e","35503f"))
		var fill=StyleBoxFlat.new()
		fill.bg_color=Color("b9f5c4")
		gauge.add_theme_stylebox_override("fill",fill)
		line.add_child(gauge)
	label(rows,"Bars compare the aircraft in this game. They do not describe real ones.",13)
	kit_rows(f,g.kit_of(g.airframe),func(k):
		g.choose_airframe(g.airframe,k)
		stage.show_frame(g,g.airframe,k)
		save_preset())
	if not g.net.started: group({"TEST IT":func():g.solo(true),"FIGHT WITH IT":func():
		g.plan.frame=g.airframe
		g.plan.kit=g.kit_of(g.airframe)
		page("Custom battle")})
	if g.net.started and not g.net.waiting: label(rows,"In a match the new aircraft and weapons are ready the next time you respawn.",15,"ffcc86")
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
