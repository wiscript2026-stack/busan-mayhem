extends Node3D

const Draw = preload("res://game/batches.gd")
const Coast = preload("res://game/coast.gd")
const Target = preload("res://game/target.gd")
const Ruins = preload("res://game/ruins.gd")
const MAX_RIGID := 88
const CLOUDS := 238
var rng := RandomNumberGenerator.new()
var cloud_mesh := MultiMesh.new()
var clouds: Array = []
var wrecks: Array = []
var transient: Array = []
var fires: Array = []
var fragments := BoxMesh.new()
var shell := StandardMaterial3D.new()
var flares: Array[OmniLight3D] = []
var flare_time := PackedFloat32Array()
var flare_cursor := 0
var ruins := Ruins.new()
var embers := preload("res://game/embers.gd").new()
var chips := preload("res://game/wall_chips.gd").new()

func setup(grain: Texture2D, building_count: int) -> void:
	add_child(ruins)
	ruins.setup(building_count)
	add_child(embers)
	embers.setup()
	add_child(chips)
	chips.setup()
	var smoke := MultiMeshInstance3D.new()
	cloud_mesh.transform_format = MultiMesh.TRANSFORM_3D
	cloud_mesh.use_custom_data = true
	cloud_mesh.mesh = QuadMesh.new()
	cloud_mesh.instance_count = CLOUDS
	cloud_mesh.visible_instance_count = 0
	smoke.multimesh = cloud_mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://materials/smoke.gdshader")
	mat.set_shader_parameter("grain",grain)
	smoke.material_override = mat
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke)
	shell.albedo_color = Color("#605950")
	shell.roughness = .87
	shell.albedo_texture = preload("res://art/concrete_wall_007_diff.jpg")
	fragments.material = shell
	for i in 5:
		var flash := OmniLight3D.new()
		flash.visible = false
		add_child(flash)
		flares.append(flash)
		flare_time.append(0)

func puff(pos: Vector3, radius: float, heat := 1.0, water := false) -> void:
	if clouds.size()>=CLOUDS: clouds.pop_front()
	var life := rng.randf_range(1.4,2.8) if not water else .71
	clouds.append([pos,radius,rng.randf_range(.01,.12),life,rng.randf(),heat,water])

func _light(pos: Vector3, radius: float, cyan: bool) -> void:
	var f := flares[flare_cursor]
	f.position = pos
	f.omni_range = radius*2.35
	f.light_color = Color("#69daff") if cyan else Color("#ff7a2c")
	f.omni_attenuation = .67
	f.light_energy = 9.0
	f.visible = true
	flare_time[flare_cursor] = .37
	flare_cursor = (flare_cursor+1)%flares.size()

