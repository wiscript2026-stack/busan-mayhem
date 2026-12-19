extends MultiMeshInstance3D

# One small set of slabs per damaged footprint. A second hit moves that same
# set to the newly exposed level. These decorations do not keep Jolt bodies alive.
const Target = preload("res://game/target.gd")
const PIECES := 11
var slots: Dictionary = {}
var rng := RandomNumberGenerator.new()

func setup(count: int) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture=preload("res://art/concrete_wall_007_diff.jpg")
	m.vertex_color_use_as_albedo=true
	m.uv1_triplanar=true
	m.uv1_world_triplanar=true
	m.uv1_scale=Vector3.ONE*.33
	m.roughness=.97
	material_override=m
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_colors=true
	multimesh.mesh=BoxMesh.new()
	multimesh.instance_count=count*PIECES
	clear()

func clear() -> void:
	slots.clear()
	multimesh.visible_instance_count=0

func stamp(o: Target) -> void:
	if not slots.has(o): slots[o]=slots.size()*PIECES
	var base: int=slots[o]
	var p := Vector3(o.start.x,o.base_y+maxf(.09,o.size.y+.04),o.start.z)
	rng.seed=hash(o.start)+int(o.size.y*10)
	for k in PIECES:
		var size := Vector3(o.size.x*.58,.075,o.size.z*.58)
		var center := p
		var angle := Basis.IDENTITY
		var shade := Color(.25,.195,.18)
		if k:
			var t := rng.randf()
			var w := rng.randf_range(.34,1.84)
			var length := w*rng.randf_range(1.3,3.2)
			var margin := Vector3(o.size.x,0,o.size.z)*.34
			size=Vector3(w,rng.randf_range(.13,.48),length)
			center+=Vector3(rng.randf_range(-.92,.92)*margin.x,.09,rng.randf_range(-.92,.92)*margin.z)
			angle=Basis.from_euler(Vector3(rng.randf_range(-.22,.22),rng.randf_range(-PI,PI),rng.randf_range(-.4,.4)))
			shade=Color(.14,.12,.1).lerp(o.tint.srgb_to_linear(),t)
		multimesh.set_instance_transform(base+k,Transform3D(angle.scaled_local(size),center))
		multimesh.set_instance_color(base+k,shade)
	multimesh.visible_instance_count=slots.size()*PIECES
