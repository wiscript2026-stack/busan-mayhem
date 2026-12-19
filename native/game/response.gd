extends RefCounted

const Target = preload("res://game/target.gd")
const Draw = preload("res://game/batches.gd")
const OFFSTAGE := Vector3(0,-200,0)
const BLUE := Color("#176cb5")
const WHITE := Color("#ebeff2")
const DARK := Color("#1e2937")
const GLASS := Color("#233a4c")

var craft: Target
var rotor := Node3D.new()
var tail := Node3D.new()
var lamp := SpotLight3D.new()
var beacon := OmniLight3D.new()
var heat := 0.0
var active := false
var military := false
var check_in := 0.
var clearance := 0.
var focus := Vector3.ZERO
var turn := 0.0
var elapsed := 0.0

func _blade(hub: Node3D, size: Vector3, axis: Vector3, angle: float) -> void:
	var m := MeshInstance3D.new()
	var blade := BoxMesh.new()
	blade.size=size
	var mat := StandardMaterial3D.new()
	mat.albedo_color=DARK
	blade.material=mat
	m.mesh=blade
	m.basis=Basis(axis,angle)
	hub.add_child(m)

func setup(city, army := false) -> void:
	military=army
	var paint := Color("#535f43") if army else WHITE
	var stripe := Color("#343c2c") if army else BLUE
	craft=Target.new()
	craft.setup("gunship" if army else "helicopter",OFFSTAGE,Vector3(3.5,3.7,9.8),false)
	craft.cost=1650
	craft.speed=1.
	city.add_child(craft)
	craft.remove()
	craft.hide()
	var b: Draw=city.b
	var g := craft.part
	b.box(g,0,.05,.6,3.1,2.72,4.6,paint,"traffic")
	b.box(g,0,-.81,-2,2.96,1.13,2.44,stripe,"traffic")
	b.box(g,0,.32,-2.26,2.92,1.54,1.82,GLASS,"traffic",Basis(Vector3.RIGHT,.31))
	b.box(g,0,.32,-3.18,.096,1.6,.083,paint,"traffic",Basis(Vector3.RIGHT,.31))
	b.box(g,0,1.21,-1.68,3.04,.28,1.78,paint,"traffic")
	b.box(g,0,-1.02,-.28,3.17,.63,4.68,stripe,"traffic")
	b.box(g,0,.72,4.91,.81,.77,6.62,stripe,"traffic",Basis(Vector3.RIGHT,-.13))
	b.box(g,0,1.83,8.04,.33,3.2,1.37,paint,"traffic",Basis(Vector3.RIGHT,.3))
	b.box(g,0,1.27,7.16,3.82,.13,1.14,stripe)
	b.box(g,0,1.79,.31,.34,1.51,.34,DARK)
	b.box(g,0,3.48,8.45,.31,.19,.33,Color.ORANGE_RED,"lit")
	for side in [-1,1]:
		if army:
			b.box(g,side*2.35,-.55,.4,2.1,.23,1.36,stripe,"traffic")
			b.box(g,side*2.95,-1.,0,.76,.72,3.21,paint,"traffic")
			b.box(g,side*2.95,-1.,-1.6,.65,.64,.1,DARK)
			b.box(g,side*1.598,.38,1.24,.09,.68,.68,Color("#eacb83"))
		b.box(g,1.56*side,.33,.1,.06,1.28,3.18,GLASS,"traffic")
		b.box(g,1.6*side,.33,.1,.06,1.35,.11,paint)
		b.box(g,.78*side,1.48,.66,1.07,.85,3.16,stripe,"traffic")
		b.box(g,.78*side,1.48,2.26,.98,.54,.16,DARK)
		b.box(g,1.43*side,-2.1,-.35,.15,.16,5.62,DARK)
		b.box(g,1.66*side,.24,1.87,.19,.24,.24,Color.RED if side==-1 else Color.LIME,"lit")
		for z in [-1.39,1.16]:
			b.beam(g,Vector3(side,-1,z),Vector3(1.43*side,-2.1,z),.12,DARK)
	craft.add_child(rotor)
	rotor.position=Vector3(0,2.49,.31)
	craft.add_child(tail)
	tail.position=Vector3(.31,2.15,8.05)
	for i in 2:
		_blade(rotor,Vector3(.31,.078,14.7),Vector3.UP,i*PI/2.)
		_blade(tail,Vector3(.091,.15,2.55),Vector3.RIGHT,i*PI/2.)
	craft.add_child(lamp)
	lamp.position=Vector3(0,-1.45,-2.)
	lamp.spot_angle=11.
	lamp.spot_range=255.
	lamp.spot_attenuation=.6
	lamp.light_energy=33.
	lamp.light_color=Color("#dbebff")
	lamp.visible=false
	craft.add_child(beacon)
	beacon.position=Vector3(0,2.28,1.5)
	beacon.omni_range=9.
	beacon.visible=false

