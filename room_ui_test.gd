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
	print("ROOM UI PASS")
	quit()
