extends RefCounted
# All positions are in the same 1280 x 720 canvas space as the garage.
var fingers={}
var enabled=OS.has_feature("android") or OS.get_cmdline_user_args().has("--touch")
var buttons=[]
var scene=""
const CONTROLS={
	"left":Rect2(26,509,148,158),"right":Rect2(189,509,148,158),
	"brake":Rect2(914,528,134,139),"gas":Rect2(1067,457,170,210),
	"slide":Rect2(912,401,136,110)}
func clear():
	fingers.clear()
func down(action):
	return fingers.values().has(action)
func throttle():
	if down("gas"): return 1.
	if down("feather"): return .65
	return 0.
func set_finger(index,p):
	fingers.erase(index)
	for action in CONTROLS:
		if CONTROLS[action].has_point(p):
			fingers[index]=action
			return
	if Rect2(1067,377,170,80).has_point(p): fingers[index]="feather"
func key(g,k):
	var e=InputEventKey.new()
	e.keycode=k
	e.pressed=true
	g._input(e)
func event(g,e):
	if not enabled: return false
	if e is InputEventMouseButton and e.device==-1: return true
	if e is InputEventScreenDrag:
		if e.index in fingers or (g.mode in ["race","count"] and e.position.y>375):
			set_finger(e.index,e.position)
		return true
	if not e is InputEventScreenTouch: return false
	fingers.erase(e.index)
	if not e.pressed or e.canceled: return true
	var p=e.position
	if g.credits and g.credits.visible:
		if p.y<72 or p.x>1160: g.credits.hide()
		return false
	for item in buttons:
		if item[0].has_point(p):
			var k=item[1]
			if k is String and k=="paste": g.link.code=DisplayServer.clipboard_get().strip_edges().replace("-","").replace(" ","").to_upper().left(24)
			elif k is String:
				if g.link.code.length()<24: g.link.code+=k
			else: key(g,k)
			return true
	if g.link.panel: return true
	if g.mode=="menu":
		var click=InputEventMouseButton.new()
		click.position=p
		click.pressed=true
		click.device=11
		g._input(click)
	elif g.mode in ["count","race"]: set_finger(e.index,p)
	return true
func button(g,box,title,k,bright=false):
	buttons.append([box,k])
	g.ui.draw_rect(box,g.Y if bright else Color(.05,.055,.13,.93))
	g.label(title,box.get_center().x,box.get_center().y+7,19,g.DARK if bright else Color.WHITE,true,1)
