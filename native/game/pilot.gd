extends Node3D

# The joint hierarchy also supplies the downed combat hit boxes.
var torso: Node3D
var head: Node3D
var arms: Array[Node3D]=[]
var elbows: Array[Node3D]=[]
var legs: Array[Node3D]=[]
var knees: Array[Node3D]=[]
var feet: Array[Node3D]=[]
var jets: Array[MeshInstance3D]=[]
var contacts: Array[Decal]=[]
var phase := 0.
var gait := 0.
var hover := 0.
var lean := 0.
var thrust := 0.
var action := 0.
var clock := 0.
var punch_age := 1.
var leading := 0

func jab() -> void:
	leading=1-leading
	punch_age=0.

func extension() -> float:
	return smoothstep(.025,.143,punch_age)*(1.-smoothstep(.165,.384,punch_age))

func setup() -> void:
	var suit := preload("res://game/flight_suit.gd").new()
	torso=suit.joint(self,Vector3.UP*.96)
	head=suit.joint(torso,Vector3.UP*.582)
	suit.chest(torso)
	suit.helmet(head)
	for side: float in [-1.,1.]:
		var arm := suit.joint(torso,Vector3(.257*side,.434,0.))
		var fore := suit.joint(arm,Vector3(0,-.32,0))
		var thigh := suit.joint(torso,Vector3(.107*side,0,0))
		var shin := suit.joint(thigh,Vector3(0,-.424,0))
		var foot := suit.joint(shin,Vector3(0,-.414,0))
		suit.arm(arm,fore,side)
		suit.leg(thigh,shin,foot,side)
		arms.append(arm)
		elbows.append(fore)
		legs.append(thigh)
		knees.append(shin)
		feet.append(foot)
		jets.append(suit.nozzle(torso,side))
	suit.finish()
	_setup_contacts()
	hide()

# Small, height-faded contact shadows hold hands and boots on the actual
# supporting surface, including narrow bridge spans and damaged roofs.
func _setup_contacts() -> void:
	var spot := GradientTexture2D.new()
	spot.gradient=Gradient.new()
	spot.gradient.colors=PackedColorArray([Color.BLACK,Color(0.,0.,0.,0.)])
	spot.gradient.interpolation_mode=Gradient.GRADIENT_INTERPOLATE_CUBIC
	spot.width=64
	spot.height=64
	spot.fill=GradientTexture2D.FILL_RADIAL
	spot.fill_from=Vector2(.5,.5)
	spot.fill_to=Vector2(1.,.5)
	for i in 7:
		var shade := Decal.new()
		shade.texture_albedo=spot
		shade.normal_fade=.55
		shade.size=Vector3(1.,.21,1.48) if i==6 else Vector3(.48,.18,.60)
		shade.hide()
		add_child(shade)
		contacts.append(shade)

func _shadow(index: int, point: Vector3, normal: Vector3, lift: float) -> void:
	var shade := contacts[index]
	var height := point.dot(normal)
	var weight := 1.-smoothstep(lift,lift+.26,height)
	shade.visible=weight>.01
	if not shade.visible:return
	shade.position=point-normal*height
	shade.basis=Basis(Quaternion(Vector3.UP,normal))
	shade.modulate=Color(1.,1.,1.,weight*(.52 if index==6 else .68))

func contact_shadows(body: CharacterBody3D, grounded: bool, down: bool) -> void:
	if not visible:return
	if not grounded:
		for shade in contacts:shade.hide()
		return
	var normal := basis.transposed()*body.get_floor_normal()
	for i in 2:
		_shadow(i,to_local(feet[i].to_global(Vector3(0.,-.058,-.054))),normal,.085)
		if down:
			_shadow(i+2,to_local(knees[i].global_position),normal,.115)
			_shadow(i+4,to_local(elbows[i].to_global(Vector3.DOWN*.348)),normal,.08)
	if down:
		_shadow(6,torso.transform*Vector3.UP*.21,normal,.25)
	else:
		for i in range(2,7):contacts[i].hide()

func stand() -> void:
	punch_age=1.
	torso.position=Vector3.UP*.96
	torso.basis=Basis.IDENTITY
	head.basis=Basis.IDENTITY
	for i in 2:
		for limb in [arms[i],elbows[i],legs[i],knees[i],feet[i]]:
			limb.basis=Basis.IDENTITY
	hover=0.
	lean=0.
	gait=0.
	thrust=0.
	action=0.

