extends SceneTree
const Drive=preload("res://drive.gd")
var r=preload("res://course.gd").new(4)
func _initialize():
 for model in [1,3]:
  for v in [35.,37.,39.,41.,43.]:
   var g=Drive.new(r,model,0,1)
   var c=g.player
   var a=g.chassis
   c.d=230.
   c.v=v
   a.gear=3
   var samples=""
   var steer=0.
   for i in 500:
    if i%5==0:
     steer=1. if i<25 else (-1. if a.beta>.28 and a.counter_time<.34 else 0.)
    g.tick(1./60,Vector3(steer,1.,float(i>=11 and i<19)))
    if i%30==29: samples+=" %.1f/%d/%d"%[c.x,rad_to_deg(a.beta),a.speed]
    if c.hit>0. or c.d>510.: break
   print(model," ",v," metres %.1f drift %.1f "%[c.d-230.,a.slide_best],samples)
 quit()








