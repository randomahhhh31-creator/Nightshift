extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var a=preload("res://room_relay.gd").new()
	var b=preload("res://room_relay.gd").new()
	var code=Crypto.new().generate_random_bytes(12).hex_encode()
	a.start(code,true)
	b.start(code,false)
	var t=0
	var times=[]
	var until=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<until and times.size()<6:
		await process_frame
		a.poll(.01)
		b.poll(.01)
		if not a.online or not b.online: continue
		if t==0:
			assert(not a.send(7,[0.],true))
			t=Time.get_ticks_msec()
			a.send(20,[times.size()])
		while b.packets: b.send(21,b.packets.pop_front()[1])
		if a.packets:
			a.packets.clear()
			times.append(Time.get_ticks_msec()-t)
			t=0
	print("WSS-only ms ",times," refused snapshots ",a.dropped)
	a.close()
	b.close()
	quit(0 if times.size()==6 else 1)
