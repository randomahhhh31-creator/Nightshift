extends RefCounted
var g
var room
var board=preload("res://paddock.gd").new()
var field=LineEdit.new()
var profile_path="user://touring.cfg"
var naming=false
var options=false
var actions=[]
var scroll=0
var copied_until=0
func attach(game):
	g=game
	room=g.link
	board.attach(game)
	room.username=room.clean(g.store.get_value("profile","name","Driver"),12)
	g.ui.add_child(field)
	field.position=Vector2(62,110)
	field.size=Vector2(795,82)
	field.add_theme_font_size_override("font_size",30)
	field.hide()
	field.text_submitted.connect(submit)
func open(profile=false):
	g.touch.clear()
	naming=profile
	scroll=0
	field.max_length=12 if naming else 100
	field.text=room.username if naming else ""
	field.placeholder_text="Your driver name" if naming else "Message your room"
	field.show()
	field.grab_focus()
	if naming:
		field.caret_column=field.text.length()
		field.select_all()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_show(field.text,field.get_global_rect(),DisplayServer.KEYBOARD_TYPE_DEFAULT,field.max_length)
func close():
	if field.visible:
		field.release_focus()
		field.hide()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()
	actions.clear()
func submit(value):
	if naming:
		var nick=room.clean(value,12)
		if nick.is_empty(): return
		room.rename_driver(nick)
		g.store.set_value("profile","name",nick)
		g.store.save(profile_path)
	elif room.active: room.post(value)
	close()
func blocked():
	return field.visible or options
func event(e):
	if g.touch.editing or (g.credits and g.credits.visible): return false
	var pressed=e is InputEventKey and e.pressed and not e.echo
	if field.visible and pressed:
		if e.keycode==KEY_ESCAPE: close()
		elif e.keycode in [KEY_ENTER,KEY_KP_ENTER]: submit(field.text)
		else: return true
		g.get_viewport().set_input_as_handled()
		return true
	if pressed and board.cloud.panel:
		if e.keycode==KEY_ESCAPE: board.cloud.toggle()
		return true
	if pressed and board.shown:
		if e.keycode==KEY_ESCAPE: board.browse()
		return true
	if pressed and room.active:
		match e.keycode:
			KEY_Y: open()
			KEY_ESCAPE,KEY_P:
				if g.mode in ["race","count"]:
					options=not options
					g.touch.clear()
				else: room.shutdown()
			KEY_ENTER:
				if not options: room.launch()
			_: return options
		return true
	var tap=(e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.device!=-1 and e.pressed and e.button_index==MOUSE_BUTTON_LEFT)
	if tap:
		for a in actions:
			if a[0].has_point(e.position):
				var command=a[1]
				actions.clear()
				command.call()
				return true
	return board.cloud.panel or board.shown or blocked() or (room.active and g.mode in ["menu","finish"])
func btn(x,y,w,h,title,fn,col=Color("272c4a"),size=21):
	var box=Rect2(x,y,w,h)
	g.front.block(g,box,col,12)
	g.label(title,x+w*.5,y+h*.5+size*.34,size,g.DARK if col in [g.Y,g.ICE] else Color.WHITE,true,1)
	actions.append([box,fn])
func fit(value,width,size):
	if g.font.get_string_size(value,0,-1,size).x<=width: return value
	while value and g.font.get_string_size(value,0,-1,size).x>width-24: value=value.left(-1)
	return value+"…"
func change(i,step):
	if not room.server: return
	match i:
		0: room.circuit=posmod(room.circuit+step,g.Course.NAMES.size())
		1: room.rounds=1+posmod(room.rounds-1+step,5)
		2: room.bots=posmod(room.bots+step,15-room.grid.ids.size() if room.grid else 13)
	room.advertise()
func panel(x,y,w,h):
	g.front.block(g,Rect2(x,y,w,h),Color(.05,.06,.14,.95),14)
func copy_grid():
	DisplayServer.clipboard_set(room.code)
	copied_until=Time.get_ticks_msec()+1800
