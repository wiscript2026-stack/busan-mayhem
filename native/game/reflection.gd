extends SubViewport

# Mirror only the skyline and bridge into a small, independent viewport. The
# meshes, bridge instance buffers and damage texture are shared with gameplay.
# No collision objects, cascaded shadows, feedback from the sea, or extra AI.
var mirror := Camera3D.new()
var shell := ShaderMaterial.new()
var steel := ShaderMaterial.new()
var lamps := ShaderMaterial.new()
var ocean: ShaderMaterial
var active := false
var elapsed := 0.
var changed := true
var period := 0.
var level := 0
const SEA := preload("res://game/coast.gd").SEA

func setup(city, coast) -> void:
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	own_world_3d=true
	transparent_bg=true
	positional_shadow_atlas_size=0
	size=Vector2i(512,288)
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color.BLACK
	mirror.environment=env
	mirror.near=.3
	mirror.far=3450.
	add_child(mirror)
	mirror.make_current()
	shell.shader=preload("res://materials/mirror.gdshader")
	shell.set_shader_parameter("cuts",city.blocks.cut_texture)
	coast.lighting.append(shell)
	for tile in city.blocks.get_children():
		if not tile is MeshInstance3D: continue
		var bounds: AABB=tile.mesh.get_aabb()
		if bounds.size.y<13.:continue
		var node := MeshInstance3D.new()
		node.mesh=tile.mesh
		node.material_override=shell
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	for mat: ShaderMaterial in [steel,lamps]:
		mat.shader=preload("res://materials/mirror_steel.gdshader")
		coast.lighting.append(mat)
	lamps.set_shader_parameter("lit",true)
	for key in ["road","solid","lit","cement"]:
		var copy := MultiMeshInstance3D.new()
		copy.multimesh=city.b.lists[key].mm
		copy.material_override=lamps if key=="lit" else steel
		copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(copy)
	ocean=coast.ocean
	ocean.set_shader_parameter("mirror",get_texture())
	coast.quality_changed.connect(set_quality)

func set_quality(which: int) -> void:
	level=which
	active=which>0 and DisplayServer.get_name()!="headless"
	if not active: render_target_update_mode=SubViewport.UPDATE_DISABLED
	period=1./(30. if which==2 else 18.)
	ocean.set_shader_parameter("reflect_city",active)
	changed=true

func update_image(view: Camera3D, dt: float, dirty: bool, moving_parts: bool) -> void:
	if not active:return
	elapsed+=dt
	changed=changed or dirty
	if not changed and elapsed<period-.0001:return
	var frame := view.get_viewport().get_visible_rect().size
	var width := 640 if level==2 else 416
	var resolution := Vector2i(width,roundi(width*frame.y/maxf(1.,frame.x)))
	var source := view.global_transform
	var origin := source.origin
	origin.y=2.*SEA-origin.y
	var axes := Basis(source.basis.x*Vector3(1,-1,1),source.basis.y*Vector3(-1,1,-1),source.basis.z*Vector3(1,-1,1))
	if not changed and not moving_parts and size==resolution and origin.distance_squared_to(mirror.position)<.016 and axes.z.dot(mirror.basis.z)>.999996 and absf(view.fov-mirror.fov)<.11:
		return
	size=resolution
	mirror.fov=view.fov
	mirror.transform=Transform3D(axes,origin)
	render_target_update_mode=SubViewport.UPDATE_ONCE
	changed=false
	elapsed=0.
