extends Node3D

const Sidewalks = preload("res://game/sidewalks.gd")
const CrowdRender = preload("res://game/crowd_render.gd")
const Terrain = preload("res://game/terrain.gd")
const Sound = preload("res://game/sound.gd")
const Damage = preload("res://game/pedestrian_damage.gd")
const FallRig = preload("res://game/fall_rig.gd")
const Skills = preload("res://game/skills.gd")
const MASK := 16
const INSPECT_ONLY := 32
const LIMITS := [104,184,280]
const RANGE := [128.,180.,238.]
enum State { WALK, ENTER, INSIDE, EXIT, FLEE, FALL, SHELTERED, DEAD }

# The visual and aiming capsule belong to the same walker. Areas do not
# block players, vehicles, debris, the shoulder camera or fast travel.
class Walker extends Area3D:
	var route: Sidewalks.Route
	var ordinal := 0
	var reporting := ""
	var talking := false
	var door: Sidewalks.Entrance
	var state := State.WALK
	var collider := CollisionShape3D.new()
	var along := 0.
	var lane := 0.
	var sign_dir := 1.
	var speed := 1.4
	var timer := 0.
	var visit_after := 0.
	var into := 0.
	var panic := 0.
	var hp := Damage.MAX_HP
	var rig: FallRig
	var last_damage := 0
	var hit_flash := 0.
	var return_to := Vector3.ZERO
	var pause_time := 0.
	var yaw := 0.
	var phase := 0.
	var stride := 1.
	var down := 0.
	var height := 1.
	var width := 1.
	var style := 0
	var dye := 0

	func setup(r: Sidewalks.Route) -> void:
		route=r
		collision_mask=0
		collision_layer=MASK
		monitoring=false
		var shape := CapsuleShape3D.new()
		shape.height=1.72*height
		shape.radius=.258*height
		collider.shape=shape
		add_child(collider)
		align_shape()

	func align_shape() -> void:
		if rig:
			collider.position=rig.pelvis()-position
			collider.basis=rig.bones[0].basis.orthonormalized()
		else:
			collider.position=Vector3.UP*(height*.86)
			collider.basis=Basis.IDENTITY

	func impact_center() -> Vector3:
		return position+collider.position

	func release_door() -> void:
		if door: door.reserved=false
		door=null
		into=0.

	func identity() -> String:
		return "%d/%d"%[route.index,ordinal]

	func activity() -> String:
		if talking:return "대화 중"
		if not reporting.is_empty():return reporting+" 신고 중"
		match state:
			State.ENTER:return "건물로 들어가는 중"
			State.EXIT:return "대피 중" if panic>0. else "건물에서 나오는 중"
			State.DEAD:return "사망"
			State.FALL:return "일어나는 중" if timer<FallRig.RISE else "충격으로 넘어짐"
			State.FLEE:return "대피 중"
		return "잠시 멈춤" if pause_time>0. else "걷는 중"

var paths := Sidewalks.new()
var audio: Sound
var render := CrowdRender.new()
var groups := {}
var doors: Array[Sidewalks.Entrance]=[]
var walkers: Array[Walker]=[]
var just_hurt: Array[Walker]=[]
var rng := RandomNumberGenerator.new()
var center := Vector3.INF
var player := Vector3.ZERO
var quality := -1
var entries := 0
var exits := 0
var falls := 0
var escapes := 0
var deaths := 0
# Route and ordinal identify each visitor between streaming passes.
# Persist injured walkers without keeping physics objects in remote districts.
var history := {}
var stations: Array[Sidewalks.Route]=[]

func setup(houses, sound: Sound) -> void:
	audio=sound
	paths.setup(houses)
	# A small stretch of sand for each resident. Reserve their places before
	# filling the ordinary crowd budget, even on the lowest graphics setting.
	for id in 4:
		var r := Sidewalks.Route.new()
		var at: Vector2=Skills.SITES[id]
		r.index=paths.count+id
		r.client=id
		r.setup([2,[at.x-4.,at.y+8.,at.x+4.,at.y-8.],[]],houses)
		stations.append(r)
	add_child(render)
	render.setup()
	rng.seed=78423

