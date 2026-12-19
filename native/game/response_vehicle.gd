extends "res://game/responder.gd"

const Unit = preload("res://game/responder.gd")
const Roads = preload("res://game/dispatch_roads.gd")
const Bodywork = preload("res://game/convoy_mesh.gd")
const COVER := 64
const BLAST_RADIUS := 6.
const SHELL_SPEED := 68.
const LOCAL_METERS := 145.
const INTERCEPT := 115.
const REMOTE_SCALE := 10.
const TRANSITION := 120.
const RATE := (REMOTE_SCALE-1.)/TRANSITION
const BRAKE := 11.5
const GRAVITY := Vector3(0,-12.,0)
enum Role { PATROL, APC, TANK }
enum State { IDLE, DRIVING, UNLOADING, PARKED, WRECKED }

var role: int
var state := State.IDLE
var trip: Roads.Trip
var model := Bodywork.new()
var squad: Array[Unit]=[]
var passengers: Array[Unit]=[]
var clock := 0.
var stopped := 0.
var doors_open := 0.
var released := 0
var travel := 0.
var local_range := LOCAL_METERS
var departure := 0.
var smoke := 0.
var fired := 0
var drive_speed := 0.
var motor: AudioStreamPlayer3D
var barrel: CollisionShape3D

func setup_vehicle(parent: Node3D, kind: int, crew: Array) -> void:
	role=kind
	army=kind!=Role.PATROL
	label=["순찰차","장갑차","전차"][kind]
	max_hp=[110,210,320][kind]
	squad.assign(crew)
	var dimensions: Vector3=[Vector3(4.49,1.74,2.),Vector3(6.83,2.64,2.99),Vector3(7.14,2.75,3.49)][kind]
	target=Target.new()
	target.setup(["patrol","apc","tank"][kind],Aircraft.OFFSTAGE,dimensions,false)
	target.cost=[360,740,1250][kind]
	parent.add_child(target)
	model.build(target,role,dimensions.y)
	motor=AudioStreamPlayer3D.new()
	motor.unit_size=11.
	motor.max_distance=94.
	target.add_child(motor)
	if role==Role.TANK:
		barrel=CollisionShape3D.new()
		var tube := BoxShape3D.new()
		tube.size=Vector3(4.58,.32,.32)
		barrel.shape=tube
		target.add_child(barrel)
		delay=1.65
		damage=32
	clear()

func clear() -> void:
	super.clear()
	motor.stop()
	state=State.IDLE
	trip=null
	target.route=null
	passengers.clear()
	fired=0

func status() -> String:
	match state:
		State.DRIVING:return "현장으로 이동 중"
		State.UNLOADING:return "대원 하차 중"
		State.WRECKED:return "파괴됨"
		_:return ("포격 준비" if windup>0. else "표적 탐색") if role==Role.TANK else "현장 도착"

func remaining() -> float:
	return maxf(0.,trip.meters-travel) if trip else 0.

# Integrate 1/speed over the distant cruise, smooth approach and final brake.
# The time scale varies linearly with distance across the transition.
func eta() -> float:
	if not trip or state!=State.DRIVING:return 0.
	var gap := remaining()
	var local := minf(gap,local_range)
	var braking := minf(local,drive_speed*drive_speed/(2.*BRAKE))
	var ramp := minf(gap-local,TRANSITION)
	var remote := (gap-local-ramp)/REMOTE_SCALE+log(1.+RATE*ramp)/RATE
	return departure+(remote+local-braking)/drive_speed+sqrt(2.*braking/BRAKE)

func _pose() -> void:
	var final := travel>=trip.approach
	target.route=trip.road.line if final else trip.path
	target.on_bridge=final and trip.road.bridge
	target.progress=trip.start+(travel-trip.approach)*trip.heading if final else travel
	var pose := trip.pose(travel)
	target.transform=pose.translated_local(Vector3.UP*target.size.y*.5)
	var inside := absf(target.position.x)<=Roads.Terrain.HALF.x and absf(target.position.z)<=Roads.Terrain.HALF.y
	target.visible=inside and not trip.underground(travel)
	target.collision_layer=(target.layer|COVER) if target.visible else 0

