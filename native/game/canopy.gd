extends RefCounted

# Each crown is built out of intersecting, tilted leaf clusters. The generated
# cutout is cached once for all the trees and keeps both sides of a branch visible.
static func leaves(rng: RandomNumberGenerator) -> ImageTexture:
	var img := Image.create(256,256,false,Image.FORMAT_L8)
	img.fill(Color.BLACK)
	for branch in 29:
		var a := branch*2.4
		var v := Vector2(cos(a),sin(a))
		var r := rng.randf_range(58.,111.)
		for j in int(r):
			var p := Vector2(128,128)+v*j
			img.set_pixel(int(p.x),int(p.y),Color(.22,.22,.22))
		for j in 14:
			var angle := rng.randf_range(-1.6,1.6)+a
			var shade := rng.randf_range(.38,1.)
			var axis := Vector2.from_angle(angle)
			var p := Vector2(128,128)+v*rng.randf_range(.32,1.)*r+axis*rng.randf_range(4,11)
			var extent := rng.randf_range(5.,11.)
			for k in range(-11,12):
				if absf(k)>extent:continue
				var w := ceilf((1.-absf(k)/extent)*5.7)
				for t in range(-int(w),int(w)+1):
					var leaf := p+axis*k+axis.orthogonal()*t
					img.set_pixel(clampi(int(leaf.x),0,255),clampi(int(leaf.y),0,255),Color(shade,shade,shade))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func create(material: ShaderMaterial) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed=5283721
	material.set_shader_parameter("leaf",leaves(rng))
	var data := SurfaceTool.new()
	data.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 36:
		var turn := k*2.39996
		var u := rng.randf_range(-.87,1.)
		var v := sqrt(1.-u*u)
		var face := Vector3(v*cos(turn),u,v*sin(turn))
		var middle := face*rng.randf_range(.17,.43)
		var normal := face.rotated(Vector3.UP,rng.randf_range(-.56,.56))
		var side := normal.cross(Vector3.UP).normalized()
		var tilt := side.cross(normal)
		var span := rng.randf_range(.29,.59)
		for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
			data.set_normal(normal)
			data.set_uv(uv)
			data.add_vertex(middle+span*(side*(uv.x-.5)+tilt*(uv.y-.5)))
	return data.commit()