func animate(dt: float, heading: float, pitch: float, velocity: Vector3, flying: bool, swimming: bool, grounded: bool, since_impact: float) -> void:
	rotation=Vector3(0,heading,0)
	clock+=dt
	punch_age+=dt
	var local := velocity.rotated(Vector3.UP,-heading)
	var horizontal := Vector2(local.x,local.z).length()
	var ease := 1.-exp(-dt*14.)
	var bob := sin(clock*2.89)
	var stride := clampf(horizontal/6.,0.,1.) if grounded and not swimming and not flying else 0.
	gait=lerpf(gait,stride,ease)
	phase+=dt*minf(18.,horizontal*1.91)
	hover=lerpf(hover,1. if flying else 0.,ease)
	thrust=lerpf(thrust,smoothstep(23.,152.,velocity.length()) if flying else 0.,ease)
	lean=lerpf(lean,clampf(-local.z/58.,-.43,1.) if flying else 0.,ease)
	var dip := (1.-smoothstep(0.,.29,since_impact))*.17
	var rise := .96+hover*(.028+bob*.037)+gait*(absf(cos(phase))*.052-.054)
	if swimming:rise=.276+.036*bob
	torso.position.y=rise
	torso.rotation=Vector3(-.096*gait-.09*hover-lean*(.45+.47*thrust)+dip,0.,-.143*clampf(local.x/51.,-1.,1.))
	head.rotation.x=clampf(pitch*.59-torso.rotation.x,-.45,.86)
	var falling := smoothstep(11.,29.,-velocity.y) if not flying and not swimming and not grounded else 0.
	if falling>0.:
		torso.rotation.x-=falling*.24
		head.rotation.x=lerpf(head.rotation.x,-.29,falling)
	action=move_toward(action,0.,dt*3.7)
	var punch := extension()
	var guard := smoothstep(0.,.08,punch_age)*(1.-smoothstep(.26,.43,punch_age))
	torso.rotation.y+=(1. if leading==1 else -1.)*.42*punch
	torso.rotation.x-=.22*punch
	for i in 2:
		var s := i*2.-1.
		var wave := sin(phase)*s
		var lift := maxf(0.,cos(phase)*s)*gait
		var airborne := .5 if not grounded and not flying else 0.
		var swing := wave*gait*clampf(-local.z/7.,-1.,1.)
		var side_step := wave*gait*clampf(local.x/7.,-1.,1.)
		legs[i].rotation=Vector3(.68*swing+.18*lift+hover*(.17*s+.095)+airborne*(.55+.37*s),0.,.055*s+side_step*.42)
		knees[i].rotation.x=-.65*lift-hover*(.33+.16*s+.06*bob)-airborne*.93
		feet[i].rotation.x=-.29*swing+.23*lift-.23*hover
		var reach := action if i==1 else 0.
		arms[i].rotation=Vector3(-.096-.54*swing-.24*hover+1.39*reach,0.,s*(.118+hover*(.31-.09*lean+.046*bob)))
		elbows[i].rotation.x=.24+.57*gait+.195*hover+.13*reach
		if falling>0.:
			var curl := sin(clock*8.3+s)
			arms[i].rotation.z+=s*falling*(.91+.21*curl)
			arms[i].rotation.x+=falling*(.61-.21*curl)
			elbows[i].rotation.x+=falling*.38
			legs[i].rotation.x+=falling*(.13+.19*curl)
			knees[i].rotation.x-=falling*(.16+.21*curl)
		if swimming:
			arms[i].rotation=Vector3(.45+.69*sin(clock*3.2+s*1.57),0.,s*1.07)
			legs[i].rotation.x=-.54+.28*s*sin(clock*4.)
		if guard>0.:
			var extend := punch if i==leading else 0.
			arms[i].rotation=arms[i].rotation.lerp(Vector3(.49+extend*(1.23+pitch*.69),0.,s*(.22-.12*extend)),guard)
			elbows[i].rotation.x=lerpf(elbows[i].rotation.x,1.91-1.8*extend,guard)
		var jet := jets[i]
		jet.visible=flying
		if flying:
			var length := (.252+.227*absf(lean)+.75*thrust)*(.98+.09*sin(clock*33.+s))
			jet.rotation.x=-.33
			jet.scale=Vector3(1.,length,1.)
			jet.position=Vector3(s*.159,.104,.199)+Vector3.DOWN.rotated(Vector3.RIGHT,-.33)*length*.5
