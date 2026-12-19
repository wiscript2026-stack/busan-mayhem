extends RefCounted

const Coast = preload("res://game/coast.gd")
const Draw = preload("res://game/batches.gd")
const CURB := Color("#9e9d94")
const IRON := Color("#353a3e")
const METAL := Color("#63666a")
const RUBBER := Color("#29313a")
const STRIPE := Color("#edb248")

# Curb sections and tactile paving follow the actual waterfront road. Sample
# beyond the carriageway so intersecting roads keep a gap in the curb.
static func build(city, line: Curve3D, width: float) -> void:
	var b: Draw = city.b
	var mask: Image = city.coast.terrain.cover
	var length := line.get_baked_length()
	for i in ceili(length/2.):
		var a := line.sample_baked(i*2.)
		var c := line.sample_baked(minf(length,i*2.+2.))
		var mid := (a+c)*.5
		var span := c.distance_to(a)
		if span<.1: continue
		var f := (c-a)/span
		var side := f.cross(Vector3.UP).normalized()
		var axes := Basis(f,side.cross(f),side)
		for sign_z: int in [1,-1]:
			var out := side*sign_z
			var edge := mid+out*(width*.5+.07)
			edge.y=Coast.height(edge.x,edge.z)
			var test := edge+out*1.75
			if edge.y<-.12 or absf(edge.y-mid.y)>.19:continue
			var cell := Vector2i(roundi(test.x)+2800,roundi(test.z)+2150)
			if not Rect2i(Vector2i.ZERO,mask.get_size()).has_point(cell):continue
			if mask.get_pixelv(cell).r>.84:continue
			b.put(null,"trim",edge+Vector3.UP*.043,Vector3(span-.012,.188,.234),CURB,axes)
			b.put(null,"trim",edge-out*.203+Vector3.UP*.008,Vector3(span,.028,.214),METAL,axes)
			if i%9==3:
				var grate := edge-out*.265+Vector3.UP*.031
				b.put(null,"trim",grate,Vector3(.82,.017,.28),IRON,axes)
				for n in 9:
					b.put(null,"trim",grate+f*(n-4)*.085+Vector3.UP*.011,Vector3(.027,.015,.256),METAL,axes)
			if sign_z<0:
				var stripe := edge+out*1.21+Vector3.UP*.018
				b.put(null,"trim",stripe,Vector3(span-.018,.03,.29),Color("#cda64f"),axes)
				for row in [-1,0,1]:
					b.put(null,"trim",stripe+out*float(row)*.082+Vector3.UP*.013,Vector3(span-.045,.035,.039),STRIPE,axes)
			if i%4==1 and i%10!=1:
				var at := edge+out*.47
				var post=city.target("prop",at+Vector3.UP*.396,Vector3(.19,.82,.19),false)
				post.cost=10
				b.put(post.part,"wheel",at+Vector3.UP*.41,Vector3(.131,.81,.131),RUBBER)
				b.put(post.part,"wheel",at+Vector3.UP*.056,Vector3(.19,.113,.19),IRON)
				b.put(post.part,"wheel",at+Vector3.UP*.679,Vector3(.134,.113,.134),STRIPE)
		if i%24==18:
			var center := mid-side*(width*.256)+Vector3.UP*.017
			b.put(null,"wheel",center,Vector3(.71,.026,.71),IRON)
			b.put(null,"wheel",center+Vector3.UP*.013,Vector3(.636,.02,.636),METAL)
			for j in range(-4,5):
				b.put(null,"trim",center+side*j*.06+Vector3.UP*.024,Vector3(.51-absf(j)*.054,.006,.023),IRON,axes)

static func lantern(b: Draw, piece: Draw.Piece, root: Vector3, axes: Basis) -> void:
	var top := root+Vector3.UP*8.
	var steel := Color("#454f56")
	b.beam(piece,root,top,.15,steel,"wheel")
	b.put(piece,"wheel",root+Vector3.UP*.59,Vector3(.253,1.18,.253),IRON)
	for y in [.12,1.1,1.29]:
		b.put(piece,"wheel",root+Vector3.UP*y,Vector3(.26,.07,.26),CURB)
	b.beam(piece,top-Vector3.UP*1.04,top-axes.z*1.34,.085,steel,"wheel")
	b.beam(piece,top,top-axes.z*2.2,.112,steel,"wheel")
	b.put(piece,"solid",top-axes.z*2.12,Vector3(.51,.147,1.14),IRON,axes)
	b.put(piece,"lit",top-axes.z*2.12-Vector3.UP*.086,Vector3(.44,.063,1.),Color("#ffe4bb"),axes)
