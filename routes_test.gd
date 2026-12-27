extends SceneTree
var g
func _initialize(): call_deferred("go")
func snap(tag):
 g.world.update(g.cam)
 g.ui.queue_redraw()
 for i in 3: await RenderingServer.frame_post_draw
 var img=root.get_texture().get_image()
 img.resize(768,432)
 img.save_jpg("res://."+tag+".jpg",.94)
func go():
 g=load("res://main.tscn").instantiate()
 root.add_child(g)
 for i in [5,0]:
  g.switch_track(i-g.track_id)
  await create_timer(.13).timeout
  await snap("menu"+str(i))
  g.demo=true
  g.start()
  g.mode="race"
  g.sound.banner=0.
  for n in 1900:
   g.sim.tick(1./60,preload("res://bench.gd").test_input(g.sim))
   g.position_cars(1./60)
   if n==[590,1010,1370,800,530,440][i]:
    await snap("ride"+str(i))
    g.world.tracing=false
    g.world.lighting(g.sim,g.garage)
    await snap("off"+str(i))
    g.world.tracing=true
   if i==5 and n in [35,225,750,1300,1650]: await snap("orbit"+str(n))
  g.menu()
  g.demo=false
 for p in [g.sound.motor,g.sound.tires,g.sound.music,g.sound.ping,g.sound.wind]: p.stop()
 await create_timer(.2).timeout
 quit()






