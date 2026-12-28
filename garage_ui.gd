extends RefCounted
# Shared touch and mouse menus. Each action is registered with its full drawn rectangle.
const PANEL=Color("151831")
const BUTTON=Color("272c4a")
const DIM=Color("aeb8da")
const BASE=Color("0b0e21")
const LIGHT=Color("f5f6ff")
var buttons=[]
var settings=false
var pointer=Vector2(-1,-1)
var copied_until=0
func block(g,box,color,r=14):
	var style=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(r)
	g.ui.draw_style_box(style,box)
func button(g,box,title,action,col=BUTTON,size=24):
	buttons.append([box,action])
	var hot=box.has_point(pointer) and not g.touch.enabled
	block(g,box,col.lightened(.14) if hot else col)
	g.label(title,box.get_center().x,box.get_center().y+size*.34,size,BASE if col==g.Y or col==g.ICE else LIGHT,true,1)
func choose(g,y,index,title,value,subtitle):
	var active=not g.pad.active and g.row==index and not g.touch.enabled
	block(g,Rect2(28,y,464,103),Color("252846") if active else PANEL)
	if active: block(g,Rect2(28,y+18,4,67),g.Y,2)
	button(g,Rect2(34,y+6,82,91),"‹",Vector2i(index,-1),BUTTON,44)
	button(g,Rect2(404,y+6,82,91),"›",Vector2i(index,1),BUTTON,44)
	g.label(title,260,y+25,16,DIM,false,1)
	g.label(value,260,y+61,27,Color(g.Drive.PAINT[g.choice]) if index==0 else LIGHT,true,1)
	g.label(subtitle,260,y+87,16,DIM,false,1)
func garage(g):
	g.ui.draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(569,0),Vector2(504,720),Vector2(0,720)]),Color(.037,.044,.105,.975))
	for j in 3: g.slant(31+j*18,34,11,37,g.Y)
	g.label("NIGHTSHIFT",105,72,44,LIGHT,true)
	g.label("D-PAD    Move     A    Select     B    Back" if g.pad.active else "01    /    RACE SETUP",34,119,19,g.ICE,true)
	g.label("v"+str(ProjectSettings.get_setting("application/config/version")),486,119,16,DIM,false,2)
	choose(g,142,3,"CIRCUIT   %02d / %02d"%[g.track_id+1,g.Course.NAMES.size()],g.Course.NAMES[g.track_id].to_upper(),"%.2f KM    ·    %s"%[g.road.LENGTH*.001,g.Course.STYLE[g.track_id]])
	var spec=g.Drive.Chassis.SETUP[g.choice]
	choose(g,257,0,"MACHINE   0%d / 04"%(g.choice+1),g.Drive.NAMES[g.choice].to_upper(),"%s   ·   %d kW   ·   %s"%[["TURBO I6","ROTARY","V8","V12"][g.choice],int(spec[0]),"AWD" if spec[5]>0. else "RWD"])
	for i in 2:
		var y=372+i*101
		block(g,Rect2(28,y,464,89),PANEL)
		if not g.pad.active and g.row==i+1 and not g.touch.enabled: block(g,Rect2(28,y+12,4,65),g.Y,2)
		g.label("RIVALS" if i==0 else "LAPS",49,y+54,22,LIGHT,true)
		button(g,Rect2(216,y+4,82,81),"−",Vector2i(i+1,-1),BUTTON,31)
		g.label("%02d"%(g.rivals if i==0 else g.laps),351,y+57,33,g.Y,true,1)
		button(g,Rect2(404,y+4,82,81),"+",Vector2i(i+1,1),BUTTON,30)
	button(g,Rect2(28,590,464,103),"START    /    RACE    ›" if g.pad.active else "RACE     ›" if g.touch.enabled else "ENTER    /    RACE    ›",KEY_ENTER,g.Y,32)
	block(g,Rect2(588,24,177,178),Color(.036,.047,.119,.85))
	g.ui.draw_set_transform(Vector2(144,17),0.,Vector2(.8,.8))
	g.ui.draw_polyline(g.preview,g.ICE,4.,true)
	g.ui.draw_circle(g.preview[0],8.,g.Y)
	g.ui.draw_set_transform(Vector2.ZERO)
	button(g,Rect2(801,25,216,87),"DRIFT PARK",KEY_O,BASE,22)
	button(g,Rect2(1031,25,222,87),"SETTINGS","settings",BASE,22)
	var y=586
	block(g,Rect2(550,520,704,55),Color(.036,.047,.119,.91))
	if not g.social.board.offer:
		block(g,Rect2(550,470,704,42),Color(.036,.047,.119,.88))
		g.label("Visible   /   Name and lap times shared   ·   Tap below to hide" if g.social.board.enabled else "Hidden   /   Tap below to appear online",571,498,17,LIGHT,true)
	g.label("LAN",1198,556,19,LIGHT,true,1)
	buttons.append([Rect2(1134,490,120,91),KEY_U])
	button(g,Rect2(550,y,160,107),"DUEL","host",g.ICE,23)
	button(g,Rect2(719,y,179,107),"HOST 12","grid",g.Y,23)
	button(g,Rect2(908,y,346,107),"JOIN CODE","join",PANEL,27)
