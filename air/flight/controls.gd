extends RefCounted
# Two desktop slots and one pad slot. Axis directions are independent.
# The pad column: right stick pitches and rolls, bumpers yaw, left stick looks around.
const DEFAULTS={
	"pitch_up":[KEY_W,KEY_UP,"a3-"],"pitch_down":[KEY_S,KEY_DOWN,"a3+"],
	"roll_left":[KEY_A,KEY_LEFT,"a2-"],"roll_right":[KEY_D,KEY_RIGHT,"a2+"],
	"yaw_left":[KEY_Q,0,"b9"],"yaw_right":[KEY_E,0,"b10"],
	"throttle_up":[KEY_SHIFT,0,"a5+"],"throttle_down":[KEY_CTRL,0,"a4+"],"boost":[0,0,"b1"],
	"aim_left":[0,0,"a0-"],"aim_right":[0,0,"a0+"],"aim_up":[0,0,"a1-"],"aim_down":[0,0,"a1+"],
	"fire":[-1,0,"b0"],"guns":[KEY_1,0,""],"target":[KEY_T,-2,"b3"],"weapon":[KEY_X,0,"b2"],
	"flare":[KEY_F,0,"b13"],"chaff":[KEY_C,0,"b14"],
	"gear":[KEY_G,0,""],"brake":[KEY_B,0,""],
	"look":[KEY_ALT,0,"b8"],"track":[KEY_L,-3,""],"zoom":[KEY_Z,0,"b6"],
	"view":[KEY_V,0,"b4"],"closer":[-4,0,"b11"],"farther":[-5,0,"b12"],
	"vector":[KEY_SPACE,-8,""],"vectoring":[KEY_Y,0,""],
	"mode":[0,0,"b7"],"scores":[KEY_TAB,0,""],"chat":[KEY_ENTER,0,""],"accept":[KEY_J,0,""],"decline":[KEY_N,0,""],
	"reset":[KEY_R,0,""],"again":[KEY_BACKSPACE,0,""],"next_jet":[KEY_BRACKETRIGHT,0,""],"last_jet":[KEY_BRACKETLEFT,0,""],"next_kit":[KEY_K,0,""],"telemetry":[KEY_F1,0,""],"minds":[KEY_F3,0,""],"menu":[KEY_F2,0,""],"full_screen":[KEY_F11,0,""]
}
const VERSION=4
# Moved in version 3: Space now points the nozzles, so it no longer fires. A slot that still holds the old
# default takes the new one.
const MOVED={"fire":[KEY_SPACE,-1,"b0"]}
# Defaults before version 2, for the actions that moved. A saved slot that still holds one of these was never
# chosen by the player, so it takes the new default. Slots the player did change are kept.
const BEFORE={
	"throttle_up":[KEY_W,0,"a5+"],"throttle_down":[KEY_S,0,"a4+"],
	"boost":[KEY_SHIFT,0,"b1"],"pitch_up":[KEY_DOWN,0,"a1+"],"pitch_down":[KEY_UP,0,"a1-"],
	"roll_left":[KEY_A,0,"a0-"],"roll_right":[KEY_D,0,"a0+"],
	"yaw_left":[KEY_Q,0,"b13"],"yaw_right":[KEY_E,0,"b14"],
	"aim_left":[0,0,"a2-"],"aim_right":[0,0,"a2+"],"aim_up":[0,0,"a3-"],"aim_down":[0,0,"a3+"],
	"flare":[KEY_F,0,"b9"],"chaff":[KEY_C,0,"b10"]
}
const PAD=["A","B","X","Y","Back","Guide","Start","L3","R3","LB","RB","D-pad up","D-pad down","D-pad left","D-pad right"]
const AXES=["Left X","Left Y","Right X","Right Y","LT","RT"]
var map=DEFAULTS.duplicate(true)
var pending=""
var slot=0
var latched={}
var device=0
var dead=.1
var curve=1.7
var gain=1.
var separation=.12
var invert_keys=false # Pitch keys
var invert_stick=false # Pitch stick
var wheel={}
var invert_x=false
var invert_y=false
var touch=false
var typing=false # Writing a message: the keyboard does not fly
func reset():
	invert_x=false
	invert_y=false
	invert_keys=false
	invert_stick=false
	map=DEFAULTS.duplicate(true)
	pending=""
	latched.clear()
func assign(action,column,code):
	var old=map[action][column]
	if code:
		for name in map:
			for i in ([2] if column==2 else [0,1]):
				if map[name][i]==code:
					map[name][i]=old
					map[action][column]=code
					return
	map[action][column]=code
func pad_hint(action):
	if action=="track" and not map.track[2] and map.look[2].begins_with("b"): return title(map.look[2])
	return title(map[action][2])
func hint(action):
	var row=map[action]
	for code in row:
		if code: return title(code)
	return "—"
func title(code):
	if not code: return "—"
	if code is int:
		if code>0: return OS.get_keycode_string(code)
		return ["","Mouse 1","Mouse 2","Middle","Wheel ↑","Wheel ↓","Wheel ←","Wheel →","Mouse 4","Mouse 5"][-code]
	var index=int(code.substr(1,1)) if code.begins_with("a") else int(code.substr(1))
	if code.begins_with("a"): return AXES[index]+(" "+code.right(1) if index<4 else "")
	return PAD[index] if index<PAD.size() else "Button "+str(index)