func send(sim, at: Vector3, convoy: Array) -> void:
	trip=sim.city.dispatch_roads.plan(sim,at,role,convoy)
	if not trip:
		respawn=3.
		return
	passengers.clear()
	for member in squad:
		if not member.target.live:passengers.append(member)
	state=State.DRIVING
	clock=0.
	stopped=0.
	travel=0.
	# On a bend or a stop past the incident, the player can be alongside a
	# vehicle well before the final 145 m. Include this in the ETA up front.
	local_range=LOCAL_METERS
	for left in range(mini(420,floori(trip.meters)),int(LOCAL_METERS),-5):
		var delta := trip.pose(trip.meters-left).origin-at
		if Vector2(delta.x,delta.z).length_squared()<=INTERCEPT*INTERCEPT:
			local_range=left+5.
			break
	released=0
	hp=max_hp
	recoil=0.
	hurt=0.
	doors_open=0.
	windup=0.
	cooldown=.55
	seen=false
	respawn=0.
	fired=0
	drive_speed=[20.,17.,15.][role]
	target.restore()
	departure=1.6 if role==Role.TANK else 0.
	target.speed=trip.heading*drive_speed
	target.lane=trip.lane
	_pose()
	if not sim.audio.silent:
		motor.stream=sim.audio.samples.engine
		motor.volume_db=linear_to_db(maxf(.0001,sim.audio.loudness*.51))
		motor.play()
	model.root.scale=Vector3.ONE
	model.root.rotation=Vector3.ZERO
	if model.turret:
		model.turret.rotation=Vector3.ZERO
		model.gun.rotation=Vector3.ZERO
		model.gun.position.x=1.266
		_align_barrel()
	model.update(0.,0.,0.,0.,false)

func destroy(sim) -> void:
	state=State.WRECKED
	motor.stop()
	target.remove()
	hp=0
	seen=false
	windup=0.
	respawn=19.
	trip=null
	smoke=0.
	# Already dismounted troops remain independent of the carrier.
	passengers.clear()
	model.root.rotation.z=-.075
	model.root.scale=Vector3(1.,.72,1.)
	if model.gun:model.gun.rotation.z=-.28
	model.update(clock,travel,doors_open,0.,true)
	sim.fx.burst(target.position,4.2 if army else 3.,false)
	sim.audio.play_fx("boom",.84)

func wreck_step(sim, dt: float) -> void:
	smoke-=dt
	if smoke<=0. and target.visible:
		sim.fx.puff(target.position+Vector3.UP*.45,3.8,.36 if respawn>15. else .04)
		smoke=.34
	if respawn<=10.:target.hide()

func _release(sim, at: Vector3) -> void:
	var member := passengers[released]
	var side := -1. if released%2==0 else 1.
	var transform := model.root.global_transform
	var inside := Vector3(.04,1.055,side*.936)
	var outside := Vector3(-1.55,0.,2.46*side)
	if role==Role.APC:
		inside=Vector3(-3.29,1.406,.325*side)
		outside=Vector3(-5.95-released*.75,0.,1.34*side)
	var start := transform*inside
	var ground := transform*outside
	var ray: Dictionary=sim.cast(start,ground+Vector3.UP*.96,1)
	if ray.found:ground=ray.point.move_toward(start,.42)-Vector3.UP*.96
	member.leave_vehicle(sim,start,ground,at,released,trip.road.line if trip.road.bridge else null)
	released+=1

