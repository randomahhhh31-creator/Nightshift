extends SceneTree
var g
func press(k,down=true):
	var e=InputEventKey.new()
	e.keycode=k
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func tap(k):
	press(k)
	press(k,false)
func _initialize(): call_deferred("run")
func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	assert(g.sound.music.playing and g.sound.music.stream.get_length()>0.)
	tap(KEY_I)
	assert(g.credits.visible and g.credits.text.contains("Ouroboros"))
	tap(KEY_ESCAPE)
	tap(KEY_U)
	assert(g.link.panel)
	tap(KEY_J)
	assert(g.link.entry)
	tap(KEY_ESCAPE)
	assert(not g.link.panel)
	var first_song=g.sound.index
	for i in g.sound.tracks.size():
		tap(KEY_N)
		await process_frame
		assert(g.sound.index==(first_song+i+1)%g.sound.tracks.size() and g.sound.music.playing and g.sound.music.stream.get_length()>0.)
	tap(KEY_L)
	assert(not g.world.tracing)
	tap(KEY_L)
	assert(g.world.tracing)
	tap(KEY_ENTER)
	assert(g.mode=="count")
	g.countdown=.02
	press(KEY_W)
	for i in 100: await physics_frame
	assert(g.mode=="race" and g.sim.chassis.gear==1 and g.sim.chassis.speed>10.)
	assert(g.sim.chassis.automatic)
	tap(KEY_G)
	tap(KEY_E)
	tap(KEY_T)
	assert(g.sim.chassis.gear==2 and g.telemetry)
	press(KEY_W,false)
	press(KEY_D)
	press(KEY_SPACE)
	for i in 20: await physics_frame
	assert(g.sim.chassis.rack>.1 and g.sim.chassis.hand>.9)
	press(KEY_D,false)
	press(KEY_SPACE,false)
	tap(KEY_Q)
	assert(g.sim.chassis.gear==1)
	tap(KEY_P)
	assert(g.mode=="paused")
	tap(KEY_P)
	tap(KEY_F)
	assert(g.sim.chassis.speed==0.)
	tap(KEY_Q)
	assert(g.sim.chassis.gear==-1)
	tap(KEY_ESCAPE)
	assert(g.mode=="menu")
	for j in 3: tap(KEY_DOWN)
	assert(g.row==3)
	tap(KEY_O)
	assert(g.track_id==4 and g.rivals==0 and g.choice==1)
	tap(KEY_BRACKETRIGHT)
	assert(g.track_id==5)
	tap(KEY_BRACKETRIGHT)
	assert(g.track_id==6)
	tap(KEY_BRACKETRIGHT)
	assert(g.track_id==0)
	tap(KEY_BRACKETLEFT)
	tap(KEY_BRACKETLEFT)
	tap(KEY_BRACKETLEFT)
	assert(g.track_id==4)
	tap(KEY_X)
	assert(g.track_id==5 and g.sound.index==g.sound.stations[1][0])
	print("Controls passed")
	for p in g.sound.get_children(): p.stop()
	await create_timer(.2).timeout
	quit()






















