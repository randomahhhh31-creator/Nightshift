extends SceneTree
var g
func _initialize(): call_deferred("go")
func snap(tag):
 g.world.update(g.cam)
 g.ui.queue_redraw()
 for i in 3: await RenderingServer.frame_post_draw
 var img=root.get_texture().get_image()
 img.resize(800,450)
 img.save_jpg("res://."+tag+".jpg",.94)
func go():
 g=load("res://main.tscn").instantiate()
 root.add_child(g)
 if "--eventide" in OS.get_cmdline_user_args():
  g.choice=0
  g.switch_track(5)
 await create_timer(.45).timeout
 await snap("menu")
 g.demo=true
 seed(42)
 g.rivals=12
 g.telemetry=false
 g.sound.banner=0.
 g.start()
 await snap("grid")
 g.mode="race"
 var video="--video" in OS.get_cmdline_user_args()

 for i in 5000:
  g.sim.tick(1./60,preload("res://bench.gd").test_input(g.sim))
  if i%2==0: g.position_cars(2./60)
  if video and i%2==0:
   g.world.update(g.cam)
   g.ui.queue_redraw()
   await RenderingServer.frame_post_draw
   if i==460:
    var pic=root.get_texture().get_image()
    pic.save_jpg("res://Eventide.jpg",.96)
   if i>=1080: break
  if not video and i in [300,600,1200,1920,2700]: await snap(str(i))
  if g.sim.player.place: break
 print("time ",g.sim.player.finish)
 g.mode="finish"
 await snap("finish")
 for p in [g.sound.music,g.sound.motor,g.sound.tires,g.sound.ping,g.sound.wind]: p.stop()
 await create_timer(.16).timeout
 quit()














