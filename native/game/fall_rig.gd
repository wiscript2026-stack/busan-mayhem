extends RefCounted

# A transient articulated body. Positions are measured relative to the
# impact site in model metres, avoiding precision loss near the map edge.
# 0 pelvis, 1/2 shoulders, 3 head, then knee, ankle, elbow, hand per side.
const Terrain = preload("res://game/terrain.gd")
const RADII := [.155,.138,.138,.13,.083,.09,.069,.048,.083,.09,.069,.048]
const HIP := Vector3(0,.875,0)
const RISE := 1.14
const SETTLE := 1.85
const BONE_COUNT := 12
var origin := Vector3.ZERO
var size := 1.
var width := 1.
var points := PackedVector3Array()
var velocity := PackedVector3Array()
var contact := PackedFloat32Array()
var planes: Array[Plane]=[]
var bones: Array[Transform3D]=[]
var resting: Array[Transform3D]=[]
var ground := Vector3.ZERO
var facing := Basis.IDENTITY
var torso := Basis.IDENTITY
var age := 0.
var settled := false
var dirty := true
var rising := false
var landed := false

func _init() -> void:
	points.resize(12)
	velocity.resize(12)
	contact.resize(12)
	bones.resize(BONE_COUNT)
	bones.fill(Transform3D.IDENTITY)

func start(p, space: PhysicsDirectSpaceState3D, direction: Vector3, force: float) -> void:
	origin=p.position
	size=p.height
	width=p.width
	facing=Basis(Vector3.UP,p.yaw)
	# Start at the actual gait phase so neither foot resets on impact.
	var walk := minf(1.,p.stride)
	var run := maxf(0.,p.stride-1.)
	var bob := walk*((.044+.079*run)*pow(sin(p.phase),2.)-.038)
	points[0]=HIP+Vector3.UP*bob
	torso=facing*Basis(Vector3.RIGHT,-.047*walk-.253*run)
	points[3]=points[0]+torso*Vector3(0,.698,-.019)
	for i in 2:
		var side := i*2.-1.
		var j := 4+4*i
		var swing := sin(p.phase)*side*walk
		var lift := maxf(0.,side*cos(p.phase))*walk
		var hip := points[0]+torso.x*.09*width*side
		var thigh := facing*Basis(Vector3.RIGHT,(.407+.326*run)*swing+.24*lift)
		var shin := thigh*Basis(Vector3.RIGHT,-.102*walk-lift*(.64+.52*run))
		points[j]=hip-thigh.y*.398
		points[j+1]=points[j]-shin.y*.367
		points[1+i]=points[0]+torso*Vector3(.215*width*side,.444,0)
		var upper := torso*Basis(Vector3.BACK,side*(.067+.06*walk))*Basis(Vector3.RIGHT,-.106-(.35+.51*run)*swing-.21*run)
		var lower := upper*Basis(Vector3.RIGHT,.14+walk*.21+run*.79)
		points[j+2]=points[1+i]-upper.y*.295
		points[j+3]=points[j+2]-lower.y*.333
		velocity[j+3]=torso.x*side*.91-torso.z*.7
	for j in 12:
		velocity[j]-=facing.z*(walk*.73+run*1.43)
	impulse(space,direction,force)
	_update_bones()

func impulse(space: PhysicsDirectSpaceState3D, direction: Vector3, force: float) -> void:
	# A second hit adds momentum to the current pose, never a standing pose.
	if rising:
		points[0]=bones[0]*HIP
		points[3]=bones[1]*Vector3(0,1.574,0)
		for i in 2:
			var side := i*2.-1.
			var j := 4+i*4
			var b := 2+i*5
			points[i+1]=bones[0]*Vector3(.215*width*side,1.319,0)
			points[j]=bones[b]*Vector3(.09*width*side,.477,0)
			points[j+1]=bones[b+1]*Vector3(.09*width*side,.11,0)
			points[j+2]=bones[b+3]*Vector3(.215*width*side,1.024,0)
			points[j+3]=bones[b+4]*Vector3(.215*width*side,.691,0)
		velocity.fill(Vector3.ZERO)
		_refresh_torso()
	rising=false
	resting.clear()
	settled=false
	age=0.
	landed=false
	var spin := direction.cross(torso.y).normalized()
	for j in 12:
		var arm := points[j]-points[0]
		var weight := clampf(arm.y+.57,.09,1.21)
		var hit := direction*force*(.29+.68*weight)
		hit+=Vector3.UP*maxf(0.,force-2.45)*(.19+.19*weight)
		hit+=spin.cross(arm)*1.75
		velocity[j]=(velocity[j]*.49+hit/size).limit_length(13.)
	# Cache the planes that can be reached during the short slide. Static
	# geometry blocks the joints, while walkers and debris are excluded.
	planes.clear()
	var start_at := origin+(points[0]+Vector3.UP*.08)*size
	for i in [0,1,-1,2,-2,4]:
		var dir := direction.rotated(Vector3.UP,float(i)*PI*.25)
		var reach := 1.65+(force*.89 if i==0 else 0.)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start_at,start_at+dir*reach,1))
		if hit.is_empty() or absf(hit.normal.y)>.53:continue
		var normal: Vector3=hit.normal
		if normal.dot(dir)>0.:normal=-normal
		var surface := Plane(normal,(hit.position-origin)/size)
		if surface.distance_to(points[0])>.015:planes.append(surface)