func resident(id: int) -> Walker:
	var route := stations[id]
	return groups[route][0] if groups.has(route) else null

func unavailable(id: int) -> bool:
	var p := resident(id)
	if p:return p.hp==0
	var gone: Dictionary=history.get(stations[id],{})
	return gone.has(0) and gone[0].hp==0

func _retire(r: Sidewalks.Route) -> void:
	for i in groups[r].size():
		var p: Walker=groups[r][i]
		if p.hp<Damage.MAX_HP:
			if not history.has(r):history[r]={}
			history[r][i]={"hp":p.hp,"style":p.style,"dye":p.dye,"height":p.height,
				"width":p.width,"along":p.along,"lane":p.lane,"dir":p.sign_dir,
				"pos":p.position,"yaw":p.yaw,"rig":p.rig if p.hp==0 else null}
		p.collision_layer=0
		p.queue_free()
	for d in r.doors:d.clear()
	groups.erase(r)

func reset() -> void:
	just_hurt.clear()
	for route in groups.keys():_retire(route)
	history.clear()
	deaths=0
	walkers.clear()
	doors.clear()
	render.begin()
	render.finish()
	render.doors(doors,0.)
	entries=0
	exits=0
	falls=0
	escapes=0
	rng.seed=78423
	center=Vector3.INF

func _populate(r: Sidewalks.Route, count: int) -> void:
	var group: Array[Walker]=[]
	var available: Array[Sidewalks.Entrance]=[]
	for d in r.doors:
		if d.usable():available.append(d)
	for i in count:
		var p := Walker.new()
		p.ordinal=i
		if history.has(r) and history[r].has(i):
			var saved: Dictionary=history[r][i]
			p.hp=saved.hp
			p.style=saved.style
			p.dye=saved.dye
			p.height=saved.height
			p.width=saved.width
			p.along=saved.along
			p.lane=saved.lane
			p.sign_dir=saved.dir
			p.yaw=saved.yaw
			p.rig=saved.rig
			p.position=saved.pos if p.hp==0 else r.point(p.along,p.lane)
			p.setup(r)
			if p.hp==0:
				p.state=State.DEAD
				p.collision_layer=INSPECT_ONLY
				p.down=1.
			add_child(p)
			group.append(p)
			continue
		if r.client>=0:
			p.style=[3,1,4,2][r.client]
			p.dye=[8,3,11,5][r.client]
			p.height=[.97,.955,1.05,1.025][r.client]
			p.along=r.length*.5
			p.position=r.center
			p.yaw=atan2(.447,-.894)
			p.phase=r.client*1.7
			p.stride=0.
			p.setup(r)
			add_child(p)
			group.append(p)
			continue
		p.style=rng.randi_range(0,5)
		p.dye=rng.randi_range(0,13)
		if p.style==4:p.dye=[0,4,11][rng.randi_range(0,2)]
		p.height=rng.randf_range(.956,1.089)-.035*(p.style%2)
		p.width=rng.randf_range(.91,1.14)
		p.setup(r)
		p.along=r.length*(i+rng.randf_range(.17,.83))/count
		p.sign_dir=1. if rng.randf()<.5 else -1.
		p.speed=rng.randf_range(1.03,1.71)
		p.lane=p.sign_dir*.294
		p.position=r.point(p.along,p.lane)
		var fwd := r.direction(p.along)*p.sign_dir
		p.yaw=atan2(-fwd.x,-fwd.z)
		p.phase=rng.randf_range(0.,TAU)
		if i==0 and count>1 and not available.is_empty():
			# Start some trips indoors. An actual door opens before the
			# person becomes visible, even on first arrival in a district.
			var d := available[rng.randi_range(0,available.size()-1)]
			d.reserved=true
			p.door=d
			p.along=d.along
			p.into=1.
			p.state=State.INSIDE
			p.timer=rng.randf_range(.85,5.7)
			p.collision_layer=0
		add_child(p)
		group.append(p)
	groups[r]=group