func lobby():
	g.rect(0,0,1280,720,Color(.024,.03,.08,.89))
	g.label("GRID   /   %02d OF 12"%room.names.size() if room.grid else "NIGHTSHIFT    /    ROOM %02d"%(room.round_id+1),42,66,30,g.ICE,true)
	if room.grid and room.server and g.mode=="menu":
		btn(590,20,265,66,"INVITE FRIENDS",board.browse.bind(true),g.ICE)
	else: btn(590,20,265,66,"USERNAME",open.bind(true))
	btn(870,20,185,66,"CHAT   /   Y",open,g.ICE)
	btn(1070,20,172,66,"LEAVE",room.shutdown)
	panel(38,104,556,497)
	var done=g.mode=="finish"
	g.label("RESULTS    /    "+g.Course.NAMES[g.track_id].to_upper() if done else "DRIVERS    /    CONNECTED",62,145,22,g.Y,true)
	if done:
		for c in standings():
			var y=179+30*standings_rank(c)
			var col=tint(c.id)
			g.label("%02d"% (standings_rank(c)+1),64,y,19,col,true)
			g.label(fit(room.driver(c.id),280,20),121,y,20,col)
			g.label(g.fmt(c.finish) if c.place else "DNF",565,y,19,col,false,2)
	elif room.grid:
		for i in room.names.size():
			var y=178+i*28
			g.label("%02d"% (i+1),61,y,17,tint(i),true)
			g.label(fit(room.names[i],253,20),107,y,20,tint(i))
			g.label(g.Drive.NAMES[room.grid.models[i]],571,y,18,g.SMOKE,false,2)
		btn(51,512,530,75,"COPIED" if Time.get_ticks_msec()<copied_until else "COPY    "+room.code,copy_grid,g.front.BUTTON,18)
	else:
		for i in 2:
			var y=190+i*125
			g.label("HOST" if i==0 else "GUEST",64,y,17,g.SMOKE,true)
			g.label(fit(room.driver(i),480,31),64,y+41,31,tint(i))
			g.label(g.Drive.NAMES[room.host_model if i==0 else room.remote_model],64,y+70,19,g.SMOKE)
		g.label("%02d    AI DRIVERS"%room.bots,64,513,23,g.SMOKE,true)
	g.label("NEXT RACE    /    "+("HOST CONTROLS" if room.server else "HOST SELECTS"),636,143,21,g.ICE,true)
	for i in 3:
		var y=164+109*i
		panel(624,y,618,98)
		if room.server:
			btn(631,y+6,90,86,"‹",change.bind(i,-1),g.front.BUTTON,38)
			btn(1145,y+6,90,86,"›",change.bind(i,1),g.front.BUTTON,38)
		g.label(["CIRCUIT","LAPS","AI DRIVERS"][i],933,y+33,16,g.SMOKE,true,1)
		g.label([g.Course.NAMES[room.circuit],str(room.rounds),str(room.bots)][i],933,y+75,31,Color.WHITE,true,1)
	if room.grid and room.names.size()<2: g.label("WAITING FOR DRIVERS",933,560,23,g.Y,true,1)
	elif room.server: btn(624,499,618,101,"START RACE     ›",room.launch,g.Y,29)
	else: g.label("WAITING FOR HOST",933,560,24,g.Y,true,1)
	panel(38,616,1204,80)
	history(61,647,2,1140)
func standings():
	var list=g.sim.cars.duplicate()
	list.sort_custom(func(a,b): return standings_rank(a)<standings_rank(b))
	return list
func standings_rank(c):
	var rank=g.sim.rank(c)-1
	if not c.place:
		for other in g.sim.cars:
			if other.id<c.id and not other.place and c.d==other.d: rank+=1
	return rank
func tint(id):
	if room.grid:
		if id>=room.names.size(): return g.SMOKE
		return g.Y if id==room.grid.slot else g.ICE
	if id>=2: return g.SMOKE
	return g.Y if id==(0 if room.server else 1) else g.ICE
func history(x,y,count,width):
	var end=room.messages.size()-scroll
	if end==0: g.label("Room chat   /   Press Y or tap Chat",x,y,19,g.SMOKE)
	for i in range(maxi(0,end-count),end):
		var item=room.messages[i]
		var text=room.driver(item[0])+"    "+item[1]
		if field.visible:
			g.ui.draw_multiline_string(g.font,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_LEFT,width,18,2,tint(item[0]),TextServer.BREAK_MANDATORY|TextServer.BREAK_GRAPHEME_BOUND)
			y+=54
		else:
			g.label(fit(text,width,19),x,y,19,tint(item[0]))
			y+=29
func page(step):
	scroll=clampi(scroll+step,0,maxi(0,room.messages.size()-5))
