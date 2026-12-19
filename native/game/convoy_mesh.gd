extends "res://game/vehicles.gd"

# Vehicle origin at road level. Local +X drives forward, +Z is the right side.
# Rigid panels are merged, leaving only doors, wheels, turret and gun animated.
const BLUE := Color("#0755bc")
const YELLOW := Color("#ffcb27")
const IVORY := Color("#f2f4ee")
const BLACK := Color("#22282c")
const GREY := Color("#444c51")
const OLIVE := Color("#697449")
const GREEN := Color("#414932")
const SAND := Color("#c3b580")
const RED := Color("#ff341b")
const LENS_BLUE := Color("#147cff")
const FONT = preload("res://art/Korean.ttf")

var skin := ShaderMaterial.new()
var root := Node3D.new()
var doors: Array[Node3D]=[]
var wheels: Array[Node3D]=[]
var signs: Array[Label3D]=[]
var lights: Array[OmniLight3D]=[]
var turret: Node3D
var gun: Node3D
var role := 0

func _begin() -> void:
	st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func _mount(parent: Node3D, at := Vector3.ZERO) -> MeshInstance3D:
	st.index()
	var part := MeshInstance3D.new()
	part.mesh=st.commit()
	part.material_override=skin
	part.position=at
	parent.add_child(part)
	return part

func _box(p: Vector3, size: Vector3, color: Color, finish := 0, basis := Basis.IDENTITY) -> void:
	st.set_color(color.srgb_to_linear())
	var m := basis*Basis.from_scale(size*.5)
	for i in 3:
		var a := m[(i+1)%3]
		var b := m[(i+2)%3]
		for side: float in [1.,-1.]:
			var normal := m[i]*side
			var q := p+normal
			_quad(q-a-b,q+a-b,q+a+b,q-a+b,normal,finish)

func _tube(a: Vector3, b: Vector3, radius: float, color: Color, finish := 0, count := 14) -> void:
	st.set_color(color.srgb_to_linear())
	var axis := a.direction_to(b)
	var tangent := axis.cross(Vector3.UP if absf(axis.y)<.97 else Vector3.RIGHT).normalized()*radius
	for i in count:
		var u := tangent.rotated(axis,TAU*i/count)
		var v := tangent.rotated(axis,TAU*(i+1)/count)
		_quad(a+u,b+u,b+v,a+v,u+v,finish)
		_quad(b+u,b+v,b,b,axis,finish)
		_quad(a+u,a+v,a,a,-axis,finish)

func _word(parent: Node3D, words: String, p: Vector3, angle: float, height: float, color: Color) -> void:
	var signboard := Label3D.new()
	signboard.text=words
	signboard.font=FONT
	signboard.font_size=30
	signboard.pixel_size=height/30.
	signboard.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	signboard.outline_size=0
	signboard.modulate=color
	signboard.position=p
	signboard.rotation.y=angle
	signboard.double_sided=false
	signboard.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(signboard)
	signs.append(signboard)

