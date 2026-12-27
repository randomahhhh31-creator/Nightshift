extends SceneTree
class Pipe:
	var data
	func send(_op,values,_fast): data=values
func _initialize(): call_deferred("run")
func run():
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	var link=game.link
	link.bots=1
	link.enter_room()
	link.begin(1)
	game.mode="race"
	var sim=game.sim
	var p=sim.player
	var host=game.Drive.new(game.road,0,2,1)
	host.duel(0,false)
	link.set_process(false)
	link.relay=Pipe.new()
	var queue=[]
	var largest_jump=0.
	var largest_step=0.
	var prior=p.d
	var controls=Vector3(0,1,0)
	var count=0
	var stalled=0
	var corrections=0.
	for frame in 330:
		host.remote_input=controls if frame>=4 else Vector3.ZERO
		host.tick(1./60.,controls)
		if frame%3==0 and frame%39!=0 and (frame<159 or frame>=201):
			link.ack=maxi(0,frame-18)
			link.send_state(host,false)
			queue.append([frame+4,link.relay.data])
		while queue.size() and queue[0][0]<=frame:
			var before=Vector2(p.x,p.d)
			var packet=queue.pop_front()[1]
			link.handle(7,packet)
			count+=1
			largest_jump=maxf(largest_jump,before.distance_to(Vector2(p.x,p.d)))
			if frame%2==0: link.handle(7,packet)
		link.motion.tick(sim,controls)
		if frame>165 and frame<201 and p.d<=prior: stalled+=1
		corrections=maxf(corrections,link.motion.correction)
		largest_step=maxf(largest_step,absf(p.d-prior))
		prior=p.d
	print("JITTER packets=",count," max packet jump=",largest_jump," max step=",largest_step," speed=",p.v)
	print("133 ms RTT / 700 ms outage: stalled ticks ",stalled," peak correction ",corrections)
	if stalled or count<80 or largest_jump>.001 or largest_step>1.5 or p.v<12.:
		quit(1)
		return
	var authoritative_damage=p.damage_version
	for id in [2,0]:
		var other=sim.cars[id]
		for c in sim.cars:
			c.d=-100.-10.*c.id
			c.lateral=0.
			c.x=0.
			c.v=0.
			c.twist=0.
			if c.motor: c.motor.yaw=0.
		p.d=0.
		p.v=38.
		other.d=4.35
		link.motion.reset(sim)
		link.motion.tick(sim,Vector3.ZERO)
		var gap=other.d-p.d
		print("CONTACT id=",id," gap=",gap," target speed=",other.v)
		if gap<3.79 or other.v<1. or p.damage_version!=authoritative_damage:
			quit(1)
			return
	link.relay=null
	link.shutdown()
	for player in game.sound.get_children(): player.stop()
	await create_timer(.2).timeout
	print("MOTION PASS")
	quit()
