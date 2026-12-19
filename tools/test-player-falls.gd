extends SceneTree

# Sample the playable suit, with and without a slope, without loading the city.
const Pilot = preload("res://game/pilot.gd")
const Pose = preload("res://game/pilot_fall.gd")

var worst_length := 0.
var lowest_boot := 0.
var lowest_joint := 0.
var max_jump := 0.
var cases := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var p := Pilot.new()
	root.add_child(p)
	p.setup()
	for strength in [.08,.48,1.]:
		for direction in 8:
			var push := Vector3.BACK.rotated(Vector3.UP,direction*PI/4.)
			for gait in 3:
				for slope in [Vector3.UP,Vector3(.12,1.,-.09).normalized()]:
					check_case(p,push,strength,gait,slope)
	print("Suit motion cases=",cases," failed=",failed," link error=",worst_length," minimum sole=",lowest_boot," minimum joint=",lowest_joint," max head step=",max_jump)
	quit(0 if failed==0 and worst_length<.001 and lowest_boot>-.001 and lowest_joint>-.001 and max_jump<.34 else 1)

func check_case(p: Pilot, push: Vector3, power: float, gait: int, floor_normal: Vector3) -> void:
	var pose := Pose.new()
	var yaw := -.57
	p.stand()
	p.animate(.18,yaw,-.2,Vector3(1.,-36. if gait==2 else 0.,-8.),gait==1,false,gait==0,3.)
	var start := p.head.global_position
	pose.capture(p,yaw,push,power,gait==2)
	var air := 0. if gait==2 else .24+.32*power
	var okay := true
	for frame in 173:
		var t := frame/60.
		var down := maxf(0.,t-air)
		var rise := clampf((down-.8)/1.19,0.,1.)
		var n := Vector3.UP.slerp(floor_normal,smoothstep(0.,.19,down))
		pose.draw(p,t,minf(t,air),down,rise,n,yaw,false)
		var head := p.head.global_position
		if frame==0:okay=okay and start.distance_to(head)<.001
		max_jump=maxf(max_jump,start.distance_to(head))
		start=head
		var settled := down>.48 and down<.79
		if settled:
			okay=okay and head.dot(n)<.49 and (head-p.torso.global_position).dot(push)>.47
		for i in 2:
			var knee := p.knees[i].global_position
			var elbow := p.elbows[i].global_position
			var foot := p.feet[i].global_transform
			okay=okay and knee.is_finite() and elbow.is_finite() and head.is_finite() and foot.is_finite()
			worst_length=maxf(worst_length,absf(knee.distance_to(p.legs[i].global_position)-.424))
			worst_length=maxf(worst_length,absf(knee.distance_to(foot.origin)-.414))
			worst_length=maxf(worst_length,absf(elbow.distance_to(p.arms[i].global_position)-.32))
			if down>.45 and rise<.75:
				lowest_joint=minf(lowest_joint,minf(knee.dot(n),elbow.dot(n)))
				for j in 12:
					var u := j*TAU/12.
					var sole := foot*Vector3(.083*cos(u),-.121,.161*sin(u)-.054)
					lowest_boot=minf(lowest_boot,sole.dot(n))
	okay=okay and p.torso.position.y>.95 and p.basis.z.dot(Vector3.BACK.rotated(Vector3.UP,yaw))>.999
	cases+=1
	if not okay:
		failed+=1
		push_error("Suit pose failed for impulse %s, force %f, initial pose %d, normal %s"%[push,power,gait,floor_normal])