func _car() -> void:
	_begin()
	st.set_color(IVORY.srgb_to_linear())
	_loft([_ring(.2,-2.,1.96,.81,.2),_ring(.35,-2.19,2.23,.92,.19),
		_ring(.78,-2.2,2.21,.952,.19),_ring(.984,-2.08,1.99,.89,.21),
		_ring(1.02,-1.76,1.32,.87,.13),_ring(1.51,-1.02,.62,.706,.096),
		_ring(1.56,-.97,.58,.68,.13)],[TRIM,PAINT,PAINT,PAINT,GLASS,PAINT])
	for s: float in [-1.,1.]:
		_wheel(1.39,s,.347)
		_wheel(-1.39,s,.347)
		_box(Vector3(-.82,.702,.951*s),Vector3(.98,.29,.032),BLUE)
		_box(Vector3(-.82,.867,.937*s),Vector3(.98,.048,.038),YELLOW)
		_box(Vector3(-.35,1.255,.804*s),Vector3(.069,.54,.05),BLACK,3,Basis(Vector3.RIGHT,-s*.32))
		_box(Vector3(-1.071,.912,.932*s),Vector3(.19,.037,.046),GREY,4)
		_box(Vector3(2.213,.746,.54*s),Vector3(.052,.186,.481),BLACK)
		_box(Vector3(2.243,.746,.54*s),Vector3(.026,.114,.412),IVORY,6)
		_box(Vector3(2.247,.746,.732*s),Vector3(.026,.114,.053),YELLOW,8)
		_box(Vector3(-2.199,.749,.543*s),Vector3(.044,.126,.434),RED,7)
		_box(Vector3(-.16,1.718,.381*s),Vector3(.317,.137,.656),RED if s>0. else LENS_BLUE,9 if s>0. else 10)
		_box(Vector3(.02,.382,s*.92),Vector3(1.91,.067,.065),GREY)
		_word(root,"POLICE",Vector3(-.835,.699,.979*s),0. if s>0. else PI,.181,IVORY)
		var light := OmniLight3D.new()
		light.position=Vector3(-.16,1.854,.53*s)
		light.light_color=Color.RED if s>0. else Color.DODGER_BLUE
		light.omni_range=6.6
		root.add_child(light)
		lights.append(light)
	_box(Vector3(-.16,1.61,0),Vector3(.36,.085,1.49),BLACK)
	_box(Vector3(-.16,1.71,0),Vector3(.28,.137,.124),IVORY,6)
	_box(Vector3(2.214,.61,0),Vector3(.055,.279,.735),BLACK)
	_box(Vector3(2.247,.713,0),Vector3(.023,.039,.523),GREY,4)
	_box(Vector3(2.213,.425,0),Vector3(.069,.082,1.654),BLACK)
	_box(Vector3(2.245,.536,0),Vector3(.025,.107,.444),IVORY)
	_box(Vector3(-2.2,.622,0),Vector3(.038,.135,.448),IVORY)
	_box(Vector3(1.63,1.009,0),Vector3(.6,.017,.81),BLUE,0,Basis(Vector3.BACK,-.047))
	_tube(Vector3(-.79,1.53,0),Vector3(-.97,1.975,0),.014,BLACK)
	_mount(root)
	for s: float in [-1.,1.]:
		_begin()
		_box(Vector3(-.61,.71,0),Vector3(1.207,.58,.059),IVORY)
		_box(Vector3(-.61,.701,.038*s),Vector3(1.212,.294,.02),BLUE)
		_box(Vector3(-.61,.87,.039*s),Vector3(1.212,.053,.022),YELLOW)
		_box(Vector3(-.61,1.224,-.099*s),Vector3(1.132,.482,.035),BLACK,1,Basis(Vector3.RIGHT,-s*.335))
		_box(Vector3(-1.18,1.23,-.09*s),Vector3(.05,.528,.046),BLACK,3,Basis(Vector3.RIGHT,-s*.335))
		_box(Vector3(-.134,1.035,.11*s),Vector3(.188,.102,.207),BLACK)
		_box(Vector3(-1.,.924,.04*s),Vector3(.2,.032,.062),GREY,4)
		var door := _mount(root,Vector3(.89,0,.956*s))
		_word(door,"경 찰",Vector3(-.608,.703,.058*s),0. if s>0. else PI,.251,IVORY)
		doors.append(door)

func _tyre(x: float, s: float, tank: bool) -> void:
	_begin()
	var r := .411 if tank else .57
	_tube(Vector3(0,0,-.216*s),Vector3(0,0,.204*s),r,BLACK,RUBBER,18)
	_tube(Vector3(0,0,.202*s),Vector3(0,0,.227*s),r*.73,OLIVE)
	_tube(Vector3(0,0,.226*s),Vector3(0,0,.244*s),r*.45,GREEN)
	_tube(Vector3(0,0,.241*s),Vector3(0,0,.27*s),r*.22,OLIVE)
	for j in 8:
		var a := TAU*j/8.
		_box(Vector3(cos(a)*r*.56,sin(a)*r*.56,.238*s),Vector3(.042,.042,.031),SAND)
	if not tank:
		for j in 24:
			var a := TAU*j/24.
			_box(Vector3(cos(a)*r,sin(a)*r,0),Vector3(.044,.085,.451),BLACK,2,Basis(Vector3.BACK,a))
	wheels.append(_mount(root,Vector3(x,r+.036,(1.439 if tank else 1.276)*s)))

