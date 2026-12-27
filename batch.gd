extends RefCounted
var st=SurfaceTool.new()
var tris=0
func _init():
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
func tri(a,b,c,col):
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	tris+=1
var panel_grid=false
func q(a,b,c,d,col):
	if panel_grid:
		var u=ceili(maxf(a.distance_to(b),d.distance_to(c))/.21)
		var v=ceili(maxf(a.distance_to(d),b.distance_to(c))/.21)
		if u>1 or v>1:
			for i in u:
				var p=a.lerp(b,float(i)/u)
				var r=d.lerp(c,float(i)/u)
				var q1=a.lerp(b,float(i+1)/u)
				var s=d.lerp(c,float(i+1)/u)
				for j in v:
					var lo=float(j)/v
					var hi=float(j+1)/v
					tri(p.lerp(r,lo),q1.lerp(s,lo),q1.lerp(s,hi),col)
					tri(q1.lerp(s,hi),p.lerp(r,hi),p.lerp(r,lo),col)
			return
	tri(a,b,c,col)
	tri(c,d,a,col)
func box(t,p,dims,col,shade=true):
	var h=dims*.5
	var a=t*(p+Vector3(-h.x,-h.y,-h.z))
	var b=t*(p+Vector3(h.x,-h.y,-h.z))
	var c=t*(p+Vector3(h.x,-h.y,h.z))
	var d=t*(p+Vector3(-h.x,-h.y,h.z))
	var y=t.basis.y*dims.y
	q(a+y,b+y,c+y,d+y,col)
	var side=col*.72 if shade else col
	q(a,b,b+y,a+y,side)
	q(c,d,d+y,c+y,side)
	q(d,a,a+y,d+y,col*.57 if shade else col)
	q(b,c,c+y,b+y,col*.88 if shade else col)
	q(a,b,c,d,col*.38 if shade else col)
func beam(a,b,w,col):
	var y=(b-a).normalized()
	var x=y.cross(Vector3.FORWARD if absf(y.z)<.93 else Vector3.RIGHT).normalized()
	box(Transform3D(Basis(x,y,x.cross(y)),(a+b)*.5),Vector3.ZERO,Vector3(w,a.distance_to(b),w),col)
func build(parent,material=null):
	if not tris: return
	var inst=MeshInstance3D.new()
	inst.mesh=st.commit()
	if material==null:
		material=StandardMaterial3D.new()
		material.cull_mode=BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo=true
		material.vertex_color_is_srgb=true
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override=material
	parent.add_child(inst)
	return inst



