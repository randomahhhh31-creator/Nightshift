extends RefCounted
# All positions are in the same 1280 x 720 canvas space as the garage.
var fingers={}
var enabled=OS.has_feature("android") or OS.get_cmdline_user_args().has("--touch")
var buttons=[]
var scene=""
const DEFAULTS={
	"camera":Rect2(373,22,166,77),"recover":Rect2(551,22,178,77),"pause":Rect2(741,22,162,77),
	"lower":Rect2(32,406,140,84),"higher":Rect2(192,406,140,84),"feather":Rect2(1067,370,170,82),
	"left":Rect2(26,509,148,158),"right":Rect2(189,509,148,158),
	"brake":Rect2(914,528,134,139),"gas":Rect2(1067,457,170,210),
	"slide":Rect2(912,401,136,110)}
var controls=DEFAULTS.duplicate()
var saved={}
var editing=false
var drag=""
var drag_id=-1
var offset=Vector2.ZERO
var origin=Vector2.ZERO
var message=""
var path="user://controls.cfg"
const FOOTER=Rect2(353,595,545,119)
const LABELS={"lower":"GEAR −","higher":"GEAR +","feather":"65% GAS","camera":"CAMERA","recover":"RECOVER","pause":"PAUSE"}
const HOTKEYS={"lower":KEY_Q,"higher":KEY_E,"pause":KEY_P,"camera":KEY_C,"recover":KEY_F}
func valid(action):
	var box=controls[action]
	if not Rect2(5,5,1270,710).encloses(box) or box.intersects(FOOTER): return false
	for other in controls:
		if action!=other and box.intersects(controls[other]): return false
	return true
func restore():
	var file=ConfigFile.new()
	if file.load(path)!=OK: return
	for k in DEFAULTS:
		var point=file.get_value("positions",k,DEFAULTS[k].position)
		if point is Vector2 and point.is_finite(): controls[k]=Rect2(point,DEFAULTS[k].size)
	for k in controls:
		if not valid(k):
			controls=DEFAULTS.duplicate()
			break
func begin_edit(g):
	clear()
	saved=controls.duplicate()
	editing=true
	message=""
	g.front.settings=false
func close_edit(g,save):
	if save:
		var file=ConfigFile.new()
		for k in controls: file.set_value("positions",k,controls[k].position)
		if file.save(path)!=OK:
			message="Could not save. Please retry."
			return
	else: controls=saved.duplicate()
	clear()
	editing=false
	g.front.settings=g.mode=="menu"
func move_control(g,index,p,phase):
	if phase==0 and drag_id==-1:
		if FOOTER.has_point(p):
			if p.x<529: close_edit(g,false)
			elif p.x<704:
				controls=DEFAULTS.duplicate()
				message="Defaults restored. Tap Save to keep."
			else: close_edit(g,true)
			return
		for k in controls:
			if controls[k].has_point(p):
				drag=k
				drag_id=index
				origin=controls[k].position
				offset=origin-p
				message=""
				return
	elif index==drag_id and drag!="":
		var box=controls[drag]
		box.position=(p+offset).clamp(Vector2(6,6),Vector2(1274,714)-box.size)
		controls[drag]=box
		if phase==2:
			if not valid(drag):
				controls[drag]=Rect2(origin,box.size)
				message="Leave space between buttons"
			drag_id=-1
			drag=""
func editor_event(g,e):
	if e is InputEventScreenTouch: move_control(g,e.index,e.position,0 if e.pressed else 2)
	elif e is InputEventScreenDrag: move_control(g,e.index,e.position,1)
	elif e is InputEventMouseButton and e.device!=-1 and e.button_index==MOUSE_BUTTON_LEFT: move_control(g,99,e.position,0 if e.pressed else 2)
	elif e is InputEventMouseMotion and e.device!=-1 and drag_id==99: move_control(g,99,e.position,1)
	elif e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE: close_edit(g,false)
func clear():
	if drag!="": controls[drag]=Rect2(origin,controls[drag].size)
	drag=""
	drag_id=-1
	fingers.clear()
func down(action):
	return fingers.values().has(action)
func throttle():
	if down("gas"): return 1.
	if down("feather"): return .65
	return 0.
func set_finger(index,p):
	fingers.erase(index)
	for action in controls:
		if not action in HOTKEYS and controls[action].has_point(p):
			fingers[index]=action
			return
func key(g,k):
	var e=InputEventKey.new()
	e.keycode=k
	e.pressed=true
	g._input(e)
func event(g,e):
	if editing:
		editor_event(g,e)
		return true
	if g.mode=="menu":
		if e is InputEventMouseMotion: g.front.pointer=e.position
		if e is InputEventScreenTouch:
			if e.pressed and not e.canceled: g.front.click(g,e.position)
			return not (g.credits and g.credits.visible)
		if e is InputEventMouseButton and e.device!=-1 and e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed: g.front.click(g,e.position)
			return not (g.credits and g.credits.visible)
		return false
	if not enabled: return false
	if e is InputEventMouseButton and e.device==-1: return true
	if e is InputEventScreenDrag:
		if e.index in fingers:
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
			if k is String: begin_edit(g)
			else: key(g,k)
			return true
	if g.mode in ["count","race"]: set_finger(e.index,p)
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
	if editing:
		g.rect(0,0,1280,720,Color(.02,.03,.09,.78))
		control_faces(g)
		g.label(message if message else "Drag controls into position",626,584,20,g.ICE,true,1)
		button(g,Rect2(358,610,162,88),"CANCEL","cancel")
		button(g,Rect2(530,610,162,88),"RESET","reset")
		button(g,Rect2(702,610,187,88),"SAVE","save",true)
		return
	if g.link.active and g.mode=="finish": return
	if g.mode=="menu" or not enabled: return
	if g.mode in ["paused","finish"]:
		if not g.link.active:
			button(g,Rect2(380,443,245,75),"RESUME" if g.mode=="paused" else "RACE AGAIN",KEY_P if g.mode=="paused" else KEY_R,true)
			if g.mode=="paused":
				button(g,Rect2(380,535,245,75),"RESTART",KEY_R)
				button(g,Rect2(655,535,245,75),"EDIT LAYOUT","layout")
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
	control_faces(g)
func control_faces(g):
	for action in controls:
		if action in ["lower","higher"] and g.automatic and not editing: continue
		var box=controls[action]
		var active=down(action) or drag==action
		var col=g.Y if action=="gas" else g.ICE if action in HOTKEYS or action=="feather" else Color.WHITE
		if editing and drag==action and not valid(action): col=Color("ff574e")
		if not editing and action in HOTKEYS:
			buttons.append([box,KEY_ESCAPE if action=="pause" and g.link.active else HOTKEYS[action]])
		g.front.block(g,box,col if active else Color(.032,.039,.106,.76),16)
		g.rect(box.position.x+16,box.end.y-6,box.size.x-32,3,g.DARK if active else col)
		if action in ["left","right"]:
			var d=1 if action=="left" else -1
			var center=box.get_center()
			g.ui.draw_polyline(PackedVector2Array([center+Vector2(13*d,-22),center-Vector2(12*d,0),center+Vector2(13*d,22)]),g.DARK if active else col,8,true)
		else:
			var title="ROOM" if action=="pause" and g.link.active else LABELS.get(action,action.to_upper())
			g.label(title,box.get_center().x,box.get_center().y+7,21 if action in LABELS else 25,g.DARK if active else col,true,1)
