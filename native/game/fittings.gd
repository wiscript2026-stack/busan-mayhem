extends Node3D

# Baked per-block transforms, shared geometry and one draw per visible tile.
# See tools/map/details.py for the three detail bands and MultiMesh layout.
const RANGE = [[0.,0.,980.], [168.,390.,2050.], [255.,580.,2900.]]
var groups: Array[Node3D] = []
var totals := PackedInt32Array([0,0,0])
var material := ShaderMaterial.new()

func setup(cuts: ImageTexture, sky) -> void:
	material.shader=preload("res://materials/fittings.gdshader")
	material.set_shader_parameter("cuts",cuts)
	sky.lighting.append(material)
	var cube := BoxMesh.new()
	for tier in 3:
		var group := Node3D.new()
		add_child(group)
		groups.append(group)
	var packed := FileAccess.get_file_as_bytes("res://map/fittings.bin")
	var data := packed.slice(4).decompress(packed.decode_u32(0),FileAccess.COMPRESSION_DEFLATE)
	var cursor := 4
	for tile in data.decode_u32(0):
		var tier := data.decode_u32(cursor)
		var count := data.decode_u32(cursor+4)
		cursor+=8
		var mm := MultiMesh.new()
		mm.mesh=cube
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.instance_count=count
		mm.buffer=data.slice(cursor,cursor+64*count).to_float32_array()
		cursor+=64*count
		totals[tier]+=count
		var node := MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=material
		groups[tier].add_child(node)
	assert(cursor==data.size())
	print("Architectural details | facade, roof, skyline ",totals)
	sky.quality_changed.connect(set_quality)

func set_quality(which: int) -> void:
	for tier in groups.size():
		var distance: float=RANGE[which][tier]
		groups[tier].visible=distance>0.
		for node: MultiMeshInstance3D in groups[tier].get_children():
			node.visibility_range_end=distance
			node.visibility_range_end_margin=distance*.095
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if which==2 or (which==1 and tier==0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