func _stream(at: Vector3, level: int) -> void:
	center=at
	quality=level
	var nearby := paths.nearby(at,RANGE[level])
	var limit: int=LIMITS[level]
	var selected := {}
	var free := limit
	for r in stations:
		if r.center.distance_to(at)<RANGE[level]+16.:
			selected[r]=1
			free-=1
	for r in nearby:
		if free<=0:break
		var spacing: float=[41.,28.,14.,8.2][r.tier]
		var count := maxi(1,roundi(r.length/spacing))
		if not r.doors.is_empty():count=maxi(count,2)
		if groups.has(r):count=groups[r].size()
		if count>free:continue
		selected[r]=count
		free-=count
	for old in groups.keys():
		if not selected.has(old):_retire(old)
	walkers.clear()
	doors.clear()
	for r in selected:
		if not groups.has(r):_populate(r,selected[r])
		walkers.append_array(groups[r])
		doors.append_array(r.doors)

func _start_visit(p: Walker, before: float) -> void:
	for d in p.route.doors:
		if (d.along-before)*p.sign_dir<0. or (d.along-p.along)*p.sign_dir>0.:continue
		if d.reserved or not d.usable() or rng.randf()>(.51 if d.shop else .39):continue
		d.reserved=true
		p.door=d
		p.along=d.along
		p.into=0.
		p.state=State.ENTER
		return

func _street(p: Walker, dt: float) -> void:
	if not p.reporting.is_empty():return
	if p.talking and p.state==State.WALK:
		var delta := player-p.position
		p.yaw=lerp_angle(p.yaw,atan2(-delta.x,-delta.z),1.-exp(-dt*12.))
		return
	var running := p.state==State.FLEE
	if running and p.panic<=0.:
		p.state=State.WALK
		running=false
	if not running and p.route.client>=0:
		p.along=move_toward(p.along,p.route.length*.5,dt*p.speed)
		p.lane=move_toward(p.lane,0.,dt)
		p.position=p.route.point(p.along,p.lane)
		var offset := player-p.position
		if offset.length_squared()<36. and offset.length_squared()>.09:
			p.yaw=lerp_angle(p.yaw,atan2(-offset.x,-offset.z),1.-exp(-dt*6.))
		return
	if not running and p.pause_time>0.:
		p.pause_time-=dt
		return
	var speed := p.speed+2.92 if running else p.speed
	var before := p.along
	# Keep a gap behind slower pedestrians, including during an evacuation.
	for other: Walker in groups[p.route]:
		if other==p or other.sign_dir!=p.sign_dir or other.state!=p.state:continue
		var gap := (other.along-p.along)*p.sign_dir
		if gap>0. and gap<1.35:
			speed=minf(speed,(other.speed+(2.92 if running else 0.))*clampf(gap-.43,0.,1.))
	if speed<.02:return
	p.along=clampf(p.along+dt*speed*p.sign_dir,0.,p.route.length)
	if absf(p.along-before)<.0001:
		if running:return
		p.pause_time=.52+.14*p.dye
		p.sign_dir=-p.sign_dir
	var lane := p.sign_dir*(.302+.046*sin(p.along*.45+p.dye))
	var offset := player-p.position
	if offset.length_squared()<6.25:
		var across := p.route.direction(p.along).cross(Vector3.UP)
		var side := offset.dot(across)+p.lane
		if absf(side-lane)<.78:
			lane=clampf(side+(.87 if lane>=side else -.87),-.56,.56)
	p.lane=move_toward(p.lane,lane,dt*1.23)
	if not running and p.visit_after<=0.:_start_visit(p,before)
	p.position=p.route.point(p.along,p.lane)

