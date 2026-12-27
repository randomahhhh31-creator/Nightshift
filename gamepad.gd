extends RefCounted
# Standard Godot layout. One active device at a time.
var device=-1
var active=false
var axes={}
var held={}
var focus=Rect2()
var items=[]
var page=""
var nav=Vector2.ZERO
const DIR={JOY_BUTTON_DPAD_LEFT:Vector2.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2.RIGHT,JOY_BUTTON_DPAD_UP:Vector2.UP,JOY_BUTTON_DPAD_DOWN:Vector2.DOWN}
const RACE={JOY_BUTTON_LEFT_SHOULDER:KEY_Q,JOY_BUTTON_RIGHT_SHOULDER:KEY_E,JOY_BUTTON_Y:KEY_C,JOY_BUTTON_B:KEY_F,JOY_BUTTON_START:KEY_P,JOY_BUTTON_DPAD_UP:KEY_G,JOY_BUTTON_DPAD_DOWN:KEY_T,JOY_BUTTON_DPAD_RIGHT:KEY_N,JOY_BUTTON_BACK:KEY_Y}
func clear():
	axes.clear()
	held.clear()
	nav=Vector2.ZERO
func connection(id,connected,g):
	if connected or id!=device: return
	clear()
	device=-1
	active=false
	if g.mode=="race" and not g.link.active: g.mode="paused"
func axis(id,dead=.14):
	var x=axes.get(id,0.)
	return signf(x)*clampf((absf(x)-dead)/(1.-dead),0.,1.)
func drive(keys):
	if keys.x==0.: keys.x=axis(JOY_AXIS_LEFT_X)
	var brake=axis(JOY_AXIS_TRIGGER_LEFT,.04)
	if keys.y>=0.:
		keys.y=-brake if brake>0. else maxf(keys.y,axis(JOY_AXIS_TRIGGER_RIGHT,.04))
	if held.has(JOY_BUTTON_A): keys.z=1.
	return keys
func rear():
	return held.has(JOY_BUTTON_X) or held.has(JOY_BUTTON_RIGHT_STICK)
func screen(g):
	if g.touch.editing: return "edit"
	if g.credits and g.credits.visible: return "credits"
	if g.social.field.visible: return "text"
	if g.social.board.cloud.panel: return "account"
	if g.social.board.shown: return "board"
	if g.social.options: return "options"
	if g.link.active and g.mode in ["menu","finish"]: return "lobby"
	if g.link.panel: return "join" if g.link.entry else "online"
	if g.front.settings: return "settings"
	return g.mode
func collect(g):
	var current=screen(g)
	if page!=current:
		page=current
		focus=Rect2()
	items.clear()
	if page in ["credits","edit","count","race","finish","paused"]: return
	if page in ["menu","settings","online","join"]:
		for pair in g.front.buttons:
			if pair[1] is String and pair[1]=="layout": continue
			items.append(pair)
	items.append_array(g.social.actions)
	if items.is_empty(): return
	if not items.any(func(p):return p[0]==focus):
		focus=items[0][0]
		for pair in items:
			if page=="menu" and pair[1] is int and pair[1]==KEY_ENTER: focus=pair[0]
			if page=="options" and pair[0].position.y==140: focus=pair[0]
			if page=="lobby" and pair[0].position.y==499: focus=pair[0]
	if active:
		g.ui.draw_rect(focus.grow(2.),Color("10213a"),false,6.)
		g.ui.draw_rect(focus.grow(2.),Color.WHITE,false,3.)
func move_focus(dir):
	var best=INF
	var next=focus
	for pair in items:
		var delta=pair[0].get_center()-focus.get_center()
		var along=dir.dot(delta)
		if along<15.: continue
		var across=absf(dir.cross(delta))
		var score=along+across*2.+across*across/along
		if score<best:
			best=score
			next=pair[0]
	focus=next
func accept(g):
	if page!=screen(g): return
	for pair in items:
		if pair[0]!=focus: continue
		if pair[1] is Callable: pair[1].call()
		else: g.front.click(g,focus.get_center())
		items.clear()
		return
func event(g,e):
	if not (e is InputEventJoypadButton or e is InputEventJoypadMotion):
		if e is InputEventMouseButton or e is InputEventScreenTouch: active=false
		return false
	var motion=e is InputEventJoypadMotion
	var pressed=absf(e.axis_value)>.22 if motion else e.pressed
	if device!=e.device:
		if not pressed: return true
		clear()
		device=e.device
	if pressed: active=true
	var current=screen(g)
	var driving=current in ["race","count"]
	var dir=Vector2.ZERO
	var k=-1
	if motion:
		axes[e.axis]=e.axis_value
		if driving or e.axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]: return true
		var x=axis(JOY_AXIS_LEFT_X)
		var y=axis(JOY_AXIS_LEFT_Y)
		if maxf(absf(x),absf(y))<.3: nav=Vector2.ZERO
		if maxf(absf(x),absf(y))<.58: return true
		dir=Vector2(signf(x),0) if absf(x)>absf(y) else Vector2(0,signf(y))
		if dir==nav: return true
		nav=dir
	else:
		k=e.button_index
		if not pressed:
			held.erase(k)
			return true
		if driving:
			held[k]=true
			if RACE.has(k) and (k!=JOY_BUTTON_BACK or g.link.active): g.touch.key(g,RACE[k])
			return true
		dir=DIR.get(k,Vector2.ZERO)
	if current=="edit":
		if k==JOY_BUTTON_B: g.touch.close_edit(g,false)
	elif current in ["paused","finish"]:
		if k in [JOY_BUTTON_A,JOY_BUTTON_START]: g.touch.key(g,KEY_P if current=="paused" else KEY_ENTER)
		elif k==JOY_BUTTON_X: g.touch.key(g,KEY_R)
		elif k==JOY_BUTTON_B: g.touch.key(g,KEY_ESCAPE)
	elif k==JOY_BUTTON_B or (k==JOY_BUTTON_START and current=="options"):
		g.touch.key(g,KEY_ESCAPE)
	elif current=="credits":
		g.credits.scroll_vertical+=dir.y*6.
	elif dir!=Vector2.ZERO: move_focus(dir)
	elif k==JOY_BUTTON_A: accept(g)
	elif current=="menu" and k in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		g.touch.key(g,KEY_BRACKETLEFT if k==JOY_BUTTON_LEFT_SHOULDER else KEY_BRACKETRIGHT)
	elif k==JOY_BUTTON_START and current in ["menu","lobby","join","text"]: g.touch.key(g,KEY_ENTER)
	return true
