extends SceneTree
const Relay=preload("res://network/room_relay.gd")
func _initialize(): call_deferred("run")
func run():
	var a=Relay.new()
	var b=Relay.new()
	var code=Crypto.new().generate_random_bytes(12).hex_encode()
	a.direct_allowed=true
	b.direct_allowed=true
	a.configure(code,true)
	b.configure(code,false)
	a.direct.start(true)
	b.direct.start(true)
	a.direct.candidate(b.direct.local)
	b.direct.candidate(a.direct.local)
	a.online=true
	b.online=true
	a.direct.next_offer=99.
	a.direct.ready=true
	b.direct.ready=true
	b.send(5,[42.,3.],true)
	for i in 15:
		await physics_frame
		a.direct.poll(.016,a)
		if a.packets: break
	if not a.packets or a.packets[0][1][0]!=42.:
		print("DIRECT FAILED")
		quit(1)
		return
	print("Authenticated direct UDP loopback passed")
	a.direct.close()
	b.direct.close()
	var host=preload("res://main.tscn").instantiate()
	root.add_child(host)
	host.net.open(host,true,false)
	var peers=[]
	for i in 11:
		var client=ENetMultiplayerPeer.new()
		client.create_client("127.0.0.1",27467)
		peers.append(client)
	var seats={}
	for i in 180:
		await physics_frame
		for peer in peers:
			peer.poll()
			if peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: continue
			peer.set_target_peer(1)
			if i%3==0:
				peer.put_packet(host.net.ticket+PackedFloat32Array([5,i,0,0,-1,0,0,0,1,0,0,0,0,0,1]).to_byte_array())
			while peer.get_available_packet_count():
				var data=peer.get_packet().to_float32_array()
				if data.size()>6 and data[0]==7 and data[5]==12: seats[int(data[4])]=true
		if seats.size()==11: break
	print("CLIENT SEATS ",seats.size()," HOST AIRCRAFT ",host.actors.size())
	for peer in peers: peer.close()
	quit(0 if seats.size()==11 and host.actors.size()==12 else 1)
