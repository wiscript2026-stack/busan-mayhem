extends RefCounted

# One reusable mesh per vehicle class. Local +X is the front of the car.
# The UV material index leaves the instance colour free for the body paint.
enum {PAINT, GLASS, RUBBER, TRIM, CHROME, WHITE, HEAD, TAIL, AMBER}
var st := SurfaceTool.new()

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, finish: int) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var flip := normal.dot(outward)<0.
	st.set_normal(-normal if flip else normal)
	st.set_uv(Vector2(finish,0.))
	var verts := [a,d,c,a,c,b] if flip else [a,b,c,a,c,d]
	for v: Vector3 in verts: st.add_vertex(v)

func _ring(y: float, tail: float, nose: float, half: float, bevel: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(tail,y,-half+bevel),Vector3(tail+bevel,y,-half),
		Vector3(nose-bevel,y,-half),Vector3(nose,y,-half+bevel),
		Vector3(nose,y,half-bevel),Vector3(nose-bevel,y,half),
		Vector3(tail+bevel,y,half),Vector3(tail,y,half-bevel)])

func _loft(layers: Array, finishes: Array) -> void:
	for i in layers.size()-1:
		var lo: PackedVector3Array=layers[i]
		var hi: PackedVector3Array=layers[i+1]
		for j in 8:
			var k := (j+1)%8
			var edge := lo[k]-lo[j]
			var normal := Vector3(edge.z,0,-edge.x)
			var fill: int=finishes[i]
			if fill==GLASS and j%2==0: fill=PAINT
			_quad(lo[j],lo[k],hi[k],hi[j],normal,fill)
	for end in [0,-1]:
		var p: PackedVector3Array=layers[end]
		var up := Vector3.DOWN if end==0 else Vector3.UP
		_quad(p[0],p[1],p[6],p[7],up,PAINT)
		_quad(p[1],p[2],p[5],p[6],up,PAINT)
		_quad(p[2],p[3],p[4],p[5],up,PAINT)

func _panel(at: Vector3, w: float, h: float, n: Vector3, finish: int) -> void:
	var x := n.cross(Vector3.UP)*w*.5
	var y := Vector3.UP*h*.5
	_quad(at-x-y,at+x-y,at+x+y,at-x+y,n,finish)

func _wheel(x: float, side: float, r: float) -> void:
	var mid := Vector3(x,r,.989*side)
	var n := Vector3.BACK*side
	for i in 12:
		var a := TAU*i/12.
		var b := TAU*(i+1)/12.
		var u := Vector3(cos(a),sin(a),0)*r
		var v := Vector3(cos(b),sin(b),0)*r
		_quad(mid+u,mid+v,mid+v-n*.205,mid+u-n*.205,u+v,RUBBER)
		_quad(mid+u,mid+v,mid+v*.63,mid+u*.63,n,RUBBER)
		_quad(mid+u*.63,mid+v*.63,mid+v*.52,mid+u*.52,n,CHROME)
		_quad(mid+u*.52,mid+v*.52,mid+v*.03,mid+u*.03,n,TRIM if i%2 else CHROME)

func create(bus: bool) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var l := 4.2 if bus else 2.165
	if bus:
		_loft([_ring(.24,-l+.09,l-.09,.84,.13),_ring(.52,-l,l,.94,.14),
			_ring(1.13,-l,l,.953,.14),_ring(1.31,-l,l,.953,.14),
			_ring(2.61,-l,l-.08,.95,.14),_ring(2.89,-l+.15,l-.22,.88,.21)],
			[TRIM,PAINT,WHITE,GLASS,PAINT])
	else:
		_loft([_ring(.21,-1.96,1.94,.79,.18),_ring(.34,-2.13,2.14,.904,.145),
			_ring(.51,-l,l,.94,.16),_ring(.82,-l,l,.95,.21),
			_ring(.98,-2.04,1.98,.887,.213),_ring(1.025,-1.72,1.29,.864,.117),
			_ring(1.49,-1.04,.62,.714,.095),_ring(1.568,-.97,.57,.668,.138)],
			[TRIM,PAINT,PAINT,PAINT,PAINT,GLASS,PAINT])
	for s: float in [-1.,1.]:
		var n := Vector3.BACK*s
		_wheel(l*.624,s,.43 if bus else .347)
		_wheel(-l*.624,s,.43 if bus else .347)
		_panel(Vector3(l+.007,.714,s*.57),.366,.148,Vector3.RIGHT,HEAD)
		_panel(Vector3(-l-.008,.75,s*.568),.385,.139,Vector3.LEFT,TAIL)
		_panel(Vector3(-l-.009,.645,s*.704),.112,.15,Vector3.LEFT,TAIL)
		_panel(Vector3(-l-.01,.75,s*.368),.068,.138,Vector3.LEFT,AMBER)
		if bus:
			for j in range(-3,4):
				_panel(Vector3(j*1.03,1.954,.957*s),.058,1.31,n,TRIM)
			_panel(Vector3(0,.81,s*.96),4.,.117,n,WHITE)
		else:
			_quad(Vector3(-.243,1.02,.873*s),Vector3(-.132,1.02,.873*s),Vector3(-.138,1.495,.724*s),Vector3(-.238,1.495,.724*s),n,TRIM)
			for door in [-1.07,.12]: _panel(Vector3(door,.822,s*.958),.211,.037,n,CHROME)
			_panel(Vector3(.0,.445,.944*s),1.93,.071,n,TRIM)
	_panel(Vector3(l+.008,.583,0),.765,.275,Vector3.RIGHT,TRIM)
	_panel(Vector3(-l-.008,.541,0),.45,.139,Vector3.LEFT,WHITE)
	_panel(Vector3(l+.011,.553,0),.45,.114,Vector3.RIGHT,WHITE)
	_panel(Vector3(-l-.01,.737,0),.18,.059,Vector3.LEFT,CHROME)
	_panel(Vector3(-l-.012,.543,0),.333,.067,Vector3.LEFT,TRIM)
	st.index()
	return st.commit()
