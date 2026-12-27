extends SceneTree
func _initialize(): call_deferred("run")
func run():
 var g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await process_frame
 g.demo=true
 g.choice=1
 g.switch_track(4)
 g.rivals=0
 g.start()
 g.mode="race"
 g.sound.banner=0.
 var c=g.sim.player
 var a=g.sim.chassis
 c.d=230.
 c.v=41.
 a.gear=3
 g.sim.clock=6.
 g.position_cars(0.)
 var steer=0.
 for i in 500:
  if i%5==0: steer=1. if i<25 else (-1. if a.beta>.28 and a.counter_time<.34 else 0.)
  g.sim.tick(1./60,Vector3(steer,1.,float(i>=11 and i<19)))
  if i%2==0:
   g.position_cars(1./30)
   g.world.update(g.cam)
   g.ui.queue_redraw()
   await RenderingServer.frame_post_draw
   if i==250:
    var pic=root.get_texture().get_image()
    pic.resize(800,450)
    pic.save_jpg("res://.slide.jpg",.95)
  if c.hit>0. or c.d>510.: break
 print("Drift ",a.slide_best," hit ",c.hit)
 for p in [g.sound.music,g.sound.motor,g.sound.ping,g.sound.wind,g.sound.tires]: p.stop()
 await create_timer(.15).timeout
 quit()


