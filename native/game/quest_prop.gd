extends Node3D

# Small reusable meshes in world metres. Only the current job is rendered.
const AMBER := Color("#ffb325")
const MINT := Color("#5affd5")
const STEEL := Color("#29384a")
const IVORY := Color("#fff1ce")
const PINK := Color("#fb7342")
const SKY := Color("#42caff")
const LAYER := 64

func _mesh(parent: Node3D, shape: PrimitiveMesh, at: Vector3, tint: Color, glow := 0.) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh=shape
	obj.position=at
	var mat := StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.metallic=.26
	mat.roughness=.38
	if glow>0.:
		mat.emission_enabled=true
		mat.emission=tint
		mat.emission_energy_multiplier=glow
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.material_override=mat
	parent.add_child(obj)
	return obj

func _drum(parent: Node3D, y: float, radius: float, h: float, tint: Color, glow := 0.) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	mesh.height=h
	mesh.radial_segments=24
	return _mesh(parent,mesh,Vector3.UP*y,tint,glow)

func _band(parent: Node3D, radius: float, thickness: float, tint: Color, glow: float) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius=radius-thickness
	torus.outer_radius=radius+thickness
	torus.rings=64
	torus.ring_segments=8
	return _mesh(parent,torus,Vector3.ZERO,tint,glow)

func _orb(parent: Node3D, at: Vector3, radius: float, tint: Color, glow := 0.) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.height=radius*2.
	ball.radius=radius
	ball.radial_segments=20
	ball.rings=10
	return _mesh(parent,ball,at,tint,glow)

func _target(id: int, index: int, radius: float) -> void:
	var sensor := Area3D.new()
	sensor.set_meta("job",id)
	sensor.set_meta("step",index)
	sensor.collision_layer=LAYER
	sensor.collision_mask=0
	sensor.monitoring=false
	var sphere := SphereShape3D.new()
	sphere.radius=radius
	var collider := CollisionShape3D.new()
	collider.shape=sphere
	sensor.add_child(collider)
	add_child(sensor)

func film() -> void:
	var can := Node3D.new()
	add_child(can)
	can.position.y=.29
	can.rotation.z=-.19
	_drum(can,0.,.171,.4,AMBER,.42)
	_drum(can,-.205,.184,.052,STEEL)
	_drum(can,.205,.184,.052,STEEL)
	_drum(can,.257,.077,.08,STEEL)
	for y in [-.13,.13]:_drum(can,y,.174,.026,IVORY,.3)
	var strip := BoxMesh.new()
	strip.size=Vector3(.25,.305,.06)
	_mesh(can,strip,Vector3(.205,0,.052),STEEL)
	for i in 3:
		var tab := BoxMesh.new()
		tab.size=Vector3(.032,.025,.065)
		_mesh(can,tab,Vector3(.209+i*.048,.114,.052),IVORY)
	_band(self,.53,.021,AMBER,2.6).position.y=.059

func buoy(index: int, lit: bool) -> void:
	# Origin at lens height. Rings, tower and hull extend down to sea level.
	var hue := MINT if lit else AMBER
	_drum(self,-4.45,1.72,1.05,STEEL)
	_drum(self,-3.96,1.65,.32,PINK)
	_drum(self,-3.7,1.28,.24,IVORY)
	_drum(self,-2.37,.47,2.55,PINK)
	for y in [-3.,-1.97]:_drum(self,y,.475,.48,IVORY)
	_drum(self,-1.11,1.15,.28,STEEL)
	_drum(self,-.91,1.05,.14,hue,1.3)
	_orb(self,Vector3.ZERO,.94,hue,3.1 if lit else .65)
	_drum(self,.91,1.02,.16,STEEL)
	_drum(self,1.06,.45,.17,hue,2.7)
	_band(self,2.08,.056,hue,1.45).position.y=-4.15
	_target(3,index,1.22)

func gate(radius: float, normal: Vector3, current: bool) -> void:
	basis=Basis(Quaternion(Vector3.UP,normal))
	var color := AMBER if current else SKY
	_band(self,radius,.245,color,2.2 if current else .47)
	_band(self,radius+.95,.078,color,1.1)
	for i in 12:
		var a := i*TAU/12.
		var tile := BoxMesh.new()
		tile.size=Vector3(1.52,.54,1.15 if i%3==0 else .48)
		var at := Vector3(cos(a),0,sin(a))*(radius+.52)
		_mesh(self,tile,at,IVORY if current else STEEL,1. if current else .1).rotation.y=-a

func meteor(core: bool, night: bool) -> void:
	var color := MINT if core else PINK
	var power := 2.45 if night else .08
	if core:
		_orb(self,Vector3.ZERO,1.75,color,power)
		_band(self,2.68,.11,IVORY,power).rotation.x=.8
		_band(self,3.25,.08,color,power).rotation.z=1.25
		return
	_orb(self,Vector3.ZERO,7.18,color,power)
	var rng := RandomNumberGenerator.new()
	rng.seed=6091
	for j in 48:
		var y := (j+.5)/24.-1.
		var dir := Vector3(sqrt(1.-y*y)*cos(j*2.4),y,sqrt(1.-y*y)*sin(j*2.4))
		var part := SphereMesh.new()
		part.radial_segments=6
		part.rings=3
		var b := _mesh(self,part,dir*5.97,STEEL.lerp(Color("#814847"),rng.randf()*.7))
		b.scale=Vector3(rng.randf_range(4.1,6.),rng.randf_range(3.5,5.7),rng.randf_range(4.3,6.4))
		b.rotation=Vector3(rng.randf(),rng.randf(),rng.randf())*PI
	_band(self,10.4,.086,color,power).rotation.z=.39
	_target(2,0,8.36)