func _armor(tank: bool) -> void:
	_begin()
	st.set_color(OLIVE.srgb_to_linear())
	if tank:
		_loft([_ring(.34,-2.97,2.91,1.21,.22),_ring(1.08,-3.48,3.56,1.57,.26),
			_ring(1.48,-3.43,2.28,1.49,.25)],[PAINT,PAINT])
	else:
		_loft([_ring(.412,-2.97,2.59,1.135,.19),_ring(1.19,-3.21,3.44,1.413,.31),
			_ring(1.515,-3.174,3.31,1.404,.28),_ring(2.25,-3.06,1.58,1.143,.284)],[PAINT,PAINT,PAINT])
	var width := 1.74 if tank else 1.483
	for s: float in [-1.,1.]:
		if tank:
			_box(Vector3(-.04,.545,1.321*s),Vector3(5.75,1.014,.264),BLACK,2)
			for j in 41:
				_box(Vector3(-3.0+j*.15,.092,1.448*s),Vector3(.131,.147,.61),GREY,3)
			for end: float in [-1.,1.]:
				_box(Vector3(3.097*end,.514,1.449*s),Vector3(.731,.704,.549),BLACK,3,Basis(Vector3.BACK,end*.64))
			for j in 9:
				_box(Vector3(-2.925+j*.718,1.081,1.623*s),Vector3(.689,.64,.187),OLIVE)
				_box(Vector3(-2.925+j*.718,1.27,1.722*s),Vector3(.537,.049,.024),GREEN)
		else:
			for j in 4:
				_box(Vector3(-2.25+j*1.08,1.6,1.382*s),Vector3(.98,.49,.104),OLIVE,0,Basis(Vector3.RIGHT,-s*.307))
				_box(Vector3(-2.25+j*1.08,1.991,1.276*s),Vector3(.401,.142,.083),BLACK,1)
			_box(Vector3(2.19,2.02,.548*s),Vector3(1.046,.061,.843),BLACK,1,Basis(Vector3.BACK,-.404))
			_box(Vector3(1.781,1.782,1.282*s),Vector3(.761,.258,.127),BLACK,1)
		_box(Vector3(-.02,1.204,s*(width-.22)),Vector3(6.73,.113,.57),GREEN)
		_box(Vector3(3.396,1.201,s*1.12),Vector3(.17,.207,.386),BLACK)
		_box(Vector3(3.493,1.218,s*1.12),Vector3(.055,.125,.24),IVORY,6)
		_box(Vector3(-3.361,1.25,s*1.13),Vector3(.11,.116,.255),RED,7)
		_box(Vector3(-3.284,1.19,s*1.12),Vector3(.266,.338,.381),GREEN)
		_tube(Vector3(-2.64,1.2,s*.91),Vector3(-2.85,3.46,s*.91),.016,BLACK)
	if tank:
		for i in 12:_box(Vector3(-3.16+i*.096,1.5,0),Vector3(.061,.05,1.87),BLACK)
	else:
		_box(Vector3(-3.193,1.411,0),Vector3(.082,1.662,1.64),BLACK)
		_tube(Vector3(.19,2.226,0),Vector3(.19,2.384,0),.65,GREEN)
		_tube(Vector3(.19,2.376,0),Vector3(.19,2.49,0),.513,OLIVE)
		_box(Vector3(.365,2.589,0),Vector3(.484,.223,.51),GREEN)
		_box(Vector3(.624,2.591,0),Vector3(.055,.112,.336),BLACK,1)
	_mount(root)
	for s: float in [-1.,1.]:
		if tank:
			for j in 7:_tyre(-2.58+j*.86,s,true)
		else:
			for x: float in [-2.33,-.97,.865,2.275]:_tyre(x,s,false)
	if tank:_turret()
	else:
		_begin()
		_box(Vector3(0,.794,0),Vector3(.125,1.605,1.732),OLIVE)
		for j in 5:_box(Vector3(-.077,.23+j*.26,0),Vector3(.061,.071,1.446),GREEN)
		doors.append(_mount(root,Vector3(-3.32,.579,0)))
		_word(root,"03",Vector3(-1.202,1.544,1.467),0.,.284,IVORY)