func _link(a: int, b: int, rest: float, share: float) -> void:
	var diff := points[b]-points[a]
	var correction := diff*(1.-rest/maxf(.00001,diff.length()))
	points[a]+=share*correction
	points[b]-=(1.-share)*correction

func _refresh_torso() -> void:
	var y := ((points[1]+points[2])*.5-points[0]).normalized()
	var z := (points[2]-points[1]).cross(y).normalized()
	if z.length_squared()>.9:torso=Basis(y.cross(z),y,z)

# Only bend the knee towards the front and keep elbows outside the ribcage.
# The angle limits are applied as position constraints before ground contact.
func _solve() -> void:
	var reach := sqrt(.444*.444+pow(.215*width,2.))
	for iteration in 4:
		_link(0,1,reach,.27)
		_link(0,2,reach,.27)
		_link(1,2,.43*width,.5)
		_refresh_torso()
		var neck := points[0]+torso.y*.54
		var head_dir := (points[3]-neck).normalized()
		points[3]=neck+head_dir.lerp(torso.y,.47).normalized()*.16
		for i in 2:
			var side := i*2.-1.
			var j := 4+i*4
			var lateral := torso.x*side
			var hip := points[0]+lateral*(.09*width)
			var leg := points[j]-hip
			leg+=lateral*(clampf(leg.dot(lateral),-.036,.175)-leg.dot(lateral))
			leg-=torso.z*maxf(0.,leg.dot(torso.z)-.174)
			leg-=torso.y*maxf(0.,leg.dot(torso.y)+.151)
			points[j]=hip+leg.normalized()*.398
			_link(j,j+1,.367,.36)
			var bend := (points[j]-(hip+points[j+1])*.5).dot(torso.z)
			if bend>0.:
				points[j]-=torso.z*bend*.64
				points[j+1]+=torso.z*bend*.5
			var foot := points[j+1]-hip
			points[j+1]+=lateral*(clampf(foot.dot(lateral),-.082,.304)-foot.dot(lateral))
			points[j+1]-=torso.y*maxf(0.,foot.dot(torso.y)+.238)
			if foot.length_squared()<.085:points[j+1]=hip+foot.normalized()*.292
			var elbow := points[j+2]-points[i+1]
			points[j+2]+=lateral*maxf(0.,-.026-elbow.dot(lateral))
			_link(i+1,j+2,.295,.08)
			_link(j+2,j+3,.333,.42)
			var wrist := points[j+3]-points[i+1]
			if wrist.length_squared()<.048:points[j+3]=points[i+1]+wrist.normalized()*.22
		for j in 12:
			var pt := points[j]
			pt.y=maxf(pt.y,contact[j])
			for plane in planes:
				pt+=plane.normal*maxf(0.,RADII[j]-plane.distance_to(pt))
			points[j]=pt

