extends RefCounted

# All targets are in the pilot's local fall frame, with -Z forward.
# Only joint rotations change. The suit's original link lengths are retained.
var frame := Basis.IDENTITY
var face_down := true
var side := 1.
var strength := 0.
var slam := false
var turn := 0.
var last_yaw := 0.
var initial_root := Transform3D.IDENTITY
var initial_head := Basis.IDENTITY
var initial_hands: Array[Vector3] = []
var initial_feet: Array[Vector3] = []
var initial_elbows: Array[Vector3] = []
var initial_knees: Array[Vector3] = []
var initial_boots: Array[Basis] = []

func capture(p, heading: float, push: Vector3, power: float, hard_landing := false) -> void:
	strength=power
	slam=hard_landing
	var dir := push.slide(Vector3.UP).normalized()
	var ahead := Vector3.FORWARD.rotated(Vector3.UP,heading)
	if dir.is_zero_approx():dir=ahead
	var local := dir.rotated(Vector3.UP,-heading)
	face_down=local.z<-.05
	side=1. if local.x>=0. else -1.
	var front := dir if face_down else -dir
	frame=Basis(front.cross(Vector3.UP),Vector3.UP,-front)
	last_yaw=heading
	turn=angle_difference(atan2(frame.z.x,frame.z.z),heading)
	# Re-enter from any current gait, airborne pose or half-finished rise.
	var into_frame := Transform3D(frame.transposed()*p.basis,Vector3.ZERO)
	initial_root=into_frame*p.torso.transform
	initial_head=p.head.basis
	initial_hands.clear()
	initial_feet.clear()
	initial_elbows.clear()
	initial_knees.clear()
	initial_boots.clear()
	for i in 2:
		var fore: Transform3D=initial_root*p.arms[i].transform*p.elbows[i].transform
		var knee: Transform3D=initial_root*p.legs[i].transform*p.knees[i].transform
		var boot: Transform3D=knee*p.feet[i].transform
		initial_hands.append(fore*Vector3.DOWN*.356)
		initial_feet.append(boot.origin)
		initial_boots.append(boot.basis)
		initial_elbows.append(fore.origin)
		initial_knees.append(knee.origin)

# Solve a two-link chain from its end point and a bend direction. Restrict
# the elbow/knee to the arc above the ground plane, even on a tilted deck.
func _limb(upper: Node3D, lower: Node3D, root: Transform3D, tip: Vector3, pole: Vector3, length: float, floor_y: float) -> Basis:
	var start := root*upper.position
	var a := lower.position.length()
	var reach := tip-start
	var axis := reach.normalized()
	if axis.is_zero_approx():axis=Vector3.DOWN
	var span := clampf(reach.length(),.155,a+length-.0001)
	var along := (a*a-length*length+span*span)/(2.*span)
	var radius := sqrt(maxf(.000001,a*a-along*along))
	var mid := start+axis*along
	var bend := pole.slide(axis).normalized()
	if bend.is_zero_approx():bend=Vector3.RIGHT.slide(axis).normalized()
	if bend.is_zero_approx():bend=Vector3.UP
	if mid.y+bend.y*radius<floor_y:
		var up := Vector3.UP.slide(axis)
		var slope := clampf((floor_y-mid.y)/maxf(.00001,radius*up.length()),-1.,1.)
		if up.length_squared()>.00001:
			up=up.normalized()
			var cross := axis.cross(up)
			if cross.dot(bend)<0.:cross=-cross
			bend=up*slope+cross*sqrt(1.-slope*slope)
	mid+=bend*radius
	var top := Basis(Quaternion(root.basis.y,(start-mid).normalized()))*root.basis
	var bottom := Basis(Quaternion(top.y,(mid-start-axis*span).normalized()))*top
	upper.basis=root.basis.transposed()*top
	lower.basis=top.transposed()*bottom
	return bottom