func _turret() -> void:
	_begin()
	_tube(Vector3(0,-.2,0),Vector3(0,.113,0),1.256,GREEN)
	st.set_color(OLIVE.srgb_to_linear())
	_loft([_ring(.048,-1.831,1.283,1.019,.205),_ring(.358,-1.971,1.656,1.363,.54),
		_ring(.979,-1.798,1.086,1.103,.383)],[PAINT,PAINT])
	_tube(Vector3(-.43,.904,.454),Vector3(-.43,1.134,.454),.439,GREEN)
	_tube(Vector3(-.43,1.134,.454),Vector3(-.43,1.193,.454),.396,OLIVE)
	_box(Vector3(.07,1.099,-.537),Vector3(.592,.295,.461),GREEN)
	_box(Vector3(.371,1.126,-.537),Vector3(.033,.137,.305),BLACK,1)
	for s: float in [-1.,1.]:
		_box(Vector3(-1.38,.555,1.254*s),Vector3(1.014,.482,.274),GREEN)
		for j in 4:_tube(Vector3(.18+j*.169,.385,s*1.229),Vector3(.393+j*.169,.697,s*1.416),.074,BLACK)
	turret=_mount(root,Vector3(.165,1.595,0))
	_begin()
	_box(Vector3(.11,0,0),Vector3(.687,.549,.69),GREEN)
	_tube(Vector3(.25,0,0),Vector3(1.26,0,0),.205,OLIVE)
	_tube(Vector3(1.26,0,0),Vector3(4.452,0,0),.123,GREEN)
	_tube(Vector3(1.65,0,0),Vector3(2.1,0,0),.172,OLIVE)
	_tube(Vector3(4.271,0,0),Vector3(4.6,0,0),.151,BLACK)
	_tube(Vector3(4.6,0,0),Vector3(4.615,0,0),.096,BLACK,3)
	gun=_mount(turret,Vector3(1.266,.494,0))

func build(parent: Node3D, kind: int, height: float) -> void:
	role=kind
	skin.shader=preload("res://materials/convoy.gdshader")
	skin.set_shader_parameter("military",role>0)
	parent.add_child(root)
	root.position.y=-height*.5
	if role==0:_car()
	else:_armor(role==2)
	var contact := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(6.,3.) if role==0 else Vector2(9.7,4.9)
	contact.mesh=plane
	var mat := ShaderMaterial.new()
	mat.shader=preload("res://materials/foot_shadow.gdshader")
	contact.material_override=mat
	contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(contact)

func update(clock: float, travel: float, open: float, hurt: float, crashed: bool) -> void:
	skin.set_shader_parameter("clock",clock)
	skin.set_shader_parameter("hit",hurt)
	skin.set_shader_parameter("wreck",float(crashed))
	for signboard in signs:signboard.visible=not crashed
	for light in lights:
		light.visible=not crashed
		light.light_energy=4.8 if (fmod(clock*3.8,1.)<.5)==(light==lights[0]) else .02
	for wheel in wheels:wheel.rotation.z=-travel/(.411 if role==2 else .57)
	if role==0:
		doors[0].rotation.y=-open*1.118
		doors[1].rotation.y=open*1.118
	elif role==1:doors[0].rotation.z=open*1.886