func read_config(cfg):
	reset()
	invert_x=cfg.get_value("pointer","invert_x",false)
	invert_y=cfg.get_value("pointer","invert_y",false)
	invert_keys=cfg.get_value("pointer","invert_keys",false)
	invert_stick=cfg.get_value("pointer","invert_stick",false)
	var saved=int(cfg.get_value("controls","version",1))
	var old=saved<2
	var legacy=cfg.get_value("pad","bindings",[])
	var old_names=["fire","target","weapon","flare","chaff","boost","look"]
	if legacy is Array and legacy.size()==old_names.size():
		for i in legacy.size(): assign(old_names[i],2,"b"+str(legacy[i]))
	for name in map:
		var row=cfg.get_value("controls",name,[])
		if not row is Array or row.size()!=3: continue
		if not row[0] is int or not row[1] is int or mini(row[0],row[1]) < -9 or not row[2] is String: continue
		var pad=row[2]
		if pad!="" and not valid_pad(pad): continue
		if old:
			# Read against the old defaults, and swap with whatever now sits on a chosen input.
			for i in 3:
				if row[i]!=BEFORE.get(name,MOVED.get(name,DEFAULTS[name]))[i]: assign(name,i,row[i])
		elif saved<3:
			if name in MOVED and row[0]==MOVED[name][0] and row[1]==MOVED[name][1]:
				row=[DEFAULTS[name][0],DEFAULTS[name][1],row[2]]
			map[name]=row.duplicate()
		else: map[name]=row.duplicate()
	# A control added since the file was saved must not share a key the player already uses.
	for name in (["vector","guns"] if saved<3 else [])+(["accept","decline"] if saved<4 else []):
		for i in 2:
			for other in map:
				if other!=name and map[name][i] and map[name][i] in map[other].slice(0,2): map[name][i]=0
func valid_pad(code):
	if code.begins_with("b"): return code.substr(1).is_valid_int() and int(code.substr(1)) in range(JOY_BUTTON_MAX)
	return code.length()==3 and code[0]=="a" and code[1] in "012345" and code[2] in "+-"
func save(cfg):
	cfg.set_value("pointer","invert_x",invert_x)
	cfg.set_value("pointer","invert_y",invert_y)
	cfg.set_value("pointer","invert_keys",invert_keys)
	cfg.set_value("pointer","invert_stick",invert_stick)
	cfg.set_value("controls","version",VERSION)
	for name in map: cfg.set_value("controls",name,map[name].duplicate())
	return cfg.save("user://preset.cfg")
func token(e):
	if e is InputEventKey and not e.echo: return e.keycode
	if e is InputEventMouseButton and e.device!=-1 and e.button_index in range(1,10): return -e.button_index
	if e is InputEventJoypadButton: return "b"+str(e.button_index)
	if e is InputEventJoypadMotion and e.axis<=JOY_AXIS_TRIGGER_RIGHT:
		return "a"+str(e.axis)+("+" if e.axis_value>=0 else "-")
	return null
func detect(e):
	if e is InputEventJoypadMotion:
		var key="a"+str(e.axis)
		if absf(e.axis_value)<.35:
			latched.erase(key)
			return null
		if absf(e.axis_value)<.65 or latched.has(key): return null
		latched[key]=true
	elif not e.is_pressed(): return null
	return token(e)
func source(code):
	if not code: return 0.
	if code is int:
		if code>0: return float(Input.is_key_pressed(code) and not typing)
		if -code in [4,5,6,7]: return float(wheel.has(code))
		if touch: return 0.
		return float(Input.is_mouse_button_pressed(-code))
	if device<0: return 0.
	if code.begins_with("b"): return float(Input.is_joy_button_pressed(device,int(code.substr(1))))
	var axis=int(code[1])
	return shape(Input.get_joy_axis(device,axis)*(1. if code[2]=="+" else -1.),Input.get_joy_axis(device,axis^1) if axis<4 else 0.,axis<4)
# Dead zone, then curve, then gain. The dead zone of one axis grows a little while the other axis
# of that stick is pushed, so a hard pull does not leak into roll. Triggers stay linear.
func shape(value,other,is_stick):
	var edge=clampf(dead+(separation*absf(other) if is_stick else 0.),0.,.8)
	var out=clampf((value-edge)/(1.-edge),0.,1.)
	return minf(1.,pow(out,curve)*gain) if is_stick else out
func keys(name): return maxf(source(map[name][0]),source(map[name][1]))
func pad(name): return source(map[name][2])
func pitch_keys(): return (keys("pitch_up")-keys("pitch_down"))*(-1. if invert_keys else 1.)
func pitch_pad(): return (pad("pitch_up")-pad("pitch_down"))*(-1. if invert_stick else 1.)
func strength(name): return maxf(keys(name),pad(name))
func action_for(code):
	if code:
		for name in map:
			if map[name].has(code): return name
	return ""
