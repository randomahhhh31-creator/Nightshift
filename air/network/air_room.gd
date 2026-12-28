extends "res://p2p/room.gd"
# The shared room with an Air build check. 1.9.0 sends no build number, so either side of a mixed
# pair gets the room's own "Different game versions" message before any flight data is sent.
# p2p/ itself stays identical to Racing's copy.
const BUILD=21
func tell(key,item):
	item.b=BUILD
	super.tell(key,item)
func offered(id,m,now):
	if m.get("b")!=float(BUILD):
		if id>=2 and id<=16777215 and m.get("s") is String and not retired_sids.has(m.s) and admission.allow(4,14): refuse(id,m.s,"version")
		return
	super.offered(id,m,now)
func signaled(m,now):
	if not host and m.get("g")==float(me) and not m.get("no") is String and m.get("d") is String and m.get("b")!=float(BUILD):
		error="Different game versions. Both players need the same build."
		return
	super.signaled(m,now)
