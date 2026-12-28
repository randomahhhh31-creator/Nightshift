extends SceneTree
class Capture extends "res://network/room_relay.gd":
	var sealed
	func write(_kind,body): sealed=body.slice(outbox.size())
func _initialize(): call_deferred("run")
func run():
	var key=Crypto.new().generate_random_bytes(12).hex_encode()
	var sender=Capture.new()
	var receiver=Capture.new()
	var other=Capture.new()
	sender.configure(key,true)
	receiver.configure(key,false)
	other.configure(key+"0",false)
	sender.online=true
	assert(not sender.send(22,[127,0,0,1,9000]))
	assert(not sender.send(23,[1],false,true))
	assert(sender.send(20,[123]))
	other.receive(sender.sealed)
	assert(other.packets.is_empty())
	var changed=sender.sealed.duplicate()
	changed[17]^=1
	receiver.receive(changed)
	receiver.receive(changed.slice(0,15))
	receiver.receive(changed+changed+changed)
	var huge=PackedByteArray()
	huge.resize(4096)
	receiver.receive(huge)
	assert(receiver.packets.is_empty())
	receiver.receive(sender.sealed)
	receiver.receive(sender.sealed)
	assert(receiver.packets.size()==1)
	sender.send(20,[NAN])
	receiver.receive(sender.sealed)
	assert(receiver.packets.size()==1)
	sender.direct_allowed=true
	sender.send(22,[127,0,0,1,9999])
	receiver.receive(sender.sealed)
	assert(receiver.packets.size()==1 and not receiver.direct.started)
	for i in 200:
		sender.send(20,[i])
		receiver.receive(sender.sealed)
	assert(receiver.packets.size()<=128 and receiver.rejected>0)
	var limit=sender.Guard.new()
	assert(limit.allow(2,2,2,0) and not limit.allow(2,2,1,499) and limit.allow(2,2,1,500))
	assert(sender.Guard.local_ip("192.168.1.2") and not sender.Guard.local_ip("8.8.8.8"))
	var direct=sender.direct
	direct.start(true)
	direct.candidate([127,0,0,1,1234.5])
	direct.candidate([10,0,0,1,1234])
	assert(direct.remote=="")
	direct.candidate([127,0,0,1,1234])
	assert(direct.port==1234)
	for i in range(1,90):
		if i==5: continue
		if i==10: direct.accept(11,7)
		direct.accept(i,7)
	assert(direct.missing==1 and direct.duplicates==1 and direct.reordered==1)
	direct.close()
	print("PASS auth, mutation, lengths, replay, finite floats, privacy, budgets, address policy, UDP reorder and gap")
	var host=preload("res://main.tscn").instantiate()
	root.add_child(host)
	host.net.open(host,true,false)
	for expired in [false,true]:
		var peer=ENetMultiplayerPeer.new()
		if expired: host.net.expires=Time.get_ticks_msec()-1
		assert(peer.create_client("127.0.0.1",27467)==OK)
		var prefix=host.net.ticket.duplicate()
		if not expired: prefix[0]^=1
		for i in 55:
			await physics_frame
			peer.poll()
			if peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED:
				peer.set_target_peer(1)
				peer.put_packet(prefix+PackedFloat32Array([5,i,0,0,-1,0,0,0,1,0,0,0,0,0,1]).to_byte_array())
			elif peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED: break
		assert(not host.net.joined and host.net.slots.is_empty() and peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED)
		peer.close()
	print("PASS LAN wrong ticket and expired admission")
	quit(0)
