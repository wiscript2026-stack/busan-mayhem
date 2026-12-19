extends RefCounted

const Target = preload("res://game/target.gd")
const Aircraft = preload("res://game/response.gd")
const Paths = preload("res://game/sidewalks.gd")
const UNIFORM = preload("res://materials/responder.gdshader")

var target: Target
var air: Aircraft
var army := false
var label := ""
var max_hp := 0
var hp := 0
var damage := 0
var delay := 0.
var windup := 0.
var aim := Vector3.ZERO
var seen := false
var cooldown := 0.
var recoil := 0.
var hurt := 0.
var respawn := 0.
var outfit: ShaderMaterial
var path: Paths.Route
var along := 0.
var lane := 0.
var phase := 0.
var stride := 0.
var exiting := 0.
var door := Vector3.ZERO
var deck: Curve3D

func setup(parent: Node3D, military: bool, aircraft: Aircraft, mesh: Mesh) -> void:
	army=military
	air=aircraft
	if air:
		target=air.craft
		label="군 헬기" if army else "경찰 헬기"
		max_hp=230 if army else 115
		damage=18 if army else 9
		delay=1.12 if army else .91
		return
	label="군인" if army else "경찰관"
	max_hp=105 if army else 75
	damage=9 if army else 6
	delay=.78 if army else .94
	target=Target.new()
	target.setup("soldier" if army else "police",Aircraft.OFFSTAGE,Vector3(.62,1.78,.55),false)
	target.speed=1.
	parent.add_child(target)
	var actor := MeshInstance3D.new()
	actor.mesh=mesh
	actor.position.y=-.89
	actor.extra_cull_margin=.67
	outfit=ShaderMaterial.new()
	outfit.shader=UNIFORM
	outfit.set_shader_parameter("uniform_color",Color("#748254") if army else Color("#3378c1"))
	actor.material_override=outfit
	target.add_child(actor)
	var feet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(.76,.61)
	feet.mesh=plane
	feet.position.y=-.87
	var contact := ShaderMaterial.new()
	contact.shader=preload("res://materials/foot_shadow.gdshader")
	feet.material_override=contact
	feet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	target.add_child(feet)
	target.remove()
	target.hide()

func clear() -> void:
	seen=false
	windup=0.
	cooldown=0.
	respawn=0.
	hp=0
	path=null
	exiting=0.
	deck=null
	if air:air.clear()
	else:
		target.remove()
		target.hide()
		target.position=Aircraft.OFFSTAGE

func deploy(at: Vector3, slot: int) -> void:
	hp=max_hp
	seen=false
	windup=0.
	cooldown=1.36+slot*.55 if not air else 1.74
	respawn=0.
	recoil=0.
	hurt=0.
	stride=0.
	phase=slot*.7
	if air:
		air.deploy(at)
	else:
		target.restore()
		target.position=path.point(along,lane)+Vector3.UP*.89
		target.rotation.y=atan2(target.position.x-at.x,target.position.z-at.z)

func muzzle() -> Vector3:
	if air:return target.to_global(Vector3(0,-1.46,-3.42))
	return target.position+Vector3.UP*.46-target.basis.z*(.88 if army else .64)

func _ground() -> Vector3:
	var p := path.point(along,lane)
	if deck:p.y=deck.sample_baked(deck.get_closest_offset(p)).y+.04
	return p+Vector3.UP*.89

# The first steps lead out of the actual door. Connect to a reachable
# pavement in the direction of the incident, or stay on the roadway.
func leave_vehicle(sim, from: Vector3, outside: Vector3, destination: Vector3, slot: int, bridge: Curve3D) -> void:
	deck=bridge
	var flat := Vector3(1,0,1)
	var origin := outside*flat
	var goal := destination*flat
	var eta := INF
	var stop := origin
	if not deck:
		for walk in sim.pedestrians.paths.nearby(outside,30.):
			var foot: Vector3=walk.point(walk.curve.get_closest_offset(goal),0.)
			if foot.distance_squared_to(outside)>32.*32.:continue
			var cost: float=(foot*flat).distance_to(goal)+foot.distance_to(outside)*.27
			if cost>=eta or sim.cast(outside+Vector3.UP,foot+Vector3.UP,1|64).found:continue
			eta=cost
			stop=foot*flat
	if stop.distance_to(origin)<2.:
		var delta := (goal-origin).limit_length(16.)
		if deck:delta=(deck.sample_baked(deck.get_closest_offset(destination))-outside).limit_length(16.)*flat
		var ray: Dictionary=sim.cast(outside+Vector3.UP,outside+Vector3.UP+delta,1|64)
		stop=origin.move_toward(ray.point*flat,maxf(0.,origin.distance_to(ray.point*flat)-.48))
	path=Paths.Route.new()
	path.curve.add_point(origin)
	path.curve.add_point(stop if origin.distance_to(stop)>.1 else origin+Vector3.RIGHT*.12)
	path.length=path.curve.get_baked_length()
	along=0.
	lane=0.
	deploy(destination,slot)
	door=from
	exiting=1.
	target.position=door
	target.rotation.y=atan2(door.x-outside.x,door.z-outside.z)
	cooldown=.87+slot*.37
	stride=.48

func advance(dt: float, at: Vector3) -> void:
	var delta := at-target.position
	var offset := path.curve.get_closest_offset(at*Vector3(1,0,1))
	var moving := windup<=0. and delta.length()>12. and absf(along-offset)>.38
	if exiting>0.:
		exiting=maxf(0.,exiting-dt/(.86 if army else .68))
		var arrival := _ground()
		target.position=door.lerp(arrival,smoothstep(0.,1.,1.-exiting))
		delta=arrival-door
		moving=true
	elif moving:
		along=move_toward(along,offset,dt*(4.75 if army else 4.12))
		target.position=_ground()
		var tangent := path.direction(along)*signf(offset-along)
		if not seen:delta=tangent
	target.rotation.y=lerp_angle(target.rotation.y,atan2(-delta.x,-delta.z),1.-exp(-dt*10.))
	stride=move_toward(stride,float(moving),dt*5.)
	phase=fmod(phase+dt*lerpf(1.82,12.4,stride),TAU)
	recoil=maxf(0.,recoil-dt*5.)
	hurt=maxf(0.,hurt-dt*4.)
	var to := (aim if windup>0. else at)-target.position-Vector3.UP*.46
	var pitch := atan2(to.y,Vector2(to.x,to.z).length())
	outfit.set_shader_parameter("phase",phase)
	outfit.set_shader_parameter("stride",stride)
	outfit.set_shader_parameter("elevation",clampf(pitch,-.65,1.22) if seen else -.47)
	outfit.set_shader_parameter("recoil",recoil)
	outfit.set_shader_parameter("hit",hurt)