func _doorway(p: Walker,dt: float) -> void:
	var d := p.door
	if not d.usable():
		if p.state==State.INSIDE:
			p.state=State.SHELTERED
			p.release_door()
			return
		p.state=State.EXIT
		p.panic=maxf(5.,p.panic)
	if p.state==State.INSIDE:
		if p.timer<.56:d.hold=.64
		if p.timer>0.:return
		p.state=State.EXIT
		p.sign_dir=1. if rng.randf()<.5 else -1.
		p.yaw=atan2(-d.normal.x,-d.normal.z)
		p.collision_layer=MASK
		exits+=1
	var entering := p.state==State.ENTER
	var speed := p.speed if p.panic<=0. else 3.24
	p.into=move_toward(p.into,1. if entering else 0.,dt*speed/(d.travel+.32))
	var lane := p.route.point(p.along,p.lane)
	p.position=lane.lerp(d.threshold-d.normal*.32,p.into)
	var left := (1.-p.into)*(d.travel+.32)
	if left<1.96:d.hold=.68
	var floor_y := Terrain.height(p.position.x,p.position.z)
	p.position.y=lerpf(floor_y,d.threshold.y+.125,1.-smoothstep(.82,1.42,left))
	if entering and p.into>=1.:
		p.state=State.INSIDE
		p.collision_layer=0
		p.timer=rng.randf_range(4.2,12.)
		p.stride=0.
		entries+=1
	elif not entering and p.into<=0.:
		p.release_door()
		p.state=State.FLEE if p.panic>0. else State.WALK
		p.visit_after=rng.randf_range(6.,13.)

func _fall(p: Walker, dt: float) -> void:
	var rig := p.rig
	if p.state==State.DEAD and rig.settled:return
	if p.state==State.FALL and p.timer<=FallRig.RISE:
		if not rig.rising:
			# Return to the closest point of the same clear sidewalk.
			var floor_at := p.position*Vector3(1,0,1)
			p.along=p.route.curve.get_closest_offset(floor_at)
			var tangent := p.route.direction(p.along)
			var offset := floor_at-p.route.curve.sample_baked(p.along)
			p.lane=clampf(offset.dot(tangent.cross(Vector3.UP)),-3.9,3.9)
			p.return_to=p.route.point(p.along,p.lane)
			# Stand in the body's current orientation before turning to run.
			var right := rig.bones[0].basis.x
			if absf(right.y)<.95:p.yaw=atan2(-right.z,right.x)
		rig.recover(clampf(1.-p.timer/FallRig.RISE,0.,1.),p.yaw,p.return_to)
	else:
		rig.advance(dt)
		if rig.landed:
			if player.distance_squared_to(p.position)<100.:audio.play_at("step",p.position,.57)
			rig.landed=false
	var hip := rig.pelvis()
	p.position=Vector3(hip.x,Terrain.height(hip.x,hip.z),hip.z)
	p.down=clampf(1.-absf(rig.bones[0].basis.y.y),0.,1.)
	if p.state==State.FALL and p.timer<=0.:
		p.rig=null
		p.position=p.return_to
		p.state=State.FLEE
		p.down=0.
		p.stride=0.
	p.align_shape()

func _step(p: Walker, dt: float) -> void:
	if p.state==State.SHELTERED:return
	p.hit_flash=maxf(0.,p.hit_flash-dt)
	if p.state==State.DEAD:
		_fall(p,dt)
		render.person(p,player)
		return
	p.timer-=dt
	p.panic=maxf(0.,p.panic-dt)
	p.visit_after-=dt
	var from := p.position
	match p.state:
		State.WALK,State.FLEE:_street(p,dt)
		State.FALL:_fall(p,dt)
		_:_doorway(p,dt)
	if p.state==State.INSIDE or p.state==State.SHELTERED:return
	var delta := p.position-from
	delta.y=0.
	var speed := delta.length()/dt
	if p.state==State.FALL:speed=0.
	elif speed>.06:
		p.yaw=lerp_angle(p.yaw,atan2(-delta.x,-delta.z),1.-exp(-dt*16.))
	var pace := minf(1.,speed*1.7)+smoothstep(1.9,4.1,speed)
	p.stride=move_toward(p.stride,pace,dt*7.)
	var old_phase := p.phase
	p.phase=fmod(p.phase+dt*maxf(.71,speed*lerpf(4.52,2.72,smoothstep(1.75,4.,speed))),TAU)
	if speed>.6 and p.position.distance_squared_to(player)<64. and cos(old_phase)*cos(p.phase)<=0.:
		audio.play_at("step",p.position,.14 if speed>2. else .075)
	render.person(p,player)

