extends MultiMeshInstance3D

# Non-colliding hot fragments use a fixed ring buffer. Only the larger pieces
# from the building use rigid bodies. Update one clock rather than every spark.
const LIMIT := 1536
var cursor := 0
var elapsed := 0.
var end := 0.
var rng := RandomNumberGenerator.new()
var material := ShaderMaterial.new()

func setup() -> void:
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	multimesh.mesh=BoxMesh.new()
	multimesh.instance_count=LIMIT
	material.shader=preload("res://materials/embers.gdshader")
	material_override=material
	extra_cull_margin=210.
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clear()

func spray(at: Vector3, size: float) -> void:
	var count := clampi(int(size*16.),36,600)
	for j in count:
		var direction := Vector3(rng.randf_range(-1.,1.),rng.randf_range(-.31,1.32),rng.randf_range(-1.,1.)).normalized()
		var speed := rng.randf_range(.46,1.18)*(16.+size*2.44)
		var velocity := direction*speed
		var origin := at+direction*rng.randf_range(.08,.62)*size
		multimesh.set_instance_transform(cursor,Transform3D(Basis.IDENTITY,origin))
		multimesh.set_instance_custom_data(cursor,Color(velocity.x,velocity.y,velocity.z,elapsed))
		cursor=(cursor+1)%LIMIT
	multimesh.visible_instance_count=mini(LIMIT,multimesh.visible_instance_count+count)
	end=elapsed+2.45

func step(dt: float) -> void:
	if multimesh.visible_instance_count==0:return
	elapsed+=dt
	if elapsed>end:clear()
	else:material.set_shader_parameter("clock",elapsed)

func clear() -> void:
	multimesh.visible_instance_count=0
	cursor=0
	elapsed=0.
	end=0.
	material.set_shader_parameter("clock",0.)
