extends SceneTree
# Chat and invites over the flight picture, without the menu. Two games on this computer over LAN.
var ok=true
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func press(g,code,text=0):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.keycode=code
		e.unicode=text if down else 0
		e.pressed=down
		g.get_viewport().push_input(e)
func seen(g): return " | ".join(g.comms.said.map(func(s): return " ".join(s[1])))
func run():
	var h=preload("res://main.tscn").instantiate()
	var g=preload("res://main.tscn").instantiate()
	root.add_child(h)
	var other=SubViewport.new()
	other.own_world_3d=true
	other.size=Vector2i(1280,720)
	root.add_child(other)
	other.add_child(g)
	for x in [h,g]: if x.panel.visible: x.toggle()
	press(g,KEY_ENTER)
	check(not g.comms.typing(),"no chat line alone")
	h.pilots.rename_pilot("Falcon")
	g.pilots.rename_pilot("Meteor")
	h.net.open(h,true,false)
	g.net.open(g,false,false,h.net.code)
	for i in 110: await physics_frame
	for x in [h,g]: if x.panel.visible: x.toggle()
	# Written with the keyboard, in flight.
	press(g,KEY_ENTER)
	check(g.comms.typing() and not g.panel.visible,"Enter opens the line, not the menu")
	for ch in "wing up": press(g,KEY_W if ch=="w" else KEY_SPACE if ch==" " else KEY_A,ch.unicode_at(0))
	check(g.comms.entry.text=="wing up","letters go to the line: %s"%g.comms.entry.text)
	var e=InputEventKey.new()
	e.keycode=KEY_W
	e.pressed=true
	Input.parse_input_event(e)
	for i in 6: await physics_frame
	check(g.pilot.controls.keys("pitch_up")==0. and h.pilot.controls.keys("pitch_up")==1.,"and do not fly the aircraft")
	e=e.duplicate()
	e.pressed=false
	Input.parse_input_event(e)
	press(g,KEY_ENTER)
	for i in 40: await physics_frame
	check(not g.comms.typing() and seen(h)=="Meteor  ›  wing up".replace("  "," ") and seen(g)==seen(h),"both see it on the screen: %s"%seen(h))
	h.pilots.post("Copy. "+"long ".repeat(18))
	for i in 40: await physics_frame
	check(g.comms.said.size()==2 and g.comms.said[1][1].size()>1 and g.comms.said[1][1].all(func(r): return g.comms.wide(r)<=g.comms.WIDE),"long lines are folded")
	press(g,KEY_ENTER)
	press(g,KEY_ESCAPE)
	check(not g.comms.typing() and not g.panel.visible,"Esc only closes the line")
	check(g.pilot.controls.typing==false,"the keyboard flies again")
	# An invite from a friend, the way the feed delivers it.
	var solo=preload("res://main.tscn").instantiate()
	var third=SubViewport.new()
	third.own_world_3d=true
	third.size=Vector2i(1280,720)
	root.add_child(third)
	third.add_child(solo)
	if solo.panel.visible: solo.toggle()
	var f=solo.pilots.friends
	solo.pilots.identity.start("user://comms_test")
	f.contacts={"abc":"friend","stranger":"sent"}
	f.names={"abc":"Viper"}
	var now=Time.get_ticks_msec()
	var letter=func(id,code): return {"id":id,"kind":"invite","invite":Marshalls.raw_to_base64(solo.pilots.identity.crypto.encrypt(solo.pilots.identity.key,code.to_utf8_buffer()))}
	var code="FD12"+"AB".repeat(10)
	f.receive(letter.call("stranger",code),now)
	await process_frame
	check(not solo.comms.asking(),"nothing from someone who is not a friend")
	f.receive(letter.call("abc",code),now)
	await process_frame
	check(solo.comms.asking() and solo.comms.who.text=="VIPER INVITES YOU TO FLY" and solo.comms.join.text.contains("[ J ]"),"pop-up in flight: %s   %s   %s"%[solo.comms.who.text,solo.comms.join.text,solo.comms.drop.text])
	press(solo,KEY_N)
	await process_frame
	check(not solo.comms.asking() and f.invite.is_empty(),"N puts it away")
	f.receive(letter.call("abc",code),now)
	await process_frame
	check(not solo.comms.asking(),"the same invite does not come back")
	solo.toggle()
	f.receive(letter.call("abc",code.replace("AB","CD")),now)
	await process_frame
	check(solo.comms.asking() and solo.comms.card.get_index()>=0 and solo.comms.get_index()>solo.panel.get_index(),"shown above the open menu")
	f.invite.until=Time.get_ticks_msec()-1
	await process_frame
	check(not solo.comms.asking(),"gone when it has run out")
	# In a match it can only be put away.
	g.pilots.friends.contacts={"abc":"friend"}
	g.pilots.friends.invite={"from":"abc","code":code,"until":Time.get_ticks_msec()+9000}
	await process_frame
	check(g.comms.asking() and not g.comms.join.visible,"in a match: told, but no way to drop out by accident")
	press(g,KEY_J)
	check(g.net.started and g.net.joined,"J does not leave the match")
	# Joining: the code goes to the room, and the page that shows progress opens.
	solo.toggle()
	var asked=[]
	solo.net=preload("res://tests/comms_room.gd").new()
	solo.net.asked=asked
	f.receive(letter.call("abc",code.replace("AB","EF")),now)
	await process_frame
	press(solo,KEY_J)
	check(asked==[code.replace("AB","EF")] and solo.panel.visible and solo.panel.tab=="Multiplayer" and not solo.comms.asking(),"J joins that room")
	print("COMMS ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
