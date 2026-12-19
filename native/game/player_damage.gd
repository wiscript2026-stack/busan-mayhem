extends RefCounted

const Target = preload("res://game/target.gd")
const CENTER := Vector3(0,.957,0)
const RADIUS := .48
const FALL_LIMIT := 17.
const ATTACK_RADII := [16.5,3.,57.,45.]
const SELF_PEAK := [42,8,85,5]
const VEHICLES := ["car","boat","patrol","apc","tank"]

var last_surface: Object
var last_contact := -1.
var start := Vector3.ZERO
var nearby: Dictionary[Target,Vector3] = {}
var last_vehicle_hit: Dictionary[Target,float] = {}
var contact_face: Dictionary[Target,Vector3] = {}

func reset() -> void:
	last_surface=null
	last_contact=-1.
	nearby.clear()
	last_vehicle_hit.clear()
	contact_face.clear()

# Take only the velocity lost into the contact plane. A fast pass parallel
# to a wall and a normal jump should both be safe.
static func fall_damage(speed: float) -> int:
	if speed<=FALL_LIMIT:return 0
	return ceili(.016*(speed*speed-FALL_LIMIT*FALL_LIMIT))

static func flight_damage(speed: float, landing: bool) -> int:
	var excess := speed-(45. if landing else 32.)
	return ceili(.28*excess+.0016*excess*excess) if excess>0. else 0

func solid(sim, velocity: Vector3, normal: Vector3, obstacle: Object) -> void:
	var inward := -velocity.dot(normal)
	if inward<=0.:return
	var floor_hit := normal.y>.66
	var water: bool=obstacle==sim.city.water_body
	var falling: bool=not sim.flying and floor_hit
	var amount := fall_damage(minf(-velocity.y,inward)) if falling else flight_damage(inward,floor_hit)
	if water:amount=roundi(amount*.28)
	if amount<=0:return
	var repeat: bool=(last_surface==obstacle and sim.time-last_contact<.20) or sim.time==last_contact
	last_surface=obstacle
	last_contact=sim.time
	if repeat:return
	var label := "지면 충돌" if floor_hit else "구조물 충돌"
	if obstacle is Target:
		label="건물 충돌" if obstacle.map_id>0 else "교량 충돌"
	if falling:label="추락"
	if water:label="수면 충돌"
	sim.impact_at=sim.time
	sim.dispatch.take_hit(label,amount,clampf(.18+amount*.009,.22,.82))
	sim.reaction.hit(sim,normal,amount,floor_hit)

static func blast_damage(attack: int, distance: float, radius: float) -> int:
	if attack<0 or attack>=SELF_PEAK.size() or radius<=0. or distance>=radius:return 0
	return roundi(SELF_PEAK[attack]*(1.-smoothstep(0.,radius,distance)))

# Check the shooter's current position and cover BEFORE the target changes
# shape. A hit on the near face must not shield the shooter from that hit.
func own_attack(sim, point: Vector3, radius: float, direct: Target, attack: int) -> void:
	var center: Vector3=sim.reaction.center if sim.reaction.active() else sim.body.position+CENTER
	var amount := blast_damage(attack,center.distance_to(point),radius)
	if amount<=0:return
	if attack!=3:
		var wall: Dictionary=sim.cast(center,point,1|sim.dispatch.Vehicle.COVER)
		if wall.found and wall.point.distance_squared_to(point)>.12*.12:
			if not direct or direct.layer!=2 or wall.target!=direct:return
	var label: String="충격파 반동" if attack==3 else "자신의 "+sim.POWERS[attack]
	sim.dispatch.take_hit(label,amount,clampf(amount*.017,.15,.78))
	sim.reaction.hit(sim,center-point,amount)

