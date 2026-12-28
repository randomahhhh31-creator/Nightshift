extends "res://tests/p2p_rooms.gd"
# Mixed builds. Online, both sides must say why. On a LAN nobody may enter with the old format.
class Old extends "res://p2p/room.gd": # What 1.9.0 uses
	func make_signal(): return Wire.new()
class OldSession extends Session:
	func create_room(): return Old.new()
func game(session,i):
	var box=SubViewport.new()
	box.own_world_3d=true
	root.add_child(box)
	var g=preload("res://main.tscn").instantiate()
	g.net=session
	box.add_child(g)
	g.pilots.nick="Pilot"+str(i)
	games.append(g)
	return g
func run():
	Peer.allow_loopback=true
	var ok=true
	for old_guest in [true,false]:
		var host=game(Session.new() if old_guest else OldSession.new(),1)
		var guest=game(OldSession.new() if old_guest else Session.new(),2)
		host.net.open(host,true,true)
		guest.net.open(guest,false,true,host.net.code)
		var said=await until(func(): return "build" in str(guest.net.room.error).to_lower() or "build" in str(guest.net.status).to_lower() or "version" in str(guest.net.room.error).to_lower(),900)
		print("PASS " if said and not guest.net.joined and host.net.slots.is_empty() else "FAIL ","old guest" if old_guest else "old host"," / '",guest.net.room.error if guest.net.room else "","' / '",guest.net.status,"'")
		ok=ok and said and not guest.net.joined and host.net.slots.is_empty()
		guest.net.close()
		host.net.close()
	var host=game(Session.new(),1)
	host.net.open(host,true,false)
	var peer=ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1",27467)
	var told=""
	var cut=false
	for i in 240:
		await physics_frame
		peer.poll()
		if peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED: cut=true
		if peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: continue
		peer.set_target_peer(1)
		if i%6==0: peer.put_packet(host.net.ticket+PackedFloat32Array([5,i,0,0,-1,0,0,0,1,0,0,0,0,0]).to_byte_array())
		while peer.get_available_packet_count():
			var v=peer.get_packet().to_float32_array()
			if v and v[0]==33: told=host.pilots.decode_text(v.slice(1),120) if host.pilots.has_method("decode_text") else "text"
	print("PASS " if told and cut and host.net.slots.is_empty() else "FAIL ","1.9.0 LAN guest told '",told,"' cut ",cut)
	ok=ok and told!="" and cut and host.net.slots.is_empty()
	for g in games:
		for p in g.audio.get_children(): p.stop()
	await create_timer(.2).timeout
	quit(0 if ok else 1)