func alarm(damage: int) -> void:
	heat=minf(100.,heat+clampf(damage/110.,.5,63.))

# Both craft use the same city collision data as the player. Sample the
# roof ahead periodically and climb before crossing high-rise blocks.
func _roof(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x,680,at.z),Vector3(at.x,-5,at.z),1)
	var hit := craft.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else 0.

func deploy(at: Vector3) -> void:
	active=true
	elapsed=0.
	check_in=0.
	focus=at
	turn=1.2 if military else -1.8
	craft.restore()
	craft.position=at+Vector3(sin(turn)*124.,92.,cos(turn)*124.)
	craft.position.y=maxf(craft.position.y,_roof(craft.position)+24.)
	craft.rotation=Vector3(0,turn,0)
	craft.part.move(craft.transform)

func tick(dt: float, observer: Vector3, night: bool) -> float:
	heat=maxf(0.,heat-dt*1.65)
	if not active or not craft.live: return 0.
	focus=observer
	elapsed+=dt
	turn+=dt*(.22 if military else .31)
	var radius := 56. if military else 39.
	var dest := focus+Vector3(sin(turn)*radius,37. if military else 24.,cos(turn)*radius)
	var horizontal := (dest-craft.position)*Vector3(1,0,1)
	check_in-=dt
	if check_in<=0.:
		check_in=.15
		clearance=maxf(_roof(craft.position),_roof(craft.position+horizontal.limit_length(17.)))+13.
		var ahead := horizontal.limit_length(19.)
		if ahead.length_squared()>1.:
			var q := PhysicsRayQueryParameters3D.create(craft.position,craft.position+ahead,1)
			var wall := craft.get_world_3d().direct_space_state.intersect_ray(q)
			if wall:clearance=maxf(clearance,_roof(wall.position+ahead.normalized())+13.)
	dest.y=maxf(dest.y+sin(elapsed*1.45)*1.74,clearance)
	var velocity := (dest-craft.position)*2.3
	if clearance>craft.position.y+1.:velocity=Vector3.UP*52.
	craft.position+=velocity.limit_length(64.)*dt
	var face := focus-craft.position
	var yaw := atan2(-face.x,-face.z)
	craft.rotation=Vector3(-.104,lerp_angle(craft.rotation.y,yaw,1.-exp(-dt*4.)),.105*sin(turn))
	craft.part.move(craft.transform)
	rotor.rotate_y(dt*31.)
	tail.rotate_x(dt*54.)
	beacon.visible=fmod(elapsed,.85)<.21
	beacon.light_color=Color.ORANGE_RED if military else (Color.DODGER_BLUE if fmod(elapsed,1.7)<.84 else Color.RED)
	beacon.light_energy=12.
	lamp.visible=night
	if lamp.visible and (focus-lamp.global_position).cross(Vector3.UP).length()>.1:lamp.look_at(focus)
	return .31*(1.-smoothstep(20.,265.,observer.distance_to(craft.position)))

func clear() -> void:
	active=false
	heat=0.
	elapsed=0.
	lamp.visible=false
	beacon.visible=false
	craft.position=OFFSTAGE
	craft.remove()
	craft.hide()
	craft.part.hide()