func drive(sim, dt: float, at: Vector3) -> void:
	clock+=dt
	hurt=maxf(0.,hurt-dt*3.4)
	if target.on_bridge and not sim.city.dispatch_roads.intact(sim.city,target.progress,target.progress):
		destroy(sim)
		target.hide()
		return
	if state==State.DRIVING:
		var delay_step := minf(dt,departure)
		departure-=delay_step
		var time := dt-delay_step
		var gap := remaining()
		var fast := 0.
		# Nearby vehicles can always be intercepted at normal speed.
		if gap>local_range and (not target.visible or target.position.distance_squared_to(at)>INTERCEPT*INTERCEPT):
			var scale_time := minf(REMOTE_SCALE,1.+RATE*(gap-local_range))
			fast=minf(gap-local_range,drive_speed*scale_time*time)
			time=maxf(0.,time-fast/(drive_speed*scale_time))
		var speed := minf(drive_speed,maxf(1.4,sqrt(2.*BRAKE*(gap-fast))))
		travel=minf(trip.meters,travel+fast+time*speed)
		motor.pitch_scale=(.68 if army else 1.19)+.42*speed/drive_speed
		_pose()
		if travel>=trip.meters:
			motor.stop()
			state=State.PARKED if passengers.is_empty() else State.UNLOADING
			if state==State.UNLOADING:sim.audio.play_fx("slide",.55)
	elif state==State.UNLOADING:
		stopped+=dt
		var last := .61+.46*(passengers.size()-1)
		doors_open=smoothstep(0.,.55,stopped)*(1.-smoothstep(last+1.,last+1.54,stopped))
		if released<passengers.size() and stopped>=.61+.46*released:_release(sim,at)
		if stopped>=last+1.54:
			state=State.PARKED
			passengers.clear()
			sim.audio.play_fx("slide",.31)
	model.update(clock,travel,doors_open,hurt,false)

func muzzle() -> Vector3:
	return model.gun.to_global(Vector3(4.61,0,0))

func _align_barrel() -> void:
	barrel.transform=model.root.transform*model.turret.transform*model.gun.transform*Transform3D(Basis.IDENTITY,Vector3(2.29,0,0))

func _point_gun(dest: Vector3, dt: float) -> bool:
	var pivot := model.turret
	var v := model.root.to_local(dest)-pivot.position-Vector3.UP*.494
	var yaw := atan2(-v.z,v.x)
	var horizontal := Vector2(v.x,v.z).length()
	var flight := maxf(.08,(v.length()-5.88)/SHELL_SPEED)
	var pitch := atan2(v.y-GRAVITY.y*.5*flight*flight,horizontal)
	pivot.rotation.y=rotate_toward(pivot.rotation.y,yaw,dt*2.55)
	model.gun.rotation.z=rotate_toward(model.gun.rotation.z,clampf(pitch,-.2,.98),dt*1.4)
	_align_barrel()
	return absf(angle_difference(pivot.rotation.y,yaw))<.042 and absf(model.gun.rotation.z-pitch)<.055

# Only a stationary tank can fire. Return true once when its locked shot
# is due. The projectile keeps that aim point for the rest of its flight.
func track(sim, dt: float, at: Vector3) -> bool:
	recoil=maxf(0.,recoil-dt*1.85)
	model.gun.position.x=1.266-recoil*.66
	var pivot := model.turret.global_position+Vector3.UP*.494
	var distance := pivot.distance_to(at)
	seen=distance>8. and distance<182. and not sim.cast(pivot,at,1).found
	var ready := _point_gun(aim if windup>0. else at,dt)
	if state!=State.PARKED:return false
	cooldown=maxf(0.,cooldown-dt)
	if windup>0.:
		windup=maxf(0.,windup-dt)
		if windup==0.:
			cooldown=4.6
			if sim.cast(pivot,muzzle(),1).found:return false
			recoil=1.
			fired+=1
			return true
	elif seen and ready and cooldown<=0.:
		aim=at
		windup=delay
		sim.audio.play_fx("lock",.72)
		sim.fx.ring(aim-Vector3.UP*.83,BLAST_RADIUS,Color(3.6,.28,.065),delay)
	return false