func step(dt: float, at: Vector3, level: int) -> void:
	player=at
	if quality!=level or center.distance_squared_to(at)>16.*16.:_stream(at,level)
	render.begin()
	for p in walkers:_step(p,dt)
	render.finish()
	for d in doors:
		if d.hold>0. and d.open<=0. and d.usable() and d.threshold.distance_squared_to(at)<100.:
			audio.play_at("slide",d.threshold+Vector3.UP*2.,.52)
	render.doors(doors,dt)

func _injure(p: Walker, space: PhysicsDirectSpaceState3D, direction: Vector3, amount: int, attack: int) -> void:
	p.last_damage=mini(p.hp,amount)
	p.hp-=p.last_damage
	p.hit_flash=1.35
	if p.hp>0 and amount<Damage.KNOCKDOWN:return
	var severity: float=float(amount)/Damage.PEAK[attack]
	var force: float=Damage.IMPULSE[attack]*(.35+.65*severity)/p.width
	if p.door:
		p.door.hold=.74
		p.release_door()
	if not p.rig:
		p.rig=FallRig.new()
		p.rig.start(p,space,direction,force)
		falls+=1
	else:
		p.rig.impulse(space,direction,force)
	p.stride=0.
	p.pause_time=0.
	if p.hp==0:
		p.state=State.DEAD
		p.collision_layer=INSPECT_ONLY
		p.timer=0.
		p.panic=0.
		deaths+=1
	else:
		p.state=State.FALL
		p.timer=2.19+.47*severity+.022*p.dye

func react(point: Vector3, radius: float, attack: int, source := Vector3.INF, struck: Walker=null) -> bool:
	just_hurt.clear()
	var affected := false
	var alert: float=radius+Damage.ALERT[attack]
	var space := get_world_3d().direct_space_state
	var travel := point.distance_to(source) if source.is_finite() else 0.
	for p in walkers:
		if p.state==State.SHELTERED or p.state==State.DEAD:continue
		if p.state==State.INSIDE:
			if point.distance_squared_to(p.door.threshold)<alert*alert:p.timer=maxf(p.timer,5.)
			continue
		# Distance to the oriented capsule, including when prone. A hit on
		# the visible surface gives full damage regardless of body height.
		var chest := p.impact_center()
		if chest.distance_squared_to(point)>(alert+1.)*(alert+1.):continue
		var axis := p.collider.basis.y*(p.height*.602)
		var nearest := Geometry3D.get_closest_point_to_segment(point,chest-axis,chest+axis)
		var distance := maxf(0.,point.distance_to(nearest)-.258*p.height)
		if distance> alert:continue
		var amount := Damage.damage(attack,distance,radius,travel)
		if attack==Damage.PUNCH:amount=int(Damage.PEAK[attack]) if p==struck else 0
		if amount>0 and distance>.01:
			var from := point.move_toward(chest,.06)+Vector3.UP*.036
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from,chest,1)).is_empty():
				amount=0
		var tangent := p.route.direction(p.along)
		var away := chest-point
		if distance<.035 and travel>.1 and attack in [0,1,Damage.PUNCH]:away=point-source
		away.y=0.
		if away.length_squared()<.001:away=tangent*p.sign_dir
		away=away.normalized()
		if absf(tangent.dot(away))>.08:p.sign_dir=signf(tangent.dot(away))
		p.panic=maxf(p.panic,4.7+3.7*(1.-distance/alert))
		p.visit_after=p.panic+3.
		if amount>0:
			just_hurt.append(p)
			p.reporting=""
			_injure(p,space,away,amount,attack)
			affected=true
		if p.state==State.WALK or p.state==State.ENTER:
			p.state=State.EXIT if p.door else State.FLEE
			escapes+=1
	return affected