func draw(g):
	buttons.clear()
	if g.mode!=scene:
		if g.mode not in ["count","race"]: clear()
		scene=g.mode
	if g.credits and g.credits.visible:
		button(g,Rect2(1050,5,180,60),"CLOSE",KEY_ESCAPE)
		return
	if g.link.panel:
		room(g)
		return
	if g.mode=="menu":
		g.label("Tap left or right to change car, track and grid",42,695,18,g.SMOKE)
		button(g,Rect2(538,657,180,59),"AUTO" if g.automatic else "MANUAL",KEY_G)
		button(g,Rect2(729,657,165,59),"MUSIC "+("ON" if g.sound.radio else "OFF"),KEY_B)
		button(g,Rect2(905,657,165,59),"SOUND "+("OFF" if g.sound.mute else "ON"),KEY_M)
		button(g,Rect2(1081,657,165,59),"CREDITS",KEY_I)
		button(g,Rect2(1050,90,192,62),"NEXT SONG",KEY_N)
		button(g,Rect2(1050,161,192,62),"TRACING "+("ON" if g.tracing else "OFF"),KEY_L)
		return
	if g.mode in ["paused","finish"]:
		if not g.link.active:
			button(g,Rect2(380,443,245,75),"RESUME" if g.mode=="paused" else "RACE AGAIN",KEY_P if g.mode=="paused" else KEY_R,true)
			if g.mode=="paused": button(g,Rect2(380,535,245,65),"RESTART",KEY_R)
		button(g,Rect2(655,443,245,75),"GARAGE",KEY_ESCAPE)
		return
	var a=g.sim.chassis
	var p=g.sim.player
	g.slant(492,618,277,76,Color(.04,.04,.11,.78))
	g.label("%03d"%int(a.speed*3.6),522,674,47,g.Y,true)
	g.label("KM/H",639,671,17,g.SMOKE)
	g.label("R" if a.gear<0 else str(a.gear),731,674,36,Color.WHITE,true,1)
	g.rect(509,688,250*clampf(a.rpm/a.REDLINE,0.,1.),4,g.ICE)
	if a.slide_grace>0.: g.label("DRIFT   %d m"%int(a.sliding_distance),640,598,20,g.ICE,true,1)
	if p.wear.length()>.02: g.label("POWER  %d%%   GRIP  %d%%"%[roundi(p.engine_scale*100),roundi(100*minf(p.suspension.x,p.suspension.y))],641,145,16,g.Y,true,1)
	if g.mode=="count" or g.sim.clock<.8:
		var title="GO!" if g.mode=="race" else ("..." if g.countdown>3. else str(ceili(g.countdown)))
		g.slant(550,175,164,90,g.DARK)
		g.label(title,640,246,66,g.Y,true,1)
	if p.place: g.label("WAITING FOR RIVAL",640,182,20,g.Y,true,1)
	for action in CONTROLS:
		var box=CONTROLS[action]
		var active=down(action)
		var col=g.Y if action=="gas" else Color.WHITE
		g.ui.draw_rect(box,col if active else Color(.03,.035,.09,.52))
		g.ui.draw_rect(box,Color(col,.75),false,2.)
		if action in ["left","right"]:
			var d=1 if action=="left" else -1
			var center=box.get_center()
			g.ui.draw_polyline(PackedVector2Array([center+Vector2(13*d,-22),center-Vector2(12*d,0),center+Vector2(13*d,22)]),g.DARK if active else col,8,true)
		else: g.label(action.to_upper(),box.get_center().x,box.get_center().y+9,25,g.DARK if active else col,true,1)
	g.ui.draw_rect(Rect2(1067,377,170,76),g.ICE if down("feather") else Color(.04,.04,.12,.57))
	g.label("65% GAS",1152,422,18,g.DARK if down("feather") else g.ICE,true,1)
	button(g,Rect2(403,23,138,61),"CAMERA",KEY_C)
	button(g,Rect2(551,23,158,61),"RECOVER",KEY_F)
	button(g,Rect2(719,23,144,61),"LEAVE" if g.link.active else "PAUSE",KEY_ESCAPE if g.link.active else KEY_P)
	if not g.automatic:
		button(g,Rect2(32,406,140,84),"GEAR −",KEY_Q)
		button(g,Rect2(192,406,140,84),"GEAR +",KEY_E)
func room(g):
	var l=g.link
	g.rect(0,0,1280,720,Color(.025,.026,.073,.96))
	g.label("HEAD TO HEAD",640,95,44,g.Y,true,1)
	g.label(l.message,640,157,21,Color.WHITE,false,1)
	button(g,Rect2(31,37,135,65),"BACK",KEY_ESCAPE)
	if l.entry:
		g.label(l.code+"_",640,240,32,g.ICE,true,1)
		for i in 16:
			var ch="0123456789ABCDEF".substr(i,1)
			button(g,Rect2(182+(i%8)*116,288+floori(i/8.)*90,104,78),ch,ch)
		button(g,Rect2(184,495,250,75),"PASTE","paste")
		button(g,Rect2(451,495,250,75),"DELETE",KEY_BACKSPACE)
		button(g,Rect2(718,495,380,75),"JOIN",KEY_ENTER,true)
	elif l.relay or l.peer:
		if l.ready_online or l.peer:
			g.label(l.code,640,282,32,g.ICE,true,1)
			if l.server: button(g,Rect2(470,354,340,82),"COPY CODE",KEY_C,true)
			if l.peer and l.server: button(g,Rect2(470,468,340,75),"CHANGE NETWORK",KEY_TAB)
	else:
		button(g,Rect2(283,240,346,95),"HOST ONLINE",KEY_H,true)
		button(g,Rect2(650,240,346,95),"JOIN CODE",KEY_J)
		button(g,Rect2(470,402,340,75),"HOST LAN",KEY_L)
	g.label("Online via EMQX    /    Share the code privately",640,652,18,g.SMOKE,false,1)