# Ground contact can compress a leg when the pelvis drops straight down.
# Project the joint onto the circle where both bone lengths are satisfied.
# When the circle intersects the floor, choose a point on its upper arc.
func _chain(start: Vector3, mid: int, upper: float, lower: float, outward: Vector3, knee: bool) -> void:
	var offset := points[mid+1]-start
	var span := clampf(offset.length(),.22,upper+lower-.0001)
	var axis := offset.normalized()
	if axis.is_zero_approx():axis=outward
	if start.y+axis.y*span<contact[mid+1]:
		var vertical := clampf((contact[mid+1]-start.y)/span,-1.,1.)
		var flat := axis.slide(Vector3.UP).normalized()
		if flat.is_zero_approx():flat=outward.slide(Vector3.UP).normalized()
		axis=flat*sqrt(maxf(0.,1.-vertical*vertical))+Vector3.UP*vertical
	var along := (upper*upper-lower*lower+span*span)/(2.*span)
	var radius := sqrt(maxf(0.,upper*upper-along*along))
	var center := start+axis*along
	var bias := -torso.z*.05+outward*.012 if knee else outward*.012+torso.z*.018
	var pole := (points[mid]-center+bias).slide(axis).normalized()
	if pole.is_zero_approx():pole=axis.cross(Vector3.UP).normalized()
	if center.y+pole.y*radius<contact[mid]:
		var up := Vector3.UP.slide(axis)
		var slope := clampf((contact[mid]-center.y)/maxf(.00001,radius*up.length()),-1.,1.)
		up=up.normalized()
		var across := axis.cross(up)
		if across.dot(outward if knee else pole)<0.:across=-across
		pole=up*slope+across*sqrt(maxf(0.,1.-slope*slope))
	points[mid]=center+pole*radius
	points[mid+1]=start+axis*span

func _integrate(dt: float) -> void:
	var prior := points.duplicate()
	for j in 12:
		var pt := points[j]+(velocity[j]+Vector3.DOWN*(9.81*dt/size))*dt
		var world := origin+pt*size
		contact[j]=(Terrain.height(world.x,world.z)-origin.y)/size+RADII[j]
		points[j]=pt
	_solve()
	_refresh_torso()
	for i in 2:
		var lateral := torso.x*(i*2.-1.)
		var hip := points[0]+lateral*(.09*width)
		var shoulder := points[0]+torso.y*.444+lateral*(.215*width)
		points[1+i]=shoulder
		_chain(hip,4+4*i,.398,.367,lateral,true)
		_chain(shoulder,6+4*i,.295,.333,lateral,false)
	var max_speed := 0.
	for j in 12:
		var v := (points[j]-prior[j])/dt
		if points[j].y<=contact[j]+.002:
			if j<3 and velocity[j].y< -1.45:landed=true
			var rebound := maxf(0.,-velocity[j].y-.92)*.115
			v.y=maxf(0.,rebound)
			var friction := maxf(0.,1.-dt*11.5)
			v.x*=friction
			v.z*=friction
		velocity[j]=v.limit_length(11.)*(1.-dt*.88)
		max_speed=maxf(max_speed,velocity[j].length_squared())
	age+=dt
	if age>SETTLE or (age>.75 and max_speed<.012):
		settled=true
		velocity.fill(Vector3.ZERO)

func _place(j: int, rot: Basis, pivot: Vector3, at: Vector3) -> void:
	bones[j]=Transform3D(rot,at-rot*pivot)

func _aligned(up: Vector3) -> Basis:
	return Basis(Quaternion(torso.y,up.normalized()))*torso

func _update_bones() -> void:
	_refresh_torso()
	_place(0,torso,HIP,points[0])
	var neck := points[0]+torso.y*.54
	_place(1,_aligned(points[3]-neck),Vector3(0,1.415,0),neck)
	for i in 2:
		var j := 4+i*4
		var side := i*2.-1.
		var hip := points[0]+torso.x*(side*.09*width)
		var b := 2+i*5
		var shin := _aligned(points[j]-points[j+1])
		_place(b,_aligned(hip-points[j]),Vector3(.09*side*width,.875,0),hip)
		_place(b+1,shin,Vector3(.09*side*width,.477,0),points[j])
		var sole := shin*Basis(Vector3.RIGHT,-.13)
		if points[j+1].y-contact[j+1]<.105 and sole.z.y>.28:
			var flat := sole.z.slide(Vector3.UP)
			if flat.length_squared()<.05:flat=shin.y.slide(Vector3.UP)
			if flat.length_squared()>.001:
				sole=Basis(Quaternion(sole.z,flat.normalized()))*sole
		_place(b+2,sole,Vector3(.09*side*width,.11,0),points[j+1])
		_place(b+3,_aligned(points[i+1]-points[j+2]),Vector3(.215*side*width,1.319,0),points[1+i])
		_place(b+4,_aligned(points[j+2]-points[j+3]),Vector3(.215*side*width,1.024,0),points[j+2])
	dirty=true

