extends "res://network/p2p_session.gd"
# Stands in for a room, so that comms.gd can test joining without the public signaling server.
var asked
func open(_game,_host,_net,address=""): asked.append(address)