func finish_board(seconds):
	var sim=g.sim
	var me=sim.player
	g.rect(0,0,1280,720,Color(.01,.02,.06,.65))
	var count=room.grid.ids.size() if room.grid else 2
	var spacing=57 if count<=6 else 29
	var bottom=252+spacing*count
	var offset=floori((600-bottom)*.5)
	panel(247,76+offset,786,bottom-47)
	g.label("FINISHED   /   P%02d"%me.place,284,137+offset,34,g.Y,true)
	g.label(g.fmt(me.finish),988,137+offset,33,Color.WHITE,true,2)
	g.label("LIVE STANDINGS",284,193+offset,18,g.ICE,true)
	g.label("TIME LEFT    %d:%02d"%[seconds/60,seconds%60],988,193+offset,21,g.Y,true,2)
	var y=234+offset
	for car in standings():
		if car.id>=count: continue
		var col=tint(car.id)
		g.label("%02d"%sim.rank(car),284,y,19,col,true)
		g.label(fit(room.driver(car.id),300,19),345,y,19,col,true)
		var left=maxi(0,ceili(sim.laps*sim.road.LENGTH-car.d))
		var status=g.fmt(car.finish) if car.place else "%d m remaining"%left
		if not car.place and room.grid and room.grid.quit_ids.has(room.grid.ids[car.id]): status="Disconnected"
		g.label(status,988,y,19,col,false,2)
		if spacing>29:
			var progress=1. if car.place else clampf(car.d/(sim.laps*sim.road.LENGTH),0.,1.)
			g.rect(285,y+11,702,4,Color(.13,.18,.27))
			g.rect(285,y+11,702*progress,4,col)
		y+=spacing
	g.label("Unfinished drivers receive a DNF when time runs out.",285,bottom+offset,16,g.SMOKE)
	btn(530,bottom+offset+44,220,52,"CHAT   /   Y",open,g.ICE)
func draw():
	actions.clear()
	if g.touch.editing or (g.credits and g.credits.visible): return
	if field.visible:
		g.rect(0,0,1280,720,Color(.02,.03,.09,.96))
		g.label("USERNAME    /    12 CHARACTERS" if naming else "ROOM CHAT",62,76,27,g.ICE,true)
		btn(875,110,171,82,"SAVE" if naming else "SEND",func(): submit(field.text),g.Y)
		btn(1060,110,162,82,"BACK",close)
		if not naming:
			history(63,250,5,1140)
			btn(63,555,208,71,"OLDER",page.bind(5))
			btn(287,555,208,71,"NEWER",page.bind(-5))
		return
	if room.grid and board.shown:
		board.draw(self)
		return
	if not room.active:
		if g.mode=="menu" and not room.panel and not g.front.settings:
			if not board.shown and not board.cloud.panel: btn(800,124,454,74,"USERNAME    /    "+fit(room.username,238,22),open.bind(true))
			board.draw(self)
		return
	if g.mode in ["menu","finish"]:
		lobby()
		g.label(room.stats.extra,640,687,15,g.ICE,true,1)
		g.label(room.stats.summary(),42,94,13,g.SMOKE,true)
		if room.stats.recent:
			btn(327,71,230,30,"COPIED" if Time.get_ticks_msec()<copied_until else "COPY NET REPORT",copy_report,g.front.BUTTON,15)
		return
	if options:
		g.rect(0,0,1280,720,Color(.02,.03,.09,.85))
		btn(398,38,484,88,"USERNAME",open.bind(true))
		btn(398,140,484,88,"RESUME",resume,g.Y)
		btn(398,242,484,88,"CHAT",open)
		if room.server: btn(398,344,484,88,"END RACE   /   RETURN TO ROOM",room.return_room)
		btn(398,446,484,88,"LEAVE ROOM",room.shutdown)
		g.label(room.stats.summary()+"    /    JITTER %d ms"%roundi(room.stats.jitter),640,595,22,g.ICE,true,1)
		btn(294,620,692,72,"COPIED" if Time.get_ticks_msec()<copied_until else room.stats.diagnosis+"    /    COPY NETWORK REPORT",copy_report)
		return
	if g.mode=="race":
		var remaining=room.finish_remaining()
		if remaining>=0.:
			var seconds=ceili(remaining)
			if g.sim.player.place:
				finish_board(seconds)
				return
			panel(485,86,310,42)
			g.label("FINISH IN    %d:%02d"%[seconds/60,seconds%60],640,115,22,g.Y if seconds>15 else Color.CORAL,true,1)
	if g.hudless: return
	var net=room.stats
	panel(150,665,980,35)
	g.label(net.extra,640,689,16,g.ICE,true,1)
	panel(939,115,309,42)
	g.label(net.summary(),1094,143,16,g.Y if net.ping>160 or net.loss>3 else g.ICE,true,1)
	if not g.touch.enabled or not g.touch.controls.values().any(func(box): return box.intersects(Rect2(246,25,116,70))):
		btn(246,25,116,70,"CHAT",open)
	if Time.get_ticks_msec()<room.notice_until:
		panel(368,111,537,44)
		history(381,140,1,510)
	var list=standings()
	var first=clampi(list.find(g.sim.player)-2,0,maxi(0,list.size()-5))
	for i in range(first,mini(first+5,list.size())):
		var c=list[i]
		var y=139+(i-first)*31
		panel(29,y,222,30)
		g.label("%02d   "%(i+1)+fit(room.driver(c.id),162,17),41,y+21,17,tint(c.id))
func copy_report():
	room.stats.copy_report()
	copied_until=Time.get_ticks_msec()+2000
func resume(): options=false
