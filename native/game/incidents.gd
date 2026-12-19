extends RefCounted

const People = preload("res://game/pedestrians.gd")
const Target = preload("res://game/target.gd")
const BUILDING_LIMIT := 10
const DEATH_LIMIT := 20
const REPORT_TIME := 1.8
const SIGHT := 115.
const WINDOW := 10.
const NEIGHBORHOOD := 70.

var caller: People.Walker
var service := ""
var remaining := 0.
var recent := {}
var last_damage := -100.
var report_point := Vector3.INF
var last_point := Vector3.INF

func end_call() -> void:
	report_point=Vector3.INF
	if is_instance_valid(caller):caller.reporting=""
	caller=null
	remaining=0.
	service=""

func clear() -> void:
	end_call()
	recent.clear()
	last_damage=-100.
	last_point=Vector3.INF

func _key(person: People.Walker) -> String:
	# Route and ordinal stay stable across crowd streaming.
	return "%d/%d"%[person.route.get_instance_id(),person.ordinal]

func _sees(sim, eye: Vector3, spot: Vector3, house: Target=null) -> bool:
	if eye.distance_squared_to(spot)>SIGHT*SIGHT:return false
	var result: Dictionary=sim.cast(eye,spot,1)
	return not result.found or (house!=null and result.target==house) or spot.distance_squared_to(result.point)<.16

# Gather testimony before any wall is removed. A single witness must see
# the damaged structure or two distinct casualties from this local incident.
func observe(sim, spot: Vector3, house: Target, dispatched: bool) -> void:
	var crowd: People=sim.pedestrians
	if not house and crowd.just_hurt.is_empty():return
	last_damage=sim.time
	last_point=spot
	if dispatched:return
	for key in recent.keys():
		if sim.time-recent[key].time>WINDOW:recent.erase(key)
	for p in crowd.just_hurt:
		recent[_key(p)]={"time":sim.time,"point":p.impact_center()}
	if is_instance_valid(caller) and not caller.reporting.is_empty():return
	end_call()
	if not house and recent.size()<2:return
	var local: Array[Vector3]=[]
	for incident in recent.values():
		if spot.distance_squared_to(incident.point)<NEIGHBORHOOD*NEIGHBORHOOD:
			local.append(incident.point)
	if not house and local.size()<2:return
	var best := INF
	for p in crowd.walkers:
		if p.state!=People.State.WALK and p.state!=People.State.FLEE:continue
		if recent.has(_key(p)) or p.hp<=0:continue
		var eye := p.position+Vector3.UP*1.57*p.height
		var distance := eye.distance_squared_to(spot)
		if distance>=best or distance>SIGHT*SIGHT:continue
		var line := ""
		if house and _sees(sim,eye,spot,house):
			line="119"
		elif local.size()>=2:
			var seen := 0
			for injury in local:
				if _sees(sim,eye,injury):seen+=1
				if seen>=2:
					line="112"
					break
		if line.is_empty():continue
		best=distance
		caller=p
		service=line
	if caller:
		report_point=spot
		caller.reporting=service
		caller.yaw=atan2(caller.position.x-spot.x,caller.position.z-spot.z)
		remaining=REPORT_TIME
		sim.audio.play_fx("ui",.52)

func advance(dt: float) -> bool:
	if service.is_empty():return false
	# A witness who leaves the streamed district finishes the call offscreen.
	# A hit to a loaded caller interrupts it immediately.
	if is_instance_valid(caller) and (caller.hp==0 or caller.reporting.is_empty()):
		end_call()
		return false
	remaining=maxf(0.,remaining-dt)
	return remaining<=0.