# Traffic uses moving static bodies and does not participate in slide
# collisions. Snapshot only vehicles within reach of this physics tick.
func begin_motion(sim) -> void:
	start=sim.body.position+CENTER
	nearby.clear()
	for car: Target in sim.city.traffic:
		if car.live and car.position.distance_squared_to(start)<16.*16.:
			nearby[car]=car.position
	for unit in sim.dispatch.vehicles:
		var car: Target=unit.target
		if car.live and car.visible and car.position.distance_squared_to(start)<16.*16.:
			nearby[car]=car.position

static func vehicle_damage(speed: float, heavy: bool) -> int:
	if speed<=9.:return 0
	var amount := 1.75*minf(speed-9.,24.)+.28*maxf(0.,speed-33.)
	return mini(82,ceili(amount*(1.28 if heavy else 1.)))

# A moving bumper can outrun the player's knockback. Keep the capsule
# outside the struck face while it passes, sliding it toward the nearer
# side of the car. Let Jolt stop the shove at walls and guardrails.
func _separate(body: CharacterBody3D, car: Target, at: Vector3, half: Vector3, dt: float) -> void:
	var face := contact_face[car]
	var axis := face.abs().max_axis_index()
	var depth := half[axis]-at[axis]*face[axis]
	if depth<=0. or depth>half[axis]:return
	for i in 3:
		if i!=axis and absf(at[i])>=half[i]:return
	var shift := face*(depth+.025)
	if axis==0:
		var side := 1. if at.z>=0. else -1.
		shift.z=side*minf(half.z+.08-absf(at.z),dt*8.)
	body.move_and_collide(car.basis*shift,false,.012)

func vehicles(sim, dt: float) -> void:
	for car: Target in nearby:
		if not car.live or not car.visible:continue
		var end: Vector3=sim.body.position+CENTER
		var old := nearby[car]
		# Exclude lane queue corrections, route wrap and off-map time compression.
		if car.position.distance_to(old)>dt*42.+.09:continue
		var inv := car.basis.transposed()
		var a := inv*(start-old)
		var b := inv*(end-car.position)
		# Sweep the capsule centre against the oriented vehicle hull expanded
		# by the player's radius and upright central segment.
		var half := car.size*.5+Vector3.ONE*RADIUS+(inv*Vector3.UP).abs()*(CENTER.y-RADIUS)
		if sim.time-last_vehicle_hit.get(car,-1.)<.60:
			_separate(sim.body,car,b,half,dt)
			continue
		var bounds := AABB(-half,half*2.)
		if bounds.has_point(a):continue
		var entry = bounds.intersects_segment(a,b)
		if entry==null:continue
		var face: Vector3=entry/half
		var axis := face.abs().max_axis_index()
		var speed := (a[axis]-b[axis])*signf(face[axis])/dt
		var amount := vehicle_damage(speed,car.size.x>6.)
		if amount==0:continue
		last_vehicle_hit[car]=sim.time
		var local_normal := Vector3.ZERO
		local_normal[axis]=signf(face[axis])
		contact_face[car]=local_normal
		var normal := car.basis*local_normal
		var name := "차량"
		if car.kind=="boat":name="선박"
		elif car.kind=="car" and car.size.x>6.:name="버스"
		elif sim.dispatch.responders.has(car):name=sim.dispatch.responders[car].label
		if sim.boosted and sim.flying and sim.time>=sim.ram_at:
			sim.ram_at=sim.time+.09
			sim.detonate(car.position+car.basis*(entry.clamp(-car.size*.5,car.size*.5)),12.,car,4)
		sim.dispatch.take_hit(name+" 충돌",amount,clampf(speed*.022,.26,.78))
		sim.impact_at=sim.time
		if car.live:_separate(sim.body,car,b,half,dt)
		if amount>=sim.reaction.MIN_HIT:
			sim.reaction.hit(sim,normal,amount)
		elif not sim.reaction.active():
			sim.body.velocity=sim.body.velocity.slide(normal)+normal*clampf(speed*.68,5.,18.)
			if not sim.flying:sim.body.velocity.y=maxf(sim.body.velocity.y,3.4)
		if sim.dispatch.hp<=0:break
