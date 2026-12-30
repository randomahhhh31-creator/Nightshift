extends Node3D
# An aircraft on show, with the weapons it would carry. Uses the same skin as in flight, on a jet
# that never enters the physics world.
const Jet=preload("res://flight/jet.gd")
var j
func show_frame(_g,id,kit):
	if j: j.free()
	j=Jet.new()
	j.fit(id)
	j.stores.fit(j.frame,j.hull,kit)
	j.enabled=false
	j.freeze=true
	j.spool=0.
	j.collision_layer=0
	j.collision_mask=0
	j.skin=preload("res://flight/skin.gd").new()
	j.add_child(j.skin)
	j.skin.dress(j)
	# Doors open, so the weapons inside can be seen.
	j.stores.bay=1.
	add_child(j)