func advance(dt: float) -> void:
	if settled:return
	var steps := ceili(dt*60.-.0001)
	for i in steps:
		_integrate(dt/steps)
		if settled:break
	_update_bones()

# Survivors draw one knee up, brace, lift the torso and extend both legs.
# Blend rotations, rebuilding each child from its parent to keep joints joined.
func recover(t: float, yaw: float, destination: Vector3) -> void:
	if not rising:
		resting=bones.duplicate()
		rising=true
	var base := Basis(Vector3.UP,yaw)
	var brace := smoothstep(0.,.54,t)
	var stand := smoothstep(.42,1.,t)
	var bend := 1.-stand
	var root := (destination-origin)/size+Vector3.UP*(.515+.36*stand)
	var start := resting[0]*HIP
	var hip := start.lerp(root,brace)
	var chest := resting[0].basis.slerp(base*Basis(Vector3.RIGHT,-.55*bend),brace)
	_place(0,chest,HIP,hip)
	_place(1,resting[1].basis.slerp(base,brace),Vector3(0,1.415,0),hip+chest.y*.54)
	for i in 2:
		var b := 2+5*i
		var side := i*2.-1.
		var leg_x := side*.09*width
		var arm_x := side*.215*width
		var joint := hip+chest.x*leg_x
		# Plant each foot at its own ground height. Solve a two-link leg
		# between hip and ankle instead of rotating the shin through the floor.
		var target := (destination-origin)/size+base*Vector3(leg_x+side*.058*bend,.11,-side*.225*bend)
		var ankle := (resting[b+2]*Vector3(leg_x,.11,0)).lerp(target,brace)
		var world := origin+ankle*size
		ankle.y=maxf(ankle.y,(Terrain.height(world.x,world.z)-origin.y)/size+.10)
		var axis := (ankle-joint).normalized()
		var length := clampf(joint.distance_to(ankle),.075,.765)
		var along := (.398*.398-.367*.367+length*length)/(2.*length)
		var old_knee := resting[b]*Vector3(leg_x,.477,0)
		var pole := (old_knee-joint).lerp(-base.z+base.x*side*.11,brace).slide(axis)
		if pole.length_squared()<.0001:pole=base.x.cross(axis)
		var knee := joint+axis*along+pole.normalized()*sqrt(maxf(0.,.398*.398-along*along))
		var knee_world := origin+knee*size
		knee.y=maxf(knee.y,(Terrain.height(knee_world.x,knee_world.z)-origin.y)/size+.078)
		var thigh := resting[b].basis.slerp(base,brace)
		var shin := resting[b+1].basis.slerp(base,brace)
		thigh=Basis(Quaternion(thigh.y,(joint-knee).normalized()))*thigh
		shin=Basis(Quaternion(shin.y,(knee-ankle).normalized()))*shin
		_place(b,thigh,Vector3(leg_x,.875,0),joint)
		_place(b+1,shin,Vector3(leg_x,.477,0),knee)
		_place(b+2,resting[b+2].basis.slerp(base,brace),Vector3(leg_x,.11,0),ankle)
		var upper := resting[b+3].basis.slerp(base*Basis(Vector3.BACK,.136*side)*Basis(Vector3.RIGHT,bend*(.38+side*.49)),brace)
		var fore := resting[b+4].basis.slerp(base*Basis(Vector3.RIGHT,.167+bend*(.73+side*.47)),brace)
		var shoulder := hip+chest*Vector3(arm_x,.444,0)
		_place(b+3,upper,Vector3(arm_x,1.319,0),shoulder)
		_place(b+4,fore,Vector3(arm_x,1.024,0),shoulder-upper.y*.295)
	dirty=true

func pelvis() -> Vector3:
	return origin+(bones[0]*HIP)*size

# Each pose occupies one texture row. All outfits can share a single upload.
func write_pose(image: Image,row: int) -> void:
	for j in BONE_COUNT:
		var t := bones[j]
		var b := t.basis
		image.set_pixel(j*3,row,Color(b.x.x,b.y.x,b.z.x,t.origin.x))
		image.set_pixel(j*3+1,row,Color(b.x.y,b.y.y,b.z.y,t.origin.y))
		image.set_pixel(j*3+2,row,Color(b.x.z,b.y.z,b.z.z,t.origin.z))
	dirty=false
