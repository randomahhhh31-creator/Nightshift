extends SceneTree
var g
func _initialize(): call_deferred("run")
func tap(x,y):
	var e=InputEventScreenTouch.new()
	e.position=Vector2(x,y)
	e.pressed=true
	g._input(e)
	e.pressed=false
	g._input(e)
func run():
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	await RenderingServer.frame_post_draw
	tap(935,237)
	await RenderingServer.frame_post_draw
	assert(g.social.board.cloud.panel)
	tap(88,55)
	await RenderingServer.frame_post_draw
	assert(not g.social.board.cloud.panel)
	tap(717,548)
	assert(g.social.board.shown)
	var board=g.social.board
	board.uid="1d000"
	board.status="Preview"
	board.retry=Time.get_ticks_msec()+60000
	board.enabled=true
	for i in 5:
		var nick=["Apex","Delta","Sky","Nova","Echo"][i]
		var id=["1d000","e2a65","eed91","d0936","38ad6"][i]
		board.people[id]={"id":id,"nick":nick,"laps":[60892+i*813,0,0,0,0,0,0],"free":i!=3}
	board.directory.records["92099"]={"id":"92099","nick":"Echo","laps":[66181,0,0,0,0,0,0],"free":false}
	board.people.erase("38ad6")
	board.directory.contacts={"e2a65":{"state":"friend","nick":"Delta"},"92099":{"state":"friend","nick":"Echo"},"eed91":{"state":"incoming","nick":"Sky"}}
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://docs/board.jpg",.94)
	tap(770,56)
	await RenderingServer.frame_post_draw
	assert(board.friends and board.rows_for_board().size()==3)
	root.get_texture().get_image().save_jpg("res://docs/friends.jpg",.94)
	tap(86,61)
	assert(not board.shown)
	board.enabled=false
	board.people.clear()
	await RenderingServer.frame_post_draw
	tap(932,158)
	assert(g.social.field.visible)
	g.social.profile_path="user://test-room-profile.cfg"
	g.social.field.text="Atlas"
	await RenderingServer.frame_post_draw
	tap(953,140)
	var profile=ConfigFile.new()
	assert(profile.load(g.social.profile_path)==OK and profile.get_value("profile","name")=="Atlas")
	assert(g.link.username=="Atlas")
	var link=g.link
	link.server=true
	link.names=["Atlas","Echo"]
	link.enter_room()
	link.bots=6
	link.log_line(1,"Ready for another lap?")
	await RenderingServer.frame_post_draw
	tap(711,50)
	assert(g.social.field.visible and g.social.naming)
	g.social.field.text="Apex"
	await RenderingServer.frame_post_draw
	tap(953,140)
	assert(link.names[0]=="Apex")
	await RenderingServer.frame_post_draw
	tap(939,58)
	assert(g.social.field.visible)
	g.social.field.text="Let's go!"
	await RenderingServer.frame_post_draw
	tap(953,140)
	assert(link.messages.size()==2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://docs/room.jpg",.94)
	tap(1180,426)
	assert(link.bots==7)
	await RenderingServer.frame_post_draw
	tap(967,550)
	assert(g.sim.cars.size()==9)
	g.mode="race"
	link.deadline=0.
	g.sim.clock=2.
	for i in 12: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://docs/grid.jpg",.94)
	tap(811,63)
	assert(g.social.options)
	await RenderingServer.frame_post_draw
	tap(611,370)
	assert(g.mode=="menu" and link.active)
	link.set_process(false)
	link.relay=preload("res://room_relay.gd").new()
	link.grid=preload("res://grid_room.gd").new()
	link.grid.open(link)
	link.code="FA1200000000000000000000"
	for i in range(1,12):
		link.grid.ids.append(i)
		link.grid.autos.append(1)
		link.grid.models.append(i%4)
		link.names.append("Racer %02d"%i)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://docs/grid_lobby.jpg",.94)
	tap(967,550)
	assert(g.sim.cars.size()==12)
	print("ROOM UI PASS")
	quit()
