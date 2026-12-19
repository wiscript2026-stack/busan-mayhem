extends SceneTree

# Repeatable motion test on flat ground, independent of map and frame rate.
const Rig = preload("res://game/fall_rig.gd")
const Terrain = preload("res://game/terrain.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Terrain.grid.resize(561*431)
	Terrain.grid.fill(0.)
	var failures := 0
	var max_error := 0.
	var cases := 0
	for speed in [2.,2.9,6.2,7.4,8.1]:
		for angle in [0.,PI*.25,PI*.5,PI*.79,PI,PI*1.5]:
			for phase in [0.,1.57,3.14,4.71]:
				var pose := {"height":1.02,"width":1.,"position":Vector3.ZERO,"yaw":0.,"stride":1.,"phase":phase}
				var dir := Vector3.BACK.rotated(Vector3.UP,angle)
				var rig := Rig.new()
				rig.start(pose,root.world_3d.direct_space_state,dir,speed)
				var stable := true
				for frame in 114:
					rig.advance(1./60.)
					for bone in rig.bones:
						stable=stable and bone.is_finite()
					for j in [4,8]:
						max_error=maxf(max_error,absf(rig.points[j].distance_to(rig.points[j+1])-.367))
						max_error=maxf(max_error,absf(rig.points[j+2].distance_to(rig.points[j+3])-.333))
				if not stable or not rig.settled or rig.pelvis().y>.38 or rig.pelvis().dot(dir)<=0. or absf(rig.torso.y.y)>.44:
					failures+=1
					push_error("Fall failed for speed %f, direction %f, phase %f"%[speed,angle,phase])
				cases+=1
	print("Fall cases=",cases," failed=",failures," maximum length error (m)=",max_error)
	quit(0 if failures==0 and max_error<.001 else 1)
