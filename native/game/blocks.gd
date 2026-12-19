extends Node3D

# Per-block render meshes share one height texture. Only damaged buildings write
# to the texture. ID 0 is scenery. Collision and scoring still belong to each lot.
const Target = preload("res://game/target.gd")
const Terrain = preload("res://game/terrain.gd")
var facade := ShaderMaterial.new()
var fittings := preload("res://game/fittings.gd").new()
var cuts := Image.create(256,128,false,Image.FORMAT_RGBAF)
var damage := preload("res://game/building_damage.gd").new()
var changed := {}
var cut_texture: ImageTexture
var dirty := false
var landmarks: Dictionary
var bytes := PackedByteArray()
var cursor := 0

func _read(path: String) -> void:
	var packed := FileAccess.get_file_as_bytes("res://map/"+path+".bin")
	bytes=packed.slice(4).decompress(packed.decode_u32(0),FileAccess.COMPRESSION_DEFLATE)
	cursor=0

func _take(length: int) -> PackedByteArray:
	cursor+=length
	return bytes.slice(cursor-length,cursor)

func setup(city,light) -> void:
	landmarks=JSON.parse_string(FileAccess.get_file_as_string("res://map/landmarks.json"))
	cuts.fill(Color(0.,0.,0.,0.))
	cut_texture=ImageTexture.create_from_image(cuts)
	facade.shader=preload("res://materials/facade.gdshader")
	facade.set_shader_parameter("concrete",preload("res://art/concrete_wall_007_diff.jpg"))
	facade.set_shader_parameter("grain",light.grain)
	facade.set_shader_parameter("cuts",cut_texture)
	facade.set_shader_parameter("impact_marks",damage.texture)
	city.b.shop_mat.set_shader_parameter("cuts",cut_texture)
	city.b.shop_mat.set_shader_parameter("impact_marks",damage.texture)
	light.lighting.append(facade)
	_read("blocks")
	var count := bytes.decode_u32(0)
	cursor=4
	for block in count:
		var n := bytes.decode_u32(cursor)
		var m := bytes.decode_u32(cursor+4)
		cursor+=8
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=_take(n*12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL]=_take(n*12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV]=_take(n*8).to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2]=_take(n*8).to_vector2_array()
		a[Mesh.ARRAY_INDEX]=_take(m*4).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		var node := MeshInstance3D.new()
		node.mesh=mesh
		node.material_override=facade
		add_child(node)
	_read("footprints")
	var profiles := Image.create(cuts.get_width(),cuts.get_height(),false,Image.FORMAT_RGBAF)
	while cursor<bytes.size():
		var x := bytes.decode_float(cursor)
		var z := bytes.decode_float(cursor+4)
		var base := bytes.decode_float(cursor+8)
		var h := bytes.decode_float(cursor+12)
		var skin := bytes.decode_float(cursor+16)
		var n := bytes.decode_u32(cursor+20)
		var levels := bytes.decode_u32(cursor+24)
		var key := bytes.decode_u32(cursor+28)
		var source := bytes.decode_u32(cursor+32)
		cursor+=36
		var poly := _take(n*8).to_vector2_array()
		var bound := Vector2.ZERO
		var ground := base
		for k in n:
			ground=minf(ground,Terrain.height(poly[k].x,poly[k].y))
			poly[k]-=Vector2(x,z)
			bound=bound.max(poly[k].abs())
		var o := Target.new()
		o.footprint=poly
		o.base_y=base
		o.foundation_depth=base-ground+.32
		o.kind="house"
		o.blocks=self
		o.map_id=city.houses.size()+1
		o.level_count=levels
		o.geo_id=key
		o.height_source=source%16
		o.known_floors=source<16
		o.skin=skin
		o.start=Vector3(x,base+h*.5,z)
		o.position=o.start
		o.full=h
		profiles.set_pixel(o.map_id%256,o.map_id>>8,Color(base,h,levels,skin))
		o.size=Vector3(2.*bound.x,h,2.*bound.y)
		o.cost=roundi(12.*h+bound.x*9.+bound.y*9.)
		o.collision_mask=0
		o.create_hull()
		add_child(o)
		city.houses.append(o)
		city.targets.append(o)
	bytes.clear()
	facade.set_shader_parameter("profiles",ImageTexture.create_from_image(profiles))
	add_child(fittings)
	fittings.setup(cut_texture,light)
	fittings.material.set_shader_parameter("impact_marks",damage.texture)

func stamp(o: Target) -> void:
	changed[o.map_id]=o
	var id := o.map_id
	var entry := cuts.get_pixel(id%256,id>>8)
	entry.r=o.base_y+o.size.y
	entry.g=o.size.y/o.full if o.live else -1.
	cuts.set_pixel(id%256,id>>8,entry)
	dirty=true

func flush() -> void:
	damage.flush()
	if dirty:
		cut_texture.update(cuts)
		dirty=false

func restore() -> void:
	for o in changed.values():o.restore()
	changed.clear()
	damage.clear()
	cuts.fill(Color(0.,0.,0.,0.))
	dirty=true
	flush()
