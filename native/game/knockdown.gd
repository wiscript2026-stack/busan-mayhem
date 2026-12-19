extends RefCounted

const Pose = preload("res://game/pilot_fall.gd")
const MIN_HIT := 14
const GRAVITY := 27.
enum State { FREE, THROWN, DOWN, RISING }

var pose := Pose.new()
var state := State.FREE
var momentum := Vector3.ZERO
var normal := Vector3.UP
var elapsed := 0.
var airborne := 0.
var grounded := 0.
var rest := 0.
var rise := 0.
var duration := 0.
var strength := 0.
var wet := false
var roll := 0.
var eye_height := 1.78
var hurt := StaticBody3D.new()
var zones: Array[CollisionShape3D]=[]
var center := Vector3.ZERO

# Retain the navigation capsule for sweeping against the world. Incoming
# fire tests the real torso and legs of a downed player instead.
func setup(sim) -> void:
	sim.add_child(hurt)
	hurt.collision_layer=0
	hurt.collision_mask=0
	for i in 3:
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius=.242 if i==0 else .144
		shape.shape=capsule
		zones.append(shape)
		hurt.add_child(shape)

func active() -> bool:
	return state!=State.FREE

func reset(sim) -> void:
	if active():sim.pilot.stand()
	state=State.FREE
	momentum=Vector3.ZERO
	roll=0.
	eye_height=1.78
	wet=false
	hurt.collision_layer=0
	sim.body.collision_layer=8

func _segment(i: int, a: Vector3, b: Vector3) -> void:
	var shape := zones[i]
	var capsule: CapsuleShape3D=shape.shape
	var delta := b-a
	capsule.height=delta.length()+capsule.radius*2.
	shape.transform=Transform3D(Basis(Quaternion(Vector3.UP,delta.normalized())),(a+b)*.5)

func _hit_shape(p) -> void:
	var hip: Vector3=p.torso.global_position
	var skull: Vector3=p.head.to_global(Vector3.UP*.125)
	center=(hip+skull)*.5
	_segment(0,hip,skull)
	for i in 2:_segment(i+1,p.legs[i].global_position,p.feet[i].global_position)

# Only impulses cause knockdown. Small-arms fire can still reduce HP
# during recovery, but cannot hold the player on the floor indefinitely.
func hit(sim, direction: Vector3, amount: int, slam := false) -> void:
	if amount<MIN_HIT or sim.dispatch.hp<=0:return
	var body: CharacterBody3D=sim.body
	var previous := active()
	var force := direction.normalized()
	var flat := force.slide(Vector3.UP)
	var aim := Vector3.FORWARD.rotated(Vector3.UP,sim.yaw)
	var carry := (momentum if previous else body.velocity).slide(Vector3.UP)
	if flat.length_squared()<.018:flat=carry.normalized() if carry.length_squared()>1. else (aim if slam else -aim)
	strength=clampf((amount-10.)/64.,.08,1.)
	# Blend residual tangential momentum, never carry a wall-penetrating
	# component through a rebound. A flat landing folds the knees first.
	var lateral := carry.slide(flat.normalized()).limit_length(4.)
	var impulse := flat.normalized()*((1.15+strength*2.4) if slam else (5.1+strength*10.))
	momentum=(impulse+lateral).limit_length(16.)
	momentum.y=-1. if slam else clampf(2.65+strength*5.2+force.y*2.,1.4,9.)
	if previous and not slam:momentum.y*=.76
	pose.capture(sim.pilot,sim.yaw,momentum,strength,slam)
	state=State.THROWN
	elapsed=0.
	airborne=0.
	grounded=0.
	normal=Vector3.UP
	wet=false
	rest=.64+.54*strength
	rise=0.
	duration=1.08+.26*strength
	sim.flying=false
	sim.boosted=false
	sim.clear_input()
	sim.pilot.action=0.
	_hit_shape(sim.pilot)
	body.collision_layer=0
	hurt.collision_layer=8

func _land(sim, impact: float) -> void:
	state=State.DOWN
	wet=sim.body.position.y< -1.1
	if wet:
		rest=.38
		duration=.54
	if impact>2.:
		sim.audio.play_fx("step",.92)
		sim.shake=maxf(sim.shake,clampf(impact*.025,.11,.42))
	momentum.y=0.
	momentum*=.68

func step(sim, dt: float) -> void:
	var body: CharacterBody3D=sim.body
	elapsed+=dt
	body.motion_mode=CharacterBody3D.MOTION_MODE_GROUNDED
	var drag := .86 if state==State.THROWN else (6.8 if not wet else 9.)
	momentum.x*=exp(-dt*drag)
	momentum.z*=exp(-dt*drag)
	momentum.y=maxf(-55.,momentum.y-GRAVITY*dt)
	var fall_speed := -momentum.y
	body.velocity=momentum
	body.move_and_slide()
	momentum=body.velocity
	# Secondary contacts lose energy. They are part of the same strike
	# and must not cause another hit or reset the recovery timer.
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		var n := collision.get_normal()
		if absf(n.y)<.55:momentum=momentum.slide(n)*.58
	if body.is_on_floor():
		if state==State.THROWN:_land(sim,fall_speed)
		normal=normal.slerp(body.get_floor_normal(),1.-exp(-dt*19.)).normalized()
		grounded+=dt
		if grounded>=rest:
			state=State.RISING
			rise=clampf((grounded-rest)/duration,0.,1.)
	else:
		# The bridge or the roof supporting the player can be destroyed.
		if state!=State.THROWN:
			pose.capture(sim.pilot,sim.yaw,pose.frame.z*(-1. if pose.face_down else 1.),strength)
			elapsed=0.
			grounded=0.
			airborne=0.
			rise=0.
			normal=Vector3.UP
			state=State.THROWN
		airborne+=dt
	pose.draw(sim.pilot,elapsed,airborne,grounded,rise,normal,sim.yaw,wet)
	_hit_shape(sim.pilot)
	var skull: Vector3=sim.pilot.head.to_global(Vector3.UP*.14)
	var target := clampf(skull.y-body.position.y,.34,1.78)
	if wet:target=1.09
	eye_height=lerpf(eye_height,target,1.-exp(-dt*17.))
	eye_height=lerpf(eye_height,1.09 if wet else 1.78,smoothstep(.82,1.,rise))
	roll=pose.side*(.105+.12*strength)*smoothstep(0.,.18,elapsed)*(1.-smoothstep(.1,.86,rise))
	if rise>=1.:
		body.velocity=Vector3.ZERO
		reset(sim)

func status() -> String:
	match state:
		State.THROWN:return "균형을 잃었습니다"
		State.DOWN:return "물에 빠졌습니다" if wet else "잠시 후 자동으로 일어납니다"
		State.RISING:return "수영 준비 중" if wet else "일어나는 중"
	return ""