func options(g):
	g.rect(0,0,1280,720,Color(.026,.034,.091,.96))
	button(g,Rect2(35,27,184,89),"‹  BACK","back")
	g.label("SETTINGS",640,93,43,LIGHT,true,1)
	var options=[
		["GEARBOX", "AUTO" if g.automatic else "MANUAL",KEY_G],
		["SOUND", "OFF" if g.sound.mute else "ON",KEY_M],
		["MUSIC", "ON" if g.sound.radio else "OFF",KEY_B],
		["SPEED FX", "ON" if g.speed_fx else "OFF",KEY_V],
		["TRACING", "ON" if g.tracing else "OFF",KEY_L],
		["CREDITS", "VIEW",KEY_I]]
	for i in options.size():
		var b=Rect2(90+556*(i%2),155+int(i/2)*106,541,94)
		block(g,b,PANEL)
		g.label(options[i][0],b.position.x+27,b.position.y+56,23,LIGHT,true)
		g.label(options[i][1],b.end.x-30,b.position.y+56,23,g.ICE,true,2)
		buttons.append([b,options[i][2]])
	button(g,Rect2(90,488,541,98),"NEXT SONG",KEY_N)
	button(g,Rect2(646,488,541,98),"EDIT TOUCH LAYOUT","layout",g.Y)
	g.label(g.sound.SONGS[g.sound.index].to_upper()+"    /    "+g.sound.artist(),640,646,20,DIM,true,1)
func room(g):
	var l=g.link
	g.rect(0,0,1280,720,Color(.027,.035,.086,.965))
	button(g,Rect2(28,26,180,88),"‹   BACK",KEY_ESCAPE)
	g.label("HEAD TO HEAD",640,89,45,LIGHT,true,1)
	g.label("PC   +   ANDROID     /     ONLINE & LAN",640,131,19,g.ICE,true,1)
	if l.entry:
		var grouped=""
		for j in l.code.length():
			if j and j%4==0: grouped+=" "
			grouped+=l.code[j]
		g.label(grouped+"_",640,211,33,LIGHT,true,1)
		g.label("Enter the room code or paste your invite" if l.message.begins_with("Type") else l.message,640,257,21,DIM,false,1)
		for i in 16:
			var ch="0123456789ABCDEF".substr(i,1)
			button(g,Rect2(72+(i%8)*143,288+floori(i/8.)*114,130,101),ch,ch,BUTTON,32)
		button(g,Rect2(72,548,330,112),"PASTE","paste")
		button(g,Rect2(416,548,330,112),"DELETE",KEY_BACKSPACE)
		button(g,Rect2(760,548,443,112),"JOIN    ›",KEY_ENTER,g.Y,30)
	elif l.relay or l.peer:
		g.label(l.message,640,219,23,DIM,false,1)
		if l.ready_online or l.peer:
			block(g,Rect2(75,252,1130,124),PANEL)
			var grouped=""
			for j in l.code.length():
				if j and j%4==0: grouped+=" "
				grouped+=l.code[j]
			g.label(grouped,640,329,41,LIGHT,true,1)
			if l.server:
				if g.social.board.target: g.label("Inviting "+g.social.board.target.nick,640,390,18,g.ICE,true,1)
				button(g,Rect2(358,408,564,111),"COPIED" if Time.get_ticks_msec()<copied_until else "COPY ROOM CODE",KEY_C,g.Y,28)
				if l.peer: button(g,Rect2(358,541,564,92),"CHANGE NETWORK   /   "+l.addresses[l.selected],KEY_TAB,BUTTON,21)
	else:
		g.label(l.message if l.message else "The host chooses the circuit and lap count.",640,210,22,DIM,false,1)
		button(g,Rect2(74,254,554,138),"DIRECT DUEL" if g.link.Config.legacy() else "HOST ONLINE",KEY_H,g.Y,32)
		button(g,Rect2(653,254,554,138),"JOIN CODE",KEY_J,g.ICE,32)
		button(g,Rect2(356,428,568,114),"HOST ON LAN",KEY_L)
	if not l.entry: g.label("HOST 12 uses relay only   ·   DUEL shares IPs   ·   LAN is unencrypted" if g.link.Config.legacy() else "Online rooms connect directly, up to 12 drivers   ·   LAN is unencrypted",640,684,19,DIM,false,1)
func draw(g):
	buttons.clear()
	if g.credits and g.credits.visible:
		button(g,Rect2(1058,0,200,69),"CLOSE",KEY_ESCAPE)
	elif g.link.panel: room(g)
	elif settings: options(g)
	else: garage(g)
func click(g,p):
	for item in buttons:
		if not item[0].has_point(p): continue
		var k=item[1]
		if k is Vector2i:
			g.row=k.x
			g.change(k.y)
		elif k is String:
			match k:
				"grid":
					g.link.panel=true
					g.link.connect_room(true,true)
				"host","join":
					g.link.panel=true
					g.touch.key(g,KEY_H if k=="host" else KEY_J)
				"settings": settings=true
				"back": settings=false
				"layout": g.touch.begin_edit(g)
				"paste": g.link.code=DisplayServer.clipboard_get().strip_edges().replace("-","").replace(" ","").to_upper().left(24)
				_:
					if g.link.entry and g.link.code.length()<24: g.link.code+=k
		else:
			if k==KEY_C and g.link.panel: copied_until=Time.get_ticks_msec()+1750
			g.touch.key(g,k)
		buttons.clear()
		return
