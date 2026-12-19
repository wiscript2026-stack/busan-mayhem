extends MultiMeshInstance3D

# One batch for short-lived shards. They have no collision layer and cannot
# hurt anyone or intercept an attack on the next pane.
const LIMIT := 192

class Chip:
	var origin: Vector3
	var velocity: Vector3
	var spin: Vector3
	var scale: Vector3
	var color: Color
	var age := 0.
	var life: float

var pieces: Array[Chip]=[]
var rng := RandomNumberGenerator.new()

func setup() -> void:
	var shard := SurfaceTool.new()
	shard.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector3 in [Vector3(-.4,-.44,0.),Vector3(.06,.64,0.),Vector3(.49,-.21,0.)]:
		shard.set_normal(Vector3.BACK)
		shard.add_vertex(p)
	var mat := StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.roughness=.24
	mat.metallic=.28
	material_override=mat
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_colors=true
	multimesh.mesh=shard.commit()
	multimesh.instance_count=LIMIT
	clear()

func clear() -> void:
	pieces.clear()
	multimesh.visible_instance_count=0

func spray(p: Vector3, n: Vector3, glass: bool, scale: float) -> void:
	var count := clampi(roundi(24.*scale),9,73)
	for i in count:
		if pieces.size()>=LIMIT:pieces.pop_front()
		var chip := Chip.new()
		var tangent := Vector3(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.),rng.randf_range(-1.,1.)).slide(n)
		chip.origin=p+n*.08+tangent*scale*.39
		chip.velocity=tangent*rng.randf_range(.76,4.)+n*rng.randf_range(.61,3.28)+Vector3.UP*1.5
		chip.spin=Vector3(rng.randf_range(-14.,14.),rng.randf_range(4.,18.),rng.randf_range(-21.,21.))
		chip.life=rng.randf_range(.55,1.24)
		var w := rng.randf_range(.033,.142)*sqrt(scale)
		chip.scale=Vector3(w,w*rng.randf_range(.72,2.5),w)
		chip.color=Color(.091,.19,.24).lerp(Color(.9,1.,1.),rng.randf()) if glass else Color(.23,.21,.19).lerp(Color(.55,.5,.43),rng.randf())
		pieces.append(chip)

func step(dt: float) -> void:
	if pieces.is_empty():return
	var used := 0
	for i in range(pieces.size()-1,-1,-1):
		var c := pieces[i]
		c.age+=dt
		if c.age>=c.life:
			pieces.remove_at(i)
			continue
		var p := c.origin+c.velocity*c.age+Vector3.DOWN*(7.35*c.age*c.age)
		var basis3 := Basis.from_euler(c.spin*(c.age+.57))
		var fade := 1.-smoothstep(.68,1.,c.age/c.life)
		multimesh.set_instance_transform(used,Transform3D(basis3.scaled_local(c.scale*fade),p))
		multimesh.set_instance_color(used,c.color)
		used+=1
	multimesh.visible_instance_count=used
