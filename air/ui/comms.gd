extends Control
# What other people say and ask, over the flight picture: room chat, the message being written, and
# invites. None of it needs the menu, and the aircraft keeps flying.
const TUNE=preload("res://tuning/hud.tres")
const FONT=preload("res://assets/hud.ttf")
const SIZE=15
const ROW=18.
const WIDE=440.
const TALK_RECT=Rect2(14,70,96,30) # Touch only
var game
var said=[] # [shown until, rows]
var entry=LineEdit.new()
var card=PanelContainer.new()
var who=Label.new()
var left=Label.new()
var join=Button.new()
var drop=Button.new()
var rung=-99999 # When an invite last made a sound
func setup(g):
	game=g
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	entry.placeholder_text="Message room   /   Enter sends, Esc cancels"
	entry.max_length=100
	entry.size=Vector2(WIDE,34)
	entry.add_theme_font_override("font",FONT)
	entry.add_theme_font_size_override("font_size",SIZE)
	entry.add_theme_stylebox_override("normal",g.panel.style("060b0ae0","ffb058"))
	entry.add_theme_stylebox_override("focus",g.panel.style("00000000","ffb058"))
	# Tab and the arrow keys stay in the line.
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: entry.set_focus_neighbor(side,^".")
	entry.focus_next=^"."
	entry.focus_previous=^"."
	entry.text_submitted.connect(send)
	entry.focus_exited.connect(stop)
	entry.hide()
	add_child(entry)
	card.theme=g.panel.theme
	card.add_theme_stylebox_override("panel",g.panel.style("0b1310f2","ffb058"))
	card.custom_minimum_size.x=360
	var rows=VBoxContainer.new()
	card.add_child(rows)
	for l in [who,left]: rows.add_child(l)
	who.add_theme_color_override("font_color",TUNE.target)
	left.add_theme_color_override("font_color",TUNE.dim)
	left.add_theme_font_size_override("font_size",14)
	var pair=HBoxContainer.new()
	rows.add_child(pair)
	for b in [join,drop]:
		b.focus_mode=FOCUS_NONE # Enter and the controller belong to the flight and the menu
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		b.custom_minimum_size.y=38
		b.add_theme_stylebox_override("normal",g.panel.style("3a2208","ffb058") if b==join else g.panel.style("0d1713e0","35503f"))
		b.add_theme_stylebox_override("hover",g.panel.style("5a360c","ffcf94"))
		pair.add_child(b)
	join.pressed.connect(func(): answer(true))
	drop.pressed.connect(func(): answer(false))
	card.hide()
	add_child(card)
# Chat
func hear(text):
	said.append([Time.get_ticks_msec()+int(TUNE.chat_seconds*1000.),fold(text)])
	if said.size()>TUNE.chat_lines: said.pop_front()
func wide(s): return FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,SIZE).x
func fold(text):
	var rows=[]
	var row=""
	for word in text.split(" ",false):
		while wide(word)>WIDE:
			var n=1
			while wide(word.left(n+1))<=WIDE: n+=1
			if row: rows.append(row)
			row=""
			rows.append(word.left(n))
			word=word.substr(n)
		if row and wide(row+" "+word)>WIDE:
			rows.append(row)
			row="  "+word
		else: row=row+" "+word if row else word
	if row: rows.append(row)
	return rows
func typing(): return entry.visible
func write():
	if not game.net.started: return
	if not game.net.joined:
		game.arena.say("NOBODY ELSE IN THE ROOM YET")
		return
	entry.clear()
	entry.show()
	entry.grab_focus()
	entry.edit()
	game.pilot.controls.typing=true
func send(text):
	game.pilots.post(text)
	stop()
func stop():
	if not entry.visible: return
	entry.hide()
	game.pilot.controls.typing=false
# Invites
func asking(): return card.visible
func rows_of(invite): return "%s INVITES YOU TO FLY"%game.pilots.friends.called(invite.from).to_upper()
func ring():
	if Time.get_ticks_msec()-rung<4000: return
	rung=Time.get_ticks_msec()
	game.audio.play_fx("lock",.9,.8)
func answer(yes):
	if not asking(): return
	var f=game.pilots.friends
	if not yes: f.decline()
	elif game.net.started: game.arena.say("LEAVE THIS MATCH FIRST   /   ESC  MULTIPLAYER")
	else:
		stop()
		# The page shows how joining goes, and the first time a note has to be confirmed with the mouse.
		if not game.panel.visible: game.toggle()
		f.accept()
	refresh()
func refresh():
	var f=game.pilots.friends
	var ms=f.invite.until-Time.get_ticks_msec() if f.invite else 0
	card.visible=ms>0
	if not card.visible: return
	var pad=game.pilot.using_pad
	var flying=not game.panel.visible and not game.pilot.touch
	var c=game.pilot.controls
	who.text=rows_of(f.invite)
	left.text=("Leave this match to join.   " if game.net.started else "")+"%d s left"%ceili(ms/1000.)
	join.visible=not game.net.started
	join.text="JOIN"+("   [ %s ]"%("D-pad up" if pad else c.hint("accept")) if flying else "")
	drop.text="DISMISS"+("   [ %s ]"%("D-pad down" if pad else c.hint("decline")) if flying else "")
func _process(_dt):
	if not game: return
	if typing() and (game.panel.visible or not game.net.joined): stop()
	refresh()
	if card.visible: card.position=game.layout.off(1,0)+Vector2(1258-card.size.x,196 if game.pilot.touch else 126)
	if typing(): entry.position=origin()+Vector2(0,1.)
	queue_redraw()
# The line being written, with the messages under it, below the room status. On touch below the radar.
func origin(): return game.layout.off(0,0)+(Vector2(22,262) if game.pilot.touch else Vector2(22,68))
func _draw():
	if not game or game.panel.visible or not game.net.started: return
	var at=origin()+Vector2(0,40. if typing() else 0.)
	if game.pilot.touch and game.net.joined and not typing():
		var r=Rect2(game.layout.off(0,0)+TALK_RECT.position,TALK_RECT.size)
		draw_rect(r,TUNE.panel_back)
		line("CHAT",r.position+Vector2(12,20),TUNE.flight)
	var now=Time.get_ticks_msec()
	var most=4 if game.pilot.touch else 9
	# Newest first, so what does not fit is always the oldest. Everything comes back while writing.
	var y=0
	for i in range(said.size()-1,-1,-1):
		var life=said[i][0]-now
		if life<=0 and not typing(): break
		if y+said[i][1].size()>most: break
		var c=Color(TUNE.target if i==said.size()-1 else TUNE.flight,1. if typing() else clampf(life/900.,0.,1.))
		for row in said[i][1]:
			draw_rect(Rect2(at+Vector2(-6,y*ROW-2.),Vector2(wide(row)+12.,ROW)),Color(TUNE.panel_back,TUNE.panel_back.a*c.a))
			line(row,at+Vector2(0,13.+y*ROW),c)
			y+=1
func line(s,at,c):
	draw_string_outline(FONT,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,SIZE,5,Color(.04,.08,.086,.85*c.a))
	draw_string(FONT,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,SIZE,c)
