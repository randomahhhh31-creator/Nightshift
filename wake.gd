extends MeshInstance3D
# A single wake follows the car supplying the strongest drag reduction.
var ribbon=ImmediateMesh.new()
var air=ShaderMaterial.new()
var source
var strength=0.
var flow=0.
func _ready():
	mesh=ribbon
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.shader=preload("res://wake.gdshader")
	material_override=air
func reset():
	ribbon.clear_surfaces()
	source=null
	strength=0.
func update_wake(sim,dt,eye):
	var p=sim.player
	var best=0.
	var lead=null
	for other in sim.cars:
		if other==p or other.place: continue
		var weight=sim.wake_strength(p,other)
		if weight>best:
			best=weight
			lead=other
	if lead and (lead==source or not source or best>sim.wake_strength(p,source)+.08): source=lead
	strength=move_toward(strength,p.tow if lead else 0.,dt*5.)
	ribbon.clear_surfaces()
	if strength<.025 or not source or source.place or p.place: return
	var gap=fposmod(source.d-p.d,sim.road.LENGTH)
	if gap>49. or gap<3.: return
	var span=gap+.9
	var count=clampi(ceili(span*1.15),18,56)
	for side in [-1.,1.]:
		ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in count+1:
			var u=float(j)/count
			var frame=sim.road.frame(source.d-1.85-span*u,lerpf(source.x,p.x,smoothstep(.32,1.,u)))
			var pos=frame*Vector3(side*(.83+.86*smoothstep(.0,1.,u)),.64+.19*sin(PI*u),0.)
			var axis=frame.basis.z.cross(eye-pos).normalized()
			var width=clampf(.004*eye.distance_to(pos),.043,.115)
			var fade=smoothstep(.0,.1,u)*(1.-smoothstep(.72,1.,u))
			for edge in [-1.,1.]:
				ribbon.surface_set_color(Color(1.,1.,1.,fade*strength))
				ribbon.surface_set_uv(Vector2(edge,u))
				ribbon.surface_add_vertex(pos+axis*width*edge)
		ribbon.surface_end()
