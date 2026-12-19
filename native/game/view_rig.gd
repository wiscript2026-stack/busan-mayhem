extends Camera3D

# Coordinates are relative to the upright CharacterBody3D. The eye point is
# also the origin used for gameplay queries when the camera is over a shoulder.
const EYE := preload("res://game/coast.gd").EYE
var probe := PhysicsShapeQueryParameters3D.new()
var eye := Vector3.ZERO
var third_person := false
var arm := 0.
var show_pilot := false

func setup() -> void:
	near=.09
	far=8250.
	fov=71.
	position=Vector3.UP*EYE
	rotation_order=EULER_ORDER_YXZ
	var sphere := SphereShape3D.new()
	sphere.radius=.265
	probe.shape=sphere
	probe.collision_mask=1
	probe.margin=.018
	make_current()

func update_pose(dt: float, angles: Vector3, third: bool, boost: bool, bob: float, swimming: bool, recovery_eye := -1.) -> void:
	var height := EYE-(.69 if swimming else 0.)
	if recovery_eye>=0.:
		var low := clampf((EYE-recovery_eye)/1.34,0.,1.)
		# Retain the view direction and keep the orbit above a prone body.
		height=recovery_eye
		if third:
			height=lerpf(EYE,1.26,low)
			angles.x=lerpf(angles.x,clampf(angles.x-.17,-1.25,-.21),low)
	rotation=angles
	fov=lerpf(fov,81. if boost else 70.,1.-exp(-6.*dt))
	var anchor := Vector3.UP*maxf(.31,height+bob)
	position=anchor
	eye=global_position
	show_pilot=false
	var switching := third_person!=third
	third_person=third
	if not third:
		arm=0.
		return
	# Cast a small sphere so the entire near plane fits, also on corners and
	# under bridges. Retract immediately, ease back out once a wall clears.
	# Start inside the capsule's cylindrical section, so a low ceiling can't
	# overlap the sphere at the start of a sweep and be ignored by Jolt.
	var drop := Vector3.UP*.38
	var offset := basis*Vector3(1.04,-.06,4.04+clampf((fov-70.)*.055,0.,.65))+drop
	var space := get_world_3d().direct_space_state
	probe.transform=Transform3D(Basis.IDENTITY,eye-drop)
	probe.motion=offset
	var sweep := space.cast_motion(probe)
	var limit := maxf(0.,offset.length()*sweep[0]-.02)
	if switching or limit<arm:
		arm=limit
	else:
		arm=lerpf(arm,limit,1.-exp(-dt*11.))
	if arm<.42:return
	position+=offset.normalized()*arm-drop
	show_pilot=arm>1.36
