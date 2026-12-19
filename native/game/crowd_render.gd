extends Node3D

const Model = preload("res://game/pedestrian_mesh.gd")
const FallRig = preload("res://game/fall_rig.gd")
const Sidewalks = preload("res://game/sidewalks.gd")
const FRAME := Color("#374046")
const GLASS := Color("#385460")
const METAL := Color("#c0c7bf")
const CAPACITY := 280
var clothes: Array[MultiMesh]=[]
var counts := PackedInt32Array()
var portals: MultiMesh
var panels: MultiMesh
var shadows: MultiMesh
var phone := MeshInstance3D.new()
var drawn := 0
var poses := Image.create(FallRig.BONE_COUNT*3,CAPACITY,false,Image.FORMAT_RGBAF)
var palette: ImageTexture
var rows := PackedInt64Array()
var used := 0
var changed := false

func batch(mesh: Mesh, mat: Material, limit: int, custom := false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.use_custom_data=custom
	mm.instance_count=limit
	mm.visible_instance_count=0
	var node := MultiMeshInstance3D.new()
	node.multimesh=mm
	node.material_override=mat
	node.extra_cull_margin=6. if custom else 1.8
	add_child(node)
	return mm

# A dark recess at the original door plane occludes the character beyond
# the threshold. The two sliding leaves move separately from the frame.
func door_mesh(frame: bool) -> Mesh:
	var m := Model.new()
	m.st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if frame:
		m.trim(Color("#16191c"),0,Vector3(0,1.163,0),Vector3(1.57,2.33,.041))
		m.trim(Color("#888782"),0,Vector3(0,.057,.325),Vector3(1.72,.129,.77))
		m.trim(FRAME,0,Vector3(0,2.331,.24),Vector3(1.75,.173,.55))
		m.trim(Color("#ffe6ae"),0,Vector3(0,2.23,.26),Vector3(1.29,.024,.15))
		m.trim(METAL,0,Vector3(0,2.329,.527),Vector3(.24,.06,.03))
		for side: int in [-1,1]:
			m.trim(FRAME,0,Vector3(.797*side,1.14,.244),Vector3(.108,2.27,.528))
			m.trim(METAL,0,Vector3(.792*side,1.15,.516),Vector3(.02,2.23,.021))
	else:
		m.trim(GLASS,0,Vector3(0,1.183,0),Vector3(.752,2.122,.06))
		m.trim(FRAME,0,Vector3(0,.189,.031),Vector3(.754,.14,.036))
		for side: int in [-1,1]:
			m.trim(FRAME,0,Vector3(.356*side,1.185,.035),Vector3(.043,2.14,.02))
		for y in [1.084,1.15]:
			m.trim(METAL,0,Vector3(0,y,.035),Vector3(.68,.018,.014))
	m.st.index()
	return m.st.commit()

func setup() -> void:
	var mat := ShaderMaterial.new()
	mat.shader=preload("res://materials/pedestrian.gdshader")
	palette=ImageTexture.create_from_image(poses)
	rows.resize(CAPACITY)
	mat.set_shader_parameter("pose_map",palette)
	for style in Model.COUNT:
		clothes.append(batch(Model.new().create(style),mat,CAPACITY,true))
	clothes.append(batch(Model.new().distant(),mat,CAPACITY,true))
	counts.resize(clothes.size())
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo=true
	metal.roughness=.36
	metal.metallic=.32
	var glass := metal.duplicate() as StandardMaterial3D
	glass.roughness=.16
	portals=batch(door_mesh(true),metal,256)
	panels=batch(door_mesh(false),glass,512)
	var plane := PlaneMesh.new()
	plane.size=Vector2(1.,.8)
	var shadow := ShaderMaterial.new()
	shadow.shader=preload("res://materials/foot_shadow.gdshader")
	shadows=batch(plane,shadow,CAPACITY)
	var node: MultiMeshInstance3D=get_child(-1)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var handset := Model.new()
	handset.st.begin(Mesh.PRIMITIVE_TRIANGLES)
	handset.trim(Color("#161d29"),0,Vector3.ZERO,Vector3(.017,.167,.083))
	handset.trim(Color("#677583"),0,Vector3(.01,.052,.014),Vector3(.008,.034,.035))
	handset.st.index()
	phone.mesh=handset.st.commit()
	phone.material_override=metal
	phone.visible=false
	add_child(phone)

func doors(entries: Array[Sidewalks.Entrance],dt: float) -> void:
	var i := 0
	for d in entries:
		if not d.usable():continue
		d.hold=maxf(d.hold-dt,0.)
		d.open=move_toward(d.open,1. if d.hold>0. else 0.,dt*2.64)
		if i>=portals.instance_count:continue
		portals.set_instance_transform(i,Transform3D(d.axes,d.threshold))
		for side in 2:
			var offset := d.normal*.419+d.axes.x*((side*2-1)*(.375+d.open*.69))
			panels.set_instance_transform(i*2+side,Transform3D(d.axes,d.threshold+offset))
		i+=1
	portals.visible_instance_count=i
	panels.visible_instance_count=i*2

func begin() -> void:
	phone.visible=false
	counts.fill(0)
	drawn=0
	used=0
	changed=false

func person(p,player: Vector3) -> void:
	var outfit: int=p.style if player.distance_squared_to(p.position)<55.*55. else Model.COUNT
	var mm := clothes[outfit]
	var scale3 := Vector3(p.height*p.width,p.height,p.height)
	var axes := Basis(Vector3.UP,p.yaw)
	var loc: Vector3=p.position
	var feet := loc+Vector3.UP*.018
	var shadow_size := Vector3(.72,1.,.61+p.down*1.3)
	if p.rig and p.down>.12:
		var spine: Vector3=p.rig.bones[0].basis.y
		axes=Basis(Vector3.UP,atan2(spine.x,spine.z))
	shadows.set_instance_transform(drawn,Transform3D(axes*Basis.from_scale(shadow_size),feet))
	var i := counts[outfit]
	var rig: FallRig=p.rig
	if rig:
		if rows[used]!=rig.get_instance_id() or rig.dirty:
			rig.write_pose(poses,used)
			rows[used]=rig.get_instance_id()
			changed=true
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*p.height),rig.origin))
		mm.set_instance_custom_data(i,Color(p.width,0.,-float(used+1),p.dye))
		used+=1
	else:
		mm.set_instance_transform(i,Transform3D(axes*Basis.from_scale(scale3),loc))
		mm.set_instance_custom_data(i,Color(p.phase,p.stride,2. if p.talking else float(not p.reporting.is_empty()),p.dye))
		if not p.reporting.is_empty():
			phone.visible=true
			phone.transform=Transform3D(axes*Basis(Vector3.RIGHT,.32),loc+axes*(Vector3(.11,1.567,-.039)*scale3))
	counts[outfit]+=1
	drawn+=1

func finish() -> void:
	if changed:palette.update(poses)
	for i in clothes.size():
		clothes[i].visible_instance_count=counts[i]
	shadows.visible_instance_count=drawn
