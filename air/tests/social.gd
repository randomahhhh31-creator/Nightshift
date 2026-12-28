extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var h=preload("res://main.tscn").instantiate()
	var g=preload("res://main.tscn").instantiate()
	root.add_child(h)
	var other=SubViewport.new()
	other.own_world_3d=true
	root.add_child(other)
	other.add_child(g)
	h.pilots.rename_pilot("Falcon")
	g.pilots.rename_pilot("Meteor")
	h.net.open(h,true,false)
	g.net.open(g,false,false,h.net.code)
	for i in 110: await physics_frame
	g.pilots.post("Hello\n world")
	h.pilots.post("Ready")
	for i in 70: await physics_frame
	print(h.pilots.history,g.pilots.history)
	var ok=h.pilots.history.size()==2 and h.pilots.history==g.pilots.history and g.actors[0].callsign=="Falcon" and h.actors[1].callsign=="Meteor"
	g.toggle()
	g.pilots.board=[{"online":1,"nick":"Meteor","best":100},{"online":0,"nick":"Ace","best":50}]
	g.panel.page("Pilots")
	g.panel.update_board()
	ok=ok and g.panel.board_log.text.contains("Ace") and g.panel.board_log.text.contains("000100") 
	g.panel.page("Chat")
	ok=ok and g.panel.chat_log.text.contains("Hello world")
	print("Social ",ok," ",g.actors[0].callsign," ",h.actors[1].callsign)
	quit(0 if ok else 1)