func draw(p, age: float, air: float, landed: float, rise: float, ground: Vector3, yaw: float, wet: bool) -> void:
	var enter := smoothstep(0.,.135 if slam else .21,age)
	var land := smoothstep(.105,.37,landed) if slam else smoothstep(0.,.32,landed)
	# The shoulder touches down later than the feet. Delay the rebound
	# until the suit actually meets the ground.
	var contact := maxf(0.,landed-(.31 if slam else .255))
	var rebound := sin(minf(contact/.41,1.)*TAU)*exp(-contact*6.)*(.32+.68*strength)
	var brace := smoothstep(0.,.33,rise)
	var gather := smoothstep(.26,.67,rise)
	var stand := smoothstep(.61,1.,rise)
	var forward := -1. if face_down else 1.
	var drift := smoothstep(.42,1.24,air)
	var flop := .63+.55*strength+.13*sin(minf(air*5.,PI))+.108*drift*sin(air*4.6)
	var roll := side*(.23+.29*strength)
	# Keep both plants on the slope while turning. Accumulate the angle
	# during the rise so a look across +/-PI cannot flip the whole body.
	if rise<=.46:turn=angle_difference(atan2(frame.z.x,frame.z.z),yaw)
	else:turn+=angle_difference(last_yaw,yaw)
	last_yaw=yaw
	var surface := Basis(Quaternion(Vector3.UP,ground)).slerp(Basis.IDENTITY,smoothstep(.75,1.,rise))
	p.basis=surface*Basis(Vector3.UP,turn*smoothstep(.46,1.,rise))*frame
	# A second impulse rolls an already prone torso without snapping upright.
	var low := clampf((.89-initial_root.origin.y)/.62,0.,1.)
	var hip := Vector3(0,lerpf(.93,.39,low),0)
	var pitch := forward*lerpf(flop,1.31,low)
	var twist := side*.21+.12*drift*sin(air*3.05)
	var bank := roll*forward
	if slam:
		# Buckle on the planted boots before the hands and chest descend.
		hip=Vector3(side*.03,.507,-forward*.10)
		pitch=forward*(.71+strength*.19)
		bank*=.34
	var neck := Vector3(-pitch*.27,side*.19,0)
	# Absorb the landing through the hip and shoulder. The backpack holds
	# the supine pilot higher off the surface than a face-down landing.
	var floor_height := .19 if face_down else .244
	var height := lerpf(floor_height,.275,brace)
	height=lerpf(height,.515,gather)
	height=lerpf(height,.958,stand)
	hip=hip.lerp(Vector3(side*.054*(brace-stand),height+maxf(0.,rebound)*.088,-.092*(gather-stand)),land)
	var resting := forward*(1.50-.06*strength)
	resting=lerpf(resting,-1.03 if face_down else .52,brace)
	resting=lerpf(resting,-.53,gather)
	pitch=lerpf(pitch,resting*(1.-stand)-forward*rebound*.14,land)
	twist=lerpf(twist,side*(.082+.14*brace)*(1.-stand),land)
	bank=lerpf(bank,side*(.04+.11*(brace-gather))*(1.-stand),land)
	var chin := lerpf(.18 if face_down else -.19,.33 if face_down else -.4,brace)
	chin=lerpf(chin,.28,gather)
	neck=neck.lerp(Vector3(chin,side*.67*(1.-brace),-.08*side)*(1.-stand),land)
	if wet:
		hip.y=lerpf(.17,.276,rise)
		pitch=lerpf(.87,0.,rise)
		bank=side*.23*(1.-rise)
		neck.x=-.5*(1.-rise)
	var chest := Basis.from_euler(Vector3(pitch,twist,bank))
	var root := initial_root.interpolate_with(Transform3D(chest,hip),enter)
	p.torso.transform=root
	p.head.basis=initial_head.slerp(Basis.from_euler(neck),enter)
	for i in 2:
		var s := i*2.-1.
		var leading := s==side
		var curl := sin(minf(air*6.4,PI)+s*.46)+.51*drift*sin(air*6.1+s)
		var ankle := hip+chest*Vector3(s*.206,-.61-.094*curl,.12+s*.18)
		var wrist := hip+chest*Vector3(s*(.56+.12*curl),.23+s*.19,-.29+.16*curl)
		var boot := chest*Basis(Vector3.RIGHT,-.52+.18*curl)
		var knee_pole := chest*Vector3(s*.19,0.,-1.)
		var elbow_pole := chest*Vector3(s*.64,-.38,.67)
		if slam:
			ankle=Vector3(s*.16,.123,-.19 if leading else .117)
			wrist=Vector3(s*.38,.229,forward*.693)
			knee_pole=Vector3(s*.26,0.,-1.)
			boot=Basis.IDENTITY
		var sole := Vector3(s*.21,.147,-forward*(.734+s*.051))
		var palm := Vector3(s*.403,.079,-.71+.16*s) if face_down else Vector3(s*.54,.082,.15+s*.135)
		var foot_angle := -1.13 if face_down else .93
		if not face_down:
			sole.z=lerpf(sole.z,-.48,brace)
		palm=palm.lerp(Vector3(s*.316,.081,-.51 if face_down else .26),smoothstep(0.,.23,rise))
		# A planted foot and a trailing knee take the weight from the hands.
		var step_in := smoothstep(.28,.57,rise) if leading else smoothstep(.36,.68,rise)
		sole=sole.lerp(Vector3(s*.17,.123 if leading else .182,-.38 if leading else .382),step_in)
		sole=sole.lerp(Vector3(s*.125,.122,0.),stand)
		sole.y+=sin(step_in*PI)*.055 if leading else sin(stand*PI)*.117
		foot_angle=lerpf(foot_angle,0. if leading else -1.,step_in)*(1.-stand)
		var reach := smoothstep(.24 if leading else .38,.7,rise)
		palm=palm.lerp(Vector3(s*.37,.413,-.53 if leading else -.19),reach)
		palm=palm.lerp(Vector3(s*.336,.702,-.029),stand)
		var rest_knee := Vector3(.69*s,-.28,.05) if face_down else Vector3(.27*s,1.,-.15)
		var rest_elbow := Vector3(s*.87,.06,.73) if face_down else Vector3(s*.93,-.12,-.47)
		knee_pole=knee_pole.lerp(rest_knee.lerp(Vector3(s*.15,0.,-1.),smoothstep(.17,.56,rise)),land)
		elbow_pole=elbow_pole.lerp(rest_elbow.lerp(Vector3(s*.2,0.,1.),gather),land)
		if wet:
			sole=hip+Vector3(s*.15,-.65,.38)
			palm=hip+Vector3(s*.72,.28,-.19)
		ankle=initial_feet[i].lerp(ankle.lerp(sole,land),enter)
		wrist=initial_hands[i].lerp(wrist.lerp(palm,land),enter)
		boot=initial_boots[i].slerp(boot.slerp(Basis(Vector3.RIGHT,foot_angle),land),enter)
		if not wet:
			# Lowest point on the elliptical sole changes as the toe turns down.
			var sole_depth := .121*boot.y.y+.054*boot.z.y+Vector2(.083*boot.x.y,.161*boot.z.y).length()
			ankle.y=maxf(ankle.y,sole_depth)
			wrist.y=maxf(wrist.y,.078)
		var old_leg: Vector3=initial_knees[i]-(root*p.legs[i].position+ankle)*.5
		var old_arm: Vector3=initial_elbows[i]-(root*p.arms[i].position+wrist)*.5
		var shin := _limb(p.legs[i],p.knees[i],root,ankle,old_leg.lerp(knee_pole,enter),.414,-1. if wet else .11*land)
		p.feet[i].basis=shin.transposed()*boot
		_limb(p.arms[i],p.elbows[i],root,wrist,old_arm.lerp(elbow_pole,enter),.356,-1. if wet else .093*land)
		p.jets[i].visible=false