func _bright(mesh: Mesh, tint: Color, duration: float, expansion: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	transient.append([m,0.0,duration,expansion])
	return m

func line(a: Vector3, to: Vector3, width: float, tint: Color, duration := .09) -> void:
	if a.distance_squared_to(to)<.001: return
	var beam := BoxMesh.new()
	beam.size = Vector3(width,a.distance_to(to),width)
	var m := _bright(beam,tint,duration,0)
	m.position = (a+to)*.5
	m.basis = Basis(Quaternion(Vector3.UP,(to-a).normalized()))

func ring(pos: Vector3, radius: float, tint: Color, duration := .61) -> void:
	var torus := TorusMesh.new()
	torus.outer_radius = 1
	torus.inner_radius = .978
	torus.rings = 55
	torus.ring_segments = 6
	var m := _bright(torus,tint,duration,radius)
	m.position = pos
	m.scale = Vector3.ONE*.2

func burst(p: Vector3, size: float, water: bool, pulse := false, large_debris := true) -> void:
	_light(p,size,water or pulse)
	if pulse:
		for k in 3:
			ring(p+Vector3.UP*(k*.87-1.1),size*(.76+.12*k),Color(1,3.5,5),.51+k*.08)
		return
	ring(p+Vector3.UP*.43,size*1.62,Color(.45,1,2) if water else Color(3,1.3,.4))
	for i in 13:
		var v := Vector3(rng.randf_range(-1,1),rng.randf_range(-.4,1),rng.randf_range(-1,1))
		puff(p+v*size*.66,size*rng.randf_range(.95,2.38),0.0 if water else 1.,water)
	for i in 17:
		var v := Vector3(rng.randf_range(-1,1),rng.randf_range(-.24,1.2),rng.randf_range(-1,1)).normalized()
		line(p+v*size*.4,p+v*size*rng.randf_range(1.15,2.4),size*.017,Color(.7,1.7,2) if water else Color(4,1.6,.28),rng.randf_range(.17,.47))
	if not water:
		embers.spray(p,size)
		if large_debris:
			for i in mini(10,int(size)):
				rubble(p,rng.randf_range(.38,1.42))

func wall_impact(hit, attack: int) -> void:
	var k: float=[2.1,1.,3.2,1.45][attack]*sqrt(hit.scale)
	chips.spray(hit.at,hit.normal,hit.glass,k)
	if attack==1:
		_light(hit.at+hit.normal*.22,1.05,false)
	elif not hit.glass:
		puff(hit.at+hit.normal*.5,k*1.42,.06)

func _free_wreck(item: Array) -> void:
	var body: RigidBody3D = item[0]
	if item[1]: item[1].hide()
	body.collision_mask = 0
	body.collision_layer = 0
	body.queue_free()

# A rigid body drives the same instanced facade and trim that were on the
# building. The camera and collision queries never depend on particle visuals.
func rigid(piece: Draw.Piece, p: Vector3, dims: Vector3, origin: Transform3D, vel: Vector3, life: float, dynamic_vehicle := false) -> void:
	if wrecks.size()>=MAX_RIGID: _free_wreck(wrecks.pop_front())
	var body := RigidBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 1 if piece else 5
	body.mass = clampf(dims.x*dims.y*dims.z*.51,1,390)
	body.position = p
	body.gravity_scale = 3.35
	body.angular_velocity = Vector3(rng.randf_range(-1,1),rng.randf_range(-.37,.37),rng.randf_range(-1,1)) * (1.12 if piece else 6.5)
	body.linear_velocity = vel
	var shape := BoxShape3D.new()
	shape.size = dims*.83
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	if not piece:
		var rock := MeshInstance3D.new()
		rock.mesh = fragments
		rock.scale = dims
		body.add_child(rock)
	elif dynamic_vehicle:
		body.collision_mask = 0
	add_child(body)
	wrecks.append([body,piece,origin,0.0,life])

func rubble(p: Vector3, k: float) -> void:
	var dir := Vector3(rng.randf_range(-1,1),rng.randf_range(.05,1.3),rng.randf_range(-1,1))
	rigid(null,p+dir*2,Vector3(k,k*rng.randf_range(.36,.83),k*1.53),Transform3D.IDENTITY,dir*15.,rng.randf_range(3.,6.))

# Concrete panels break away along the real outline. Never spawn an entire
# disconnected upper storey with a box collider sitting on the new roof.
func _panels(o: Target, bottom: float, lost: float) -> void:
	var count := clampi(ceili(lost*.55),5,15)
	var floor_h := o.full/o.level_count
	for i in count:
		var index := rng.randi_range(0,o.footprint.size()-1)
		var a := o.footprint[index]
		var b := o.footprint[index-1]
		var length := a.distance_to(b)
		if length<.56:continue
		var n := Vector3(a.y-b.y,0.,b.x-a.x).normalized()
		var w := minf(length*.87,rng.randf_range(.62,3.1))
		var h := minf(floor_h*.85,rng.randf_range(.3,2.1))
		var t := .5*w/length
		var xy := a.lerp(b,rng.randf_range(t,1.-t))
		var y := o.base_y+bottom+rng.randf_range(.35,.98)*lost
		var p := Vector3(o.start.x+xy.x,y,o.start.z+xy.y)+n*.46
		var v := n*rng.randf_range(1.4,4.4)+Vector3.DOWN*rng.randf_range(.6,3.2)
		rigid(null,p,Vector3(w,h,.24),Transform3D.IDENTITY,v,2.2+sqrt(y-o.base_y)*.15)
		var panel: RigidBody3D=wrecks.back()[0]
		panel.basis=Basis(Vector3.UP.cross(n),Vector3.UP,n)
		panel.angular_velocity*=.46
		panel.collision_mask=1
		puff(p,rng.randf_range(2.6,6.2),.04)

func collapse(o: Target, hit: Vector3, bottom := -1.) -> int:
	var n := o.position-hit
	n.y = 0
	if n.length()<.01: n=Vector3(1,0,0)
	n = n.normalized()
	if o.kind=="house":
		var old := o.size.y
		if bottom<0. or bottom>=old:return 0
		var lost := old-bottom
		o.trim(bottom)
		ruins.stamp(o)
		_panels(o,bottom,lost)
		var center := Vector3(o.start.x,o.base_y+bottom+.44,o.start.z)
		for i in 7:
			puff(center + Vector3(rng.randf_range(-.43,.43)*o.size.x,1,rng.randf_range(-.43,.43)*o.size.z),rng.randf_range(8,17),.26)
		for i in 3: rubble(center+Vector3.UP*2,rng.randf_range(.63,2.8))
		if fires.size()>=16: fires.pop_front()
		fires.append([center,0.0,0.0])
		return roundi(o.cost*(old-bottom)/o.full)
	o.remove()
	o.hide()
	var moving := o.speed != 0
	var local := Transform3D(o.basis,Vector3.ZERO) if moving else Transform3D(Basis.IDENTITY,-o.position)
	var speed := n*9.+Vector3.UP*3.
	var duration := 1.6
	if moving:
		speed=n*17+Vector3.UP*13
		duration=1.9
		puff(o.position,8.)
	elif o.kind=="prop":
		speed=n*13+Vector3.UP*7
		duration=.84
	rigid(o.part,o.position,o.size,local,speed,duration,moving)
	return o.cost

func step(dt: float) -> void:
	embers.step(dt)
	chips.step(dt)
	for j in flares.size():
		if flare_time[j]<=0: continue
		flare_time[j] -= dt
		flares[j].light_energy = maxf(0,flare_time[j])*24
		flares[j].visible = flare_time[j]>0
	for i in range(wrecks.size()-1,-1,-1):
		var item: Array = wrecks[i]
		item[3] += dt
		var body: RigidBody3D = item[0]
		var remaining: float = item[4]-item[3]
		if remaining<=0:
			if item[1] and body.position.y>0: puff(body.position,7,.13)
			_free_wreck(item)
			wrecks.remove_at(i)
		elif item[1]:
			var xform := body.transform
			xform.basis = xform.basis.scaled(Vector3.ONE*minf(1,remaining*3))
			item[1].move(xform*item[2])
	for i in range(transient.size()-1,-1,-1):
		var f: Array = transient[i]
		f[1]+=dt
		var t: float = f[1]/f[2]
		if t>=1.0:
			f[0].queue_free()
			transient.remove_at(i)
		else:
			f[0].material_override.albedo_color.a = pow(1.-t,1.4)
			if f[3]>0: f[0].scale=Vector3.ONE*(f[3]*sqrt(t))
	for i in range(fires.size()-1,-1,-1):
		var fire: Array = fires[i]
		fire[1]+=dt
		if fire[1]>6.2:
			fires.remove_at(i)
		elif fire[1]>=fire[2]:
			fire[2]+= .28
			puff(fire[0]+Vector3(rng.randf_range(-3,3),.5,rng.randf_range(-3,3)),10.5,.95)
	var used := 0
	for i in range(clouds.size()-1,-1,-1):
		var c: Array = clouds[i]
		c[2] += dt/c[3]
		var t: float = c[2]
		if t>=1:
			clouds.remove_at(i)
			continue
		var size: float = c[1]*(.51+1.07*sqrt(t))
		var p: Vector3 = c[0]+Vector3(5*t*t,c[1]*(sin(PI*t)*.86 if c[6] else t*1.15),0)
		cloud_mesh.set_instance_transform(used,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p))
		cloud_mesh.set_instance_custom_data(used,Color(t,c[4],c[5],float(c[6])))
		used+=1
	cloud_mesh.visible_instance_count = used

func clear() -> void:
	embers.clear()
	chips.clear()
	ruins.clear()
	flare_time.fill(0.)
	for item in wrecks: _free_wreck(item)
	for e in transient: e[0].queue_free()
	for f in flares: f.hide()
	cloud_mesh.visible_instance_count = 0
	for arr in [fires,clouds,wrecks,transient]: arr.clear()
