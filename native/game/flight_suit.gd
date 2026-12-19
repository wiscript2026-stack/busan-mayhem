extends RefCounted

# Make one indexed mesh per moving joint. Sections are in metres, relative
# to that joint. Each ring specifies height, X/Z radii and fore-aft offset.
const FABRIC := Color("#182433")
const COAL := Color("#0d1621")
const ARMOUR := Color("#394c62")
const TRIM := Color("#8fa4af")
const AMBER := Color("#ffab15")
const IVORY := Color("#dee5df")
const VISOR := Color("#124362")
const LAMP := Color("#45e4ff")

var tools := {}
var material := ShaderMaterial.new()
var flame := ShaderMaterial.new()

func joint(parent: Node3D, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position=at
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	tools[pivot]=st
	return pivot

func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var flip := normal.dot(outward)<0.
	st.set_normal(-normal if flip else normal)
	st.add_vertex(a)
	st.add_vertex(c if flip else b)
	st.add_vertex(b if flip else c)

func shell(pivot: Node3D, tint: Color, rings: Array, finish := 1, x := 0., exponent := .71) -> void:
	var st: SurfaceTool=tools[pivot]
	st.set_color(tint.srgb_to_linear())
	st.set_uv(Vector2(finish,0))
	var previous := PackedVector3Array()
	for i in rings.size():
		var r: Array=rings[i]
		var center := Vector3(x,r[0],r[3])
		var current := PackedVector3Array()
		for j in 16:
			var angle := j*TAU/16.
			var u := sin(angle)
			var v := cos(angle)
			current.append(center+Vector3(signf(u)*pow(absf(u),exponent)*r[1],0.,signf(v)*pow(absf(v),exponent)*r[2]))
		for j in 16:
			var k := (j+1)%16
			if i==0 or i==rings.size()-1:
				_face(st,center,current[j],current[k],Vector3.DOWN if i==0 else Vector3.UP)
			if i==0:continue
			var out := current[k]+current[j]-center*2.
			_face(st,previous[j],previous[k],current[k],out)
			_face(st,previous[j],current[k],current[j],out)
		previous=current

func panel(pivot: Node3D, at: Vector3, size: Vector3, tint: Color, finish := 1, tilt := 0.) -> void:
	var st: SurfaceTool=tools[pivot]
	st.set_color(tint.srgb_to_linear())
	st.set_uv(Vector2(finish,0))
	var basis := Basis(Vector3.BACK,tilt)
	var axes := [basis.x*size.x*.5,basis.y*size.y*.5,basis.z*size.z*.5]
	for j in 3:
		var x: Vector3=axes[(j+1)%3]
		var y: Vector3=axes[(j+2)%3]
		for s in [-1,1]:
			var normal: Vector3=axes[j]*s
			var p := at+normal
			_face(st,p-x-y,p+x-y,p+x+y,normal)
			_face(st,p-x-y,p+x+y,p-x+y,normal)

func helmet(head: Node3D) -> void:
	shell(head,COAL,[[-.064,.076,.076,0],[.012,.089,.087,0],[.05,.085,.086,0]],0)
	shell(head,ARMOUR,[[.012,.086,.117,-.023],[.088,.131,.15,-.008],[.188,.129,.153,-.002],[.239,.099,.121,.005],[.26,.051,.067,.005]])
	shell(head,VISOR,[[.072,.108,.119,-.05],[.14,.138,.151,-.051],[.181,.134,.135,-.04]],2)
	shell(head,AMBER,[[.177,.132,.158,-.018],[.196,.131,.161,-.016],[.236,.102,.128,-.007],[.262,.053,.072,0]],4)
	for s: float in [-1.,1.]:
		panel(head,Vector3(.131*s,.103,.013),Vector3(.036,.126,.102),COAL,1,.13*s)
		panel(head,Vector3(.148*s,.115,.024),Vector3(.019,.076,.071),TRIM,2)
		panel(head,Vector3(.119*s,.083,.087),Vector3(.034,.095,.046),AMBER,4)
	panel(head,Vector3(0,.111,.143),Vector3(.179,.064,.029),COAL)
	panel(head,Vector3(0,.123,.16),Vector3(.113,.013,.009),LAMP,3)
	panel(head,Vector3(0,.224,.135),Vector3(.04,.042,.02),COAL)

func chest(torso: Node3D) -> void:
	shell(torso,FABRIC,[[-.1,.127,.122,.011],[.009,.171,.125,.002],[.152,.142,.106,0],[.32,.204,.143,-.008],[.453,.222,.134,0],[.52,.169,.099,0],[.565,.091,.08,0]],0)
	shell(torso,ARMOUR,[[.214,.169,.12,.002],[.324,.221,.149,-.007],[.457,.229,.139,.002],[.525,.159,.113,0]])
	shell(torso,COAL,[[.026,.178,.131,.004],[.102,.17,.128,.003]],0)
	shell(torso,TRIM,[[.073,.177,.132,.004],[.088,.176,.131,.004]],2)
	shell(torso,COAL,[[.493,.163,.126,.005],[.541,.139,.128,0],[.577,.116,.112,0]])
	shell(torso,AMBER,[[.55,.135,.127,0],[.566,.124,.122,0]],4)
	# Dorsal plate, recessed equipment bays and a twin chevron.
	shell(torso,COAL,[[.127,.11,.064,.147],[.24,.151,.086,.145],[.475,.174,.079,.146],[.511,.132,.058,.135]])
	shell(torso,ARMOUR,[[.19,.076,.046,.189],[.412,.118,.045,.202],[.485,.094,.046,.178]])
	for h in [.229,.254,.279]:
		panel(torso,Vector3(0,h,.241),Vector3(.122,.013,.016),COAL)
	for s: float in [-1.,1.]:
		panel(torso,Vector3(.052*s,.387,.249),Vector3(.116,.04,.018),AMBER,4,s*.431)
		panel(torso,Vector3(.041*s,.334,.248),Vector3(.094,.017,.014),IVORY,4,s*.431)
		panel(torso,Vector3(.087*s,.409,-.147),Vector3(.19,.041,.027),AMBER,4,s*.32)
		panel(torso,Vector3(.174*s,.083,.026),Vector3(.063,.109,.136),ARMOUR)
		var x := s*.159
		shell(torso,COAL,[[.091,.047,.047,.197],[.175,.068,.067,.19],[.419,.068,.075,.162],[.461,.046,.05,.158]],1,x)
		shell(torso,TRIM,[[.117,.063,.062,.197],[.151,.07,.071,.193]],2,x)
		shell(torso,ARMOUR,[[.212,.065,.07,.186],[.354,.077,.081,.174],[.449,.067,.064,.161]],1,x)
		shell(torso,AMBER,[[.348,.079,.082,.175],[.392,.075,.078,.169]],4,x)
		shell(torso,LAMP,[[.094,.051,.051,.198],[.113,.059,.058,.198]],3,x)
		panel(torso,Vector3(x,.281,.254),Vector3(.05,.102,.014),COAL)
		panel(torso,Vector3(x,.289,.264),Vector3(.014,.063,.009),LAMP,3)

func arm(upper: Node3D, fore: Node3D, s: float) -> void:
	shell(upper,FABRIC,[[-.345,.063,.068,0],[-.195,.083,.088,0],[-.091,.089,.103,0],[.025,.084,.081,0]],0)
	shell(upper,AMBER,[[-.122,.093,.113,.004],[-.025,.108,.127,0],[.054,.09,.104,0],[.073,.056,.07,0]],4)
	shell(upper,COAL,[[-.158,.089,.096,0],[-.119,.096,.114,.003]],1)
	panel(upper,Vector3(s*.018,-.062,.123),Vector3(.066,.026,.01),COAL,1,s*.34)
	shell(fore,COAL,[[-.278,.056,.061,0],[-.089,.076,.082,0],[.055,.061,.066,.008]],0)
	shell(fore,ARMOUR,[[-.254,.062,.068,0],[-.095,.084,.094,0],[-.037,.08,.082,0]])
	shell(fore,AMBER,[[-.229,.067,.073,0],[-.194,.07,.08,0]],4)
	shell(fore,COAL,[[-.397,.043,.046,-.021],[-.362,.062,.071,-.022],[-.288,.051,.062,-.009],[-.25,.05,.06,0]],0)
	panel(fore,Vector3(0,-.129,.091),Vector3(.044,.057,.012),TRIM)

func leg(thigh: Node3D, shin: Node3D, foot: Node3D, s: float) -> void:
	shell(thigh,FABRIC,[[-.447,.077,.089,-.013],[-.282,.093,.121,0],[-.131,.113,.134,.005],[.025,.102,.109,0]],0)
	shell(thigh,ARMOUR,[[-.321,.086,.094,-.018],[-.161,.116,.113,-.028],[-.092,.111,.108,-.024]])
	panel(thigh,Vector3(s*.1,-.187,.022),Vector3(.053,.188,.131),COAL,1,-s*.05)
	panel(thigh,Vector3(s*.098,-.139,.091),Vector3(.057,.035,.019),AMBER,4)
	shell(shin,COAL,[[-.397,.065,.082,0],[-.23,.078,.088,.021],[-.095,.087,.103,.015],[.057,.083,.081,0]],0)
	shell(shin,ARMOUR,[[-.341,.071,.08,0],[-.146,.089,.113,.007],[-.076,.089,.105,.009]])
	shell(shin,AMBER,[[-.299,.075,.091,.005],[-.266,.08,.096,.005]],4)
	panel(shin,Vector3(0,-.166,.114),Vector3(.06,.123,.024),COAL)
	panel(shin,Vector3(0,-.156,.127),Vector3(.023,.058,.008),TRIM)
	shell(foot,COAL,[[-.121,.083,.161,-.054],[-.063,.087,.16,-.056],[.016,.08,.128,-.029],[.069,.068,.089,0]],0)
	shell(foot,ARMOUR,[[-.103,.085,.165,-.056],[-.075,.089,.161,-.055]])
	panel(foot,Vector3(0,-.044,.102),Vector3(.118,.027,.017),AMBER,4)

func nozzle(parent: Node3D, side: float) -> MeshInstance3D:
	var jet := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.radial_segments=12
	mesh.rings=5
	mesh.height=1.
	mesh.top_radius=.049
	mesh.bottom_radius=.005
	jet.mesh=mesh
	jet.material_override=flame
	jet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(jet)
	jet.position=Vector3(side*.159,.107,.198)
	return jet

func finish() -> void:
	material.shader=preload("res://materials/suit.gdshader")
	flame.shader=preload("res://materials/thrust.gdshader")
	for pivot: Node3D in tools:
		var st: SurfaceTool=tools[pivot]
		st.index()
		var mesh := MeshInstance3D.new()
		mesh.mesh=st.commit()
		mesh.material_override=material
		pivot.add_child(mesh)
	tools.clear()
