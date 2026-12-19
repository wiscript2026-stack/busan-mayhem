extends Node3D

# A single draw list per material. Each breakable part keeps handles only to
# the instances it owns, so Jolt can take over a floor without rebuilding the city.
class Piece:
	var batches: Array[MultiMesh] = []
	var indices := PackedInt32Array()
	var originals: Array[Transform3D] = []

	func move(xform: Transform3D) -> void:
		for i in indices.size():
			batches[i].set_instance_transform(indices[i],xform*originals[i])

	func hide() -> void:
		var gone := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.0001),Vector3(0,-150,0))
		for i in indices.size():
			batches[i].set_instance_transform(indices[i],gone)

class DrawList:
	var mm := MultiMesh.new()
	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var shop_ids := PackedInt32Array()

var lists: Dictionary = {}
var light_material := ShaderMaterial.new()
var tree_mesh: Mesh
var tree_mat: Material
var shop_mat := ShaderMaterial.new()
var trim_mat := StandardMaterial3D.new()
var sign_mat := ShaderMaterial.new()
var unit_box := BoxMesh.new()
var coast

func surface(tint: bool = true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = tint
	mat.roughness = .74
	mat.metallic_specular = .34
	return mat

func pbr(asset: String, metres: float) -> StandardMaterial3D:
	var m := surface()
	m.albedo_texture = load("res://art/"+asset+"_diff.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://art/"+asset+"_nor_gl.jpg")
	m.normal_scale = .64
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func register(key: String, geo: Mesh, mat: Material, shadow := true) -> void:
	var dl := DrawList.new()
	dl.mm.transform_format = MultiMesh.TRANSFORM_3D
	dl.mm.use_colors = true
	dl.mm.mesh = geo
	var node := MultiMeshInstance3D.new()
	node.name = key
	node.material_override = mat
	node.multimesh = dl.mm
	if not shadow: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if key.begins_with("foliage_"):
		node.visibility_range_end=940.
		node.visibility_range_end_margin=82.
	elif key.begins_with("street_"):
		node.visibility_range_end=288.
		node.visibility_range_end_margin=24.
	add_child(node)
	lists[key] = dl

func setup(sky) -> void:
	coast = sky
	var cube := BoxMesh.new()
	var matte := surface()
	var car := surface()
	car.metallic = .47
	car.roughness = .23
	var cone := CylinderMesh.new()
	cone.radial_segments = 40
	cone.rings = 3
	cone.cap_bottom=false
	cone.top_radius = .02
	cone.bottom_radius = .5
	cone.height = 1
	var wheel := CylinderMesh.new()
	wheel.radial_segments = 10
	wheel.rings = 1
	wheel.height = 1
	var tree := ShaderMaterial.new()
	tree.shader = preload("res://materials/leaves.gdshader")
	tree_mat=tree
	tree_mesh=preload("res://game/canopy.gd").create(tree)
	light_material.shader = preload("res://materials/lights.gdshader")
	sky.lighting.append(light_material)
	shop_mat.shader=preload("res://materials/shop.gdshader")
	sky.lighting.append(shop_mat)
	sign_mat.shader=light_material.shader
	sign_mat.set_shader_parameter("power",.12)
	sky.lighting.append(sign_mat)
	trim_mat=surface()
	trim_mat.roughness=.5
	register("solid",cube,matte)
	register("traffic",cube,car)
	var vehicle := ShaderMaterial.new()
	vehicle.shader=preload("res://materials/vehicle.gdshader")
	sky.lighting.append(vehicle)
	register("sedan",preload("res://game/vehicles.gd").new().create(false),vehicle)
	register("bus",preload("res://game/vehicles.gd").new().create(true),vehicle)
	var paint := ShaderMaterial.new()
	paint.shader=preload("res://materials/paint.gdshader")
	paint.set_shader_parameter("tarmac",preload("res://art/asphalt_02_diff.jpg"))
	register("paint",cube,paint,false)
	register("lit",cube,light_material,false)
	var canopy := ShaderMaterial.new()
	canopy.shader=preload("res://materials/parasol.gdshader")
	register("cone",cone,canopy)
	register("wheel",wheel,matte)
	register("road",cube,pbr("asphalt_02",7.0),false)
	register("cement",cube,pbr("concrete_wall_007",6.0))

func put(piece: Piece, kind: String, pos: Vector3, size: Vector3, tint: Color, rot := Basis.IDENTITY, shop_id := 0) -> void:
	if kind=="shop" or kind=="trim" or kind=="sign":
		var tag := "street_%s_%d_%d"%[kind,floori(pos.x/125.),floori(pos.z/125.)]
		if not lists.has(tag):
			var mat: Material=shop_mat if kind=="shop" else (trim_mat if kind=="trim" else sign_mat)
			register(tag,unit_box,mat,kind!="sign")
		kind=tag
	if kind=="tree":
		kind="foliage_%d_%d"%[floori(pos.x/310.),floori(pos.z/310.)]
		if not lists.has(kind):register(kind,tree_mesh,tree_mat)
	var dl: DrawList = lists[kind]
	if shop_id:dl.shop_ids.append(shop_id)
	var trans := Transform3D(rot * Basis.from_scale(size),pos)
	if piece:
		piece.batches.append(dl.mm)
		piece.indices.append(dl.transforms.size())
		piece.originals.append(trans)
	dl.transforms.append(trans)
	dl.colors.push_back(tint.srgb_to_linear())

func box(piece: Piece, x: float,y: float,z: float,w: float,h: float,d: float, tint: Color, kind := "solid", rot := Basis.IDENTITY) -> void:
	put(piece,kind,Vector3(x,y,z),Vector3(w,h,d),tint,rot)

func beam(piece: Piece, a: Vector3,b: Vector3, width: float, tint: Color, kind := "solid") -> void:
	var basis := Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	put(piece,kind,(a+b)*.5,Vector3(width,a.distance_to(b),width),tint,basis)

func finish() -> void:
	for key in lists:
		var dl: DrawList = lists[key]
		dl.mm.use_custom_data=not dl.shop_ids.is_empty()
		dl.mm.instance_count = dl.transforms.size()
		for i in dl.transforms.size():
			dl.mm.set_instance_transform(i,dl.transforms[i])
			dl.mm.set_instance_color(i,dl.colors[i])
			if dl.mm.use_custom_data:dl.mm.set_instance_custom_data(i,Color(dl.shop_ids[i],0.,0.))
		dl.transforms.clear()
		dl.shop_ids.clear()
		dl.colors.clear()
