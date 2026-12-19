extends Node3D

const Coast = preload("res://game/coast.gd")
const City = preload("res://game/city.gd")
const Pedestrians = preload("res://game/pedestrians.gd")
const Dispatch = preload("res://game/dispatch.gd")
const PlayerDamage = preload("res://game/player_damage.gd")
const BuildingDamage = preload("res://game/building_damage.gd")
const Target = preload("res://game/target.gd")
const Effects = preload("res://game/effects.gd")
const Sound = preload("res://game/sound.gd")
const Skills = preload("res://game/skills.gd")
const COOLDOWNS = [.35,.14,3.6,4.25,.45]
const POWERS = Skills.NAMES
const REACH := 1.85
var skills := Skills.new()
const Objectives = preload("res://game/objectives.gd")
var objectives := Objectives.new()
var talk := preload("res://game/conversation.gd").new()
var gloves := preload("res://game/gauntlets.gd").new()
var punch_wait := -1.
var hold_fire := false
var impact_flash := 0.
const START = Vector3(-1680,84,419)

var coast := Coast.new()
var city := City.new()
var pedestrians := Pedestrians.new()
var dispatch := Dispatch.new()
var impacts := PlayerDamage.new()
var reaction := preload("res://game/knockdown.gd").new()
var fx := Effects.new()
var body := CharacterBody3D.new()
var camera := preload("res://game/view_rig.gd").new()
var pilot := preload("res://game/pilot.gd").new()
var reflection := preload("res://game/reflection.gd").new()
var audio: Sound
var flying := true
var swimming := false
var boosted := false
var yaw := -.92
var pitch := -.115
var shake := 0.0
var headbob := 0.0
var step_at := 0.0
var score := 0
var combo := 0
var destroyed := 0
var percent := 0.0
var info := false
var observed: Pedestrians.Walker
var street := ""
var check_street_at := 0.
var last_score := -8.0
var gained := 0
var time := 0.0
var hint_to := 10.0
var message := ""
var message_to := 0.0
var power := Skills.FIST
var hit: Dictionary = {}
var shots: Array = []
var cooldown: Array[float] = [0.,0.,0.,0.,0.]
var settings: Dictionary
var flash := 0.0
var shock := false
var jump := false
var fire := false
var queued_wave := false
var travel_pending := Vector2.INF
var ram_at := 0.0
var impact_at := -1.
var auto := false
var test_dir := Vector3.ZERO
var test_boost := false

func setup(sound: Sound, options: Dictionary, testing: bool) -> void:
	process_mode=Node.PROCESS_MODE_PAUSABLE
	audio=sound
	settings=options
	skills.setup(settings)
	auto=testing
	add_child(coast)
	coast.setup()
	add_child(city)
	city.create(coast)
	add_child(pedestrians)
	pedestrians.setup(city.houses,audio)
	add_child(objectives)
	add_child(fx)
	fx.setup(coast.grain,city.houses.size())
	add_child(body)
	body.collision_layer=8
	body.collision_mask=1
	body.floor_snap_length=.32
	body.floor_max_angle=deg_to_rad(48.)
	body.max_slides=6
	var capsule := CapsuleShape3D.new()
	capsule.radius=PlayerDamage.RADIUS
	capsule.height=1.91
	var shape := CollisionShape3D.new()
	shape.position=PlayerDamage.CENTER
	shape.shape=capsule
	body.add_child(shape)
	body.position=START
	add_child(dispatch)
	dispatch.setup(self)
	body.add_child(pilot)
	pilot.setup()
	reaction.setup(self)
	body.add_child(camera)
	camera.setup()
	camera.add_child(gloves)
	gloves.setup()
	camera.rotation=Vector3(pitch,yaw,0)
	add_child(reflection)
	reflection.setup(city,coast)
	apply_settings()
	if skills.current()>=0:_beach_start()

# Keep the current quest giver in front of the player on restart.
func _beach_start() -> void:
	flying=false
	var id := skills.current()
	var facing := Vector3(-1,0,2).normalized()
	body.position=pedestrians.stations[id].center+facing*2.57
	body.position.y=Coast.height(body.position.x,body.position.z)+.05
	pedestrians.step(1./60.,body.position,settings.quality)
	yaw=atan2(facing.x,facing.z)
	pitch=-.16

func apply_settings() -> void:
	coast.set_hour(settings.hour)
	coast.set_quality(settings.quality)

func reset() -> void:
	talk.close(self)
	punch_wait=-1.
	impact_flash=0.
	pilot.punch_age=1.
	skills.award_time=0.
	reaction.reset(self)
	fx.clear()
	dispatch.reset()
	city.reset()
	pedestrians.reset()
	observed=null
	reflection.changed=true
	shots.clear()
	body.position=START
	body.velocity=Vector3.ZERO
	flying=true
	swimming=false
	boosted=false
	check_street_at=0.
	time=0.
	score=0
	last_score=-8.
	gained=0
	ram_at=0.
	impact_at=-1.
	impacts.reset()
	step_at=0.
	combo=0
	destroyed=0
	percent=0.
	power=Skills.FIST
	shake=0.
	flash=0.
	hint_to=10.
	message_to=0.
	yaw=-.92
	pitch=-.115
	coast.ocean.set_shader_parameter("clock",0.0)
	travel_pending=Vector2.INF
	cooldown.fill(0.)
	clear_input()
	if skills.current()>=0:_beach_start()

func clear_input() -> void:
	jump=false
	fire=false
	queued_wave=false

func mode() -> String:
	if reaction.active():return reaction.status()
	return "비행" if flying else ("수영" if swimming else "보행")

func perspective() -> String:
	return "3인칭" if settings.third_person else "1인칭"

func notify(text: String, duration := 1.25) -> void:
	message=text
	message_to=time+duration

func change_flight() -> void:
	if reaction.active() or talk.active:return
	flying=not flying
	body.velocity.y=13.0 if flying else minf(body.velocity.y,0.)
	audio.play_fx("wave",.29)
	notify(mode()+" 모드")

func select(index: int) -> void:
	if talk.active or index not in Skills.TOOLS:return
	if not skills.has(index):
		notify(POWERS[index]+" 잠김   ·   "+skills.goal(index),2.1)
		return
	power=index
	audio.play_fx("ui")
	notify(POWERS[power],.72)

func cycle(direction: int) -> void:
	var current := Skills.TOOLS.find(power)
	for step in range(1,Skills.TOOLS.size()+1):
		var id: int=Skills.TOOLS[posmod(current+direction*step,Skills.TOOLS.size())]
		if skills.has(id):
			select(id)
			return

func request_wave() -> void:
	if talk.active:return
	if skills.has(3):queued_wave=true
	else:notify("충격파 잠김   ·   "+skills.goal(3),2.1)

func look(dx: float,dy: float) -> void:
	yaw-=dx*.00208*settings.sensitivity
	pitch=clampf(pitch-dy*.00208*settings.sensitivity,-1.537,1.537)

func cast(a: Vector3, to: Vector3, mask := 3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a,to,mask)
	q.hit_from_inside=true
	q.collide_with_areas=(mask & (Pedestrians.MASK|Pedestrians.INSPECT_ONLY|Objectives.Prop.LAYER))!=0
	var result := get_world_3d().direct_space_state.intersect_ray(q)
	if result.is_empty():
		return {"point":to,"target":null,"found":false}
	if result.collider.collision_layer==Objectives.Prop.LAYER:
		return {"point":result.position,"target":null,"found":true,"job":result.collider.get_meta("job"),"step":result.collider.get_meta("step")}
	return {"point":result.position,"target":result.collider as Target,"found":true,"pedestrian":result.collider as Pedestrians.Walker}

func _travel() -> void:
	talk.close(self)
	punch_wait=-1.
	pilot.punch_age=1.
	reaction.reset(self)
	impacts.reset()
	var point := Vector3(clampf(travel_pending.x,-2796,2796),590,clampf(travel_pending.y,-2146,2146))
	var p: Vector3 = cast(point,point+Vector3.DOWN*650,1).point
	if flying: p.y=maxf(74,p.y+31)
	body.position=p+Vector3.UP*.14
	body.velocity=Vector3.ZERO
	yaw=atan2(p.x,p.z-411.)
	pitch=-.24 if flying else -.035
	travel_pending=Vector2.INF
	notify(Coast.district(p))

func _key(k: Key) -> int:
	return 0 if auto else int(Input.is_physical_key_pressed(k))

# Sweep the whole capsule, including at the 162 m/s boost speed. Resolve the
# inward velocity at contact, keeping vertical travel and glancing movement.
func _fly(dt: float) -> void:
	var motion := body.velocity*dt
	for slide in 4:
		if motion.length_squared()<.0000001:break
		var contact := body.move_and_collide(motion,false,.012)
		if not contact:break
		var normal := contact.get_normal()
		var speed := -body.velocity.dot(normal)
		if speed<=0.:break
		impacts.solid(self,body.velocity,normal,contact.get_collider())
		motion=contact.get_remainder().slide(normal)
		var head_on := speed>body.velocity.length()*.94
		body.velocity=body.velocity.slide(normal)
		if head_on:
			body.velocity=Vector3.ZERO
			break

func _move(dt: float) -> void:
	if talk.active and not is_instance_valid(talk.partner):talk.close(self)
	if talk.active and not reaction.active():
		clear_input()
		var target: Vector3=talk.partner.position+Vector3.UP*talk.partner.height*1.5
		var direction := (target-body.position-Vector3.UP*Coast.EYE).normalized()
		var weight := 1.-exp(-dt*10.)
		yaw=lerp_angle(yaw,atan2(-direction.x,-direction.z),weight)
		pitch=lerpf(pitch,asin(direction.y),weight)
		body.velocity=Vector3.DOWN*.5 if not flying else Vector3.ZERO
		if not flying:body.move_and_slide()
		_view(dt,Vector3.ZERO,0.)
		return
	yaw-=(_key(KEY_RIGHT)-_key(KEY_LEFT))*dt*2.16
	pitch=clampf(pitch+(_key(KEY_UP)-_key(KEY_DOWN))*dt*1.65,-1.537,1.537)
	if reaction.active():
		clear_input()
		reaction.step(self,dt)
		_view(dt,Vector3.ZERO,0.)
		return
	var p := body.position
	var x := _key(KEY_D)-_key(KEY_A)
	var f := _key(KEY_W)-_key(KEY_S)
	var up := _key(KEY_SPACE)-_key(KEY_C)
	var wish := Vector3(x,up if flying else 0,-f).rotated(Vector3.UP,yaw)
	if auto: wish=test_dir
	wish=wish.limit_length(1.)
	boosted=(_key(KEY_SHIFT)!=0 or test_boost) and wish.length_squared()>.1
	var pace := (162. if boosted else 50.) if flying else (18.5 if boosted else 8.25)
	if swimming and not flying: pace*=.75
	var v := body.velocity
	var accel := 1.-exp(-dt*(9. if flying else 17.))
	v.x=lerpf(v.x,wish.x*pace,accel)
	v.z=lerpf(v.z,wish.z*pace,accel)
	if flying:
		v.y=lerpf(v.y,wish.y*pace*.86,accel)
	else:
		v.y=9.7 if jump and body.is_on_floor() else maxf(-66.,v.y-32.*dt)
	jump=false
	body.velocity=v
	body.motion_mode=CharacterBody3D.MOTION_MODE_FLOATING if flying else CharacterBody3D.MOTION_MODE_GROUNDED
	if flying and boosted and time>ram_at:
		var ahead := p+Vector3.UP*.95
		var ray := cast(ahead,ahead+wish*3.68)
		# Vehicle rams use the actual swept contact, not this look-ahead ray.
		if ray.target and ray.target.layer==2 and not ray.target.kind in PlayerDamage.VEHICLES:
			detonate(ray.point,12.,ray.target,4)
			ram_at=time+.09
	if flying:
		_fly(dt)
		objectives.flight(self,p,body.position)
	else:
		body.move_and_slide()
		for i in body.get_slide_collision_count():
			var contact := body.get_slide_collision(i)
			impacts.solid(self,v,contact.get_normal(),contact.get_collider())
			v=v.slide(contact.get_normal())
	_view(dt,wish,pace)

func _view(dt: float, wish: Vector3, pace: float) -> void:
	body.position=body.position.clamp(Vector3(-2796,-2,-2146),Vector3(2796,515,2146))
	swimming=not flying and body.position.y< -1.1 and body.is_on_floor()
	var bob := 0.
	if not reaction.active() and not flying and body.is_on_floor() and wish.length_squared()>.01:
		headbob+=dt*pace*1.48
		bob=sin(headbob)*.052
		if time>step_at:
			audio.play_fx("step",.29)
			step_at=time+(.225 if boosted else .39)
	shake*=exp(-7*dt)
	flash*=exp(-8*dt)
	var amplitude := minf(shake,.8) if settings.shake else 0.0
	var angles := Vector3(pitch+randf_range(-.019,.019)*amplitude,yaw,randf_range(-.024,.024)*amplitude)
	var bump := randf_range(-.15,.15)*amplitude
	if reaction.active() and not settings.third_person and settings.shake:angles.z+=reaction.roll
	camera.update_pose(dt,angles,settings.third_person,boosted and (not flying or body.velocity.length()>25.),bob*(.18 if settings.third_person else 1.)+bump,swimming,reaction.eye_height if reaction.active() else -1.)
	pilot.visible=camera.show_pilot
	# Keep the starting pose current when switching views during a fall.
	if not reaction.active():
		pilot.animate(dt,yaw,pitch,body.velocity,flying,swimming,body.is_on_floor(),time-impact_at)
	pilot.contact_shadows(body,not flying and not swimming and body.is_on_floor(),reaction.active())
	gloves.pose(pilot,not settings.third_person and power==Skills.FIST and not reaction.active() and not swimming and not talk.active)
	audio.air(.038+body.velocity.length()*.0047)

func _aim(mask := 3|Pedestrians.MASK|Objectives.Prop.LAYER) -> Dictionary:
	var at := camera.global_position
	var crosshair := cast(at,at-camera.global_basis.z*3900.,mask)
	if not camera.third_person: return crosshair
	# The camera may see around a corner. Resolve cover from the player too.
	var point: Vector3=crosshair.point
	var sight := cast(camera.eye,point,mask)
	return sight if sight.found else crosshair

func _inspect() -> void:
	if not info:
		observed=null
		return
	# The inspection ray can see casualties. They never intercept shots.
	var focus := _aim(3|Pedestrians.MASK|Pedestrians.INSPECT_ONLY)
	var person: Pedestrians.Walker=focus.get("pedestrian")
	if person:
		observed=person
	elif not is_instance_valid(observed) or observed.hit_flash<=0. or observed.is_queued_for_deletion():
		observed=null

func _muzzle(side: float, beam: bool) -> Vector3:
	if not camera.third_person:
		return camera.to_global(Vector3(.39*side if beam else .52,-.36 if beam else -.53,-.31 if beam else -.66))
	var origin := camera.eye+Basis(Vector3.UP,yaw)*Vector3(.32*side,-.42,-.21)
	return cast(camera.eye,origin,1).point

func _punch() -> void:
	# Sweep a short reach from chest level at full extension. The shoulder
	# camera's line of sight is not sufficient to hit past a wall.
	var start := body.position+Vector3.UP*(.82 if swimming else 1.32)
	var aim := -camera.global_basis.z
	var focus: Pedestrians.Walker=hit.get("pedestrian")
	if not focus:focus=talk.nearby
	var destination: Vector3=hit.point
	if is_instance_valid(focus):destination=focus.impact_center()+Vector3.UP*.25
	if start.distance_to(destination)<REACH+.4:aim=start.direction_to(destination)
	var contact := cast(start,start+aim*REACH,3|Pedestrians.MASK)
	if not contact.found:return
	var person: Pedestrians.Walker=contact.get("pedestrian")
	var target: Target=contact.target
	var point: Vector3=contact.point
	if person:
		pedestrians.react(point,.11,Pedestrians.Damage.PUNCH,start,person)
		dispatch.incidents.observe(self,point,null,dispatch.level!=Dispatch.Level.QUIET)
		dispatch.escalate()
	elif target and dispatch.responders.has(target):
		var unit: Dispatch.Unit=dispatch.responders[target]
		if not unit.air and not unit is Dispatch.Vehicle:
			var none: Array[Target]=[]
			dispatch.damage(point,.11,target,Pedestrians.Damage.PUNCH,start,none)
	else:
		fx.puff(point,.18,0.)
	impact_flash=.18
	shake=maxf(shake,.12)
	audio.play_fx("punch",.71)

func _fire() -> void:
	if talk.active or not skills.has(power) or cooldown[power]>0. or punch_wait>=0.:return
	if power==Skills.FIST:
		pilot.jab()
		cooldown[power]=COOLDOWNS[power]
		punch_wait=.13
		audio.play_fx("swing",.46)
		return
	var dst: Vector3 = hit.point
	var target: Target = hit.target
	if power==2 and (not hit.found or absf(dst.x)>2800 or absf(dst.z)>2150):
		notify("도시 안의 건물이나 지면을 조준하세요",.84)
		return
	cooldown[power]=COOLDOWNS[power]
	pilot.action=1.
	if power==1:
		audio.play_fx("laser",.45)
		for side in [-1,1]:
			var a := _muzzle(side,true)
			fx.line(a,dst,.058,Color(2.5,.072,.015),.187)
			fx.line(a,dst,.019,Color(4,2.7,.79),.185)
		if hit.found: detonate(dst,PlayerDamage.ATTACK_RADII[1],target,1,camera.eye)
		if hit.has("job"):objectives.strike(self,hit.job,hit.step,1)
		return
	var rock := power==2
	var from := dst+Vector3(70,263,-47) if rock else _muzzle(1.,false)
	var duration := 1.12 if rock else maxf(.073,from.distance_to(dst)/1100.)
	shots.append({"start":from,"end":dst,"target":target,"age":0.,"life":duration,"rock":rock,"point":from,"found":hit.found,"next":0.})
	if hit.has("job"):shots.back().merge({"job":hit.job,"step":hit.step})
	if rock:
		audio.play_fx("meteor")
		fx.ring(dst+Vector3.UP*.55,PlayerDamage.ATTACK_RADII[2],Color(3.,.22,.02),1.58)
	else: audio.play_fx("blast")

func _projectiles(dt: float) -> void:
	for i in range(shots.size()-1,-1,-1):
		var s: Dictionary=shots[i]
		s.age+=dt
		var u: float = s.age/s.life
		if s.target and s.target.speed!=0 and s.target.live:
			s.end = s.target.position
		if u>=1:
			var attack := 2 if s.rock else 0
			if s.found: detonate(s.end,PlayerDamage.ATTACK_RADII[attack],s.target,attack,s.start)
			if s.has("job"):objectives.strike(self,s.job,s.step,attack)
			shots.remove_at(i)
			continue
		var now: Vector3=s.start.lerp(s.end,u*u if s.rock else u)
		if s.age>=s.next:
			s.next=s.age+.025
			fx.line(s.point,now,3.5 if s.rock else .125,Color(4.,1.23,.27),.095)
			if s.rock: fx.puff(now,14.,1.)
			s.point=now

func detonate(point: Vector3, radius: float, direct: Target, type: int, source := Vector3.INF) -> void:
	if dispatch.hp<=0:return
	# Environment-only collapses and physical rams have no shot origin.
	if source.is_finite():impacts.own_attack(self,point,radius,direct,type)
	var victims: Array[Target] = []
	var supports := []
	var candidates: Array[Target]=[]
	if type==4:
		if direct==null or direct.layer!=2: return
		candidates.append(direct)
	else:
		candidates=city.nearby(point,radius)
	# Check cover before the blast changes the buildings. An impact on
	# open pavement still affects the crowd without generating a score.
	var affected := pedestrians.react(point,radius if type!=4 else 3.2,type,source)
	var damaged_house: Target
	var walls: Dictionary[Target,BuildingDamage.Impact]={}
	for o in candidates:
		if type==4 and dispatch.responders.has(o):continue
		if not o.live: continue
		# A beam leaves a contact mark, not an area demolition charge.
		if type==1 and (o!=direct or (o.layer==1 and not o.map_id)):continue
		var distance := 0.
		if o!=direct:
			if absf(o.position.x-point.x)>radius+o.size.x*.54+(0. if o.map_id else o.size.z*.5): continue
			if absf(o.position.z-point.z)>radius+o.size.z*.54+(0. if o.map_id else o.size.x*.5): continue
			distance=o.distance_to(point)
			if distance>radius: continue
		if o.kind=="house":
			var falloff := 1.-distance/maxf(.001,radius)
			if falloff<.10:continue
			var contact := city.blocks.damage.surface(o,point)
			# Resolve cover while every building still has its pre-blast hull.
			if o!=direct and distance>.2:
				var cover := cast(point.move_toward(contact.at,.09),contact.at,1)
				if cover.found and cover.target!=o and cover.point.distance_to(contact.at)>.12:continue
			city.blocks.damage.strike(o,contact,type,falloff)
			walls[o]=contact
			if not damaged_house or o==direct or contact.scale>walls[damaged_house].scale:
				damaged_house=o
		victims.append(o)
		if o.kind=="tower" or o.kind=="foundation": supports.append(o)
	for support in supports:
		for part in city.bridge:
			if part.parent_pier!=support.parent_pier or part in victims or not part.live: continue
			if part.kind=="arch" or (support.kind=="foundation" and part.kind=="tower"):
				victims.append(part)
	dispatch.incidents.observe(self,point,damaged_house,dispatch.level!=Dispatch.Level.QUIET)
	dispatch.damage(point,radius,direct,type,source,victims)
	var strength := clampf(102./(body.position.distance_to(point)+47.),.25,1.)
	var size: float=[12.,3.,36.,44.,6.][type]
	var water := point.y< -.52 and Coast.height(point.x,point.z)< -1.
	if damaged_house:
		var primary := walls[damaged_house]
		if primary.fresh:
			fx.wall_impact(primary,type)
			if primary.glass:audio.play_fx("glass",strength*.6)
		if type==0:size=5.6
	if type==1 and damaged_house:
		fx.puff(point,.58,.21)
	elif type!=1 or not victims.is_empty():
		if type!=4: fx.burst(point,size,water,type==3,type!=0 or damaged_house==null)
		audio.play_fx("boom",strength*(.45 if type==1 else 1.16))
		shake=maxf(shake,minf(1.,size*strength*.034))
		flash=maxf(flash,minf(.31,size*strength*.009))
		shock=type==3
	elif type==1:
		fx.puff(point,.53 if affected else 2.54,.26 if affected else .64,water)
	if victims.is_empty():
		dispatch.escalate()
		return
	reflection.changed=true
	var amount := 0
	for obj in victims:
		if walls.has(obj):
			var contact := walls[obj]
			amount+=contact.score
			if contact.cut<0.:continue
			amount+=fx.collapse(obj,point,contact.cut)
			if not obj.live:destroyed+=1
			combo+=1
			continue
		# Disabled dispatch vehicles keep a smoking hull at the impact site.
		amount+=fx.collapse(obj,point) if obj.live else obj.cost
		if obj.kind!="prop": combo+=1
	if amount==0:
		dispatch.escalate()
		return
	city.alarm(point,radius+92.)
	city.response.alarm(amount)
	dispatch.escalate()
	combo=maxi(combo,1)
	gained=roundi(amount*(1.+.1*mini(20,combo-1)))
	score+=gained
	last_score=time
	var loss := 0.
	for h in city.blocks.changed.values(): loss+=1.-h.size.y/h.full
	for d in city.bridge: loss+=float(not d.live)
	percent=100.*loss/(city.houses.size()+city.bridge.size())

func tick(dt: float) -> void:
	if dispatch.hp<=0:return
	time+=dt
	if time-last_score>3.1: combo=0
	skills.award_time=maxf(0.,skills.award_time-dt)
	impact_flash=maxf(0.,impact_flash-dt)
	for n in cooldown.size(): cooldown[n]=maxf(0,cooldown[n]-dt)
	if travel_pending!=Vector2.INF: _travel()
	impacts.begin_motion(self)
	_move(dt)
	if dispatch.hp<=0:return
	for o in city.drive(dt,dispatch.vehicles):
		if o.live: detonate(o.position,1.2,o,1)
	var at := camera.eye
	pedestrians.step(dt,body.position,settings.quality)
	objectives.update_goal(self)
	hit=_aim()
	_inspect()
	talk.step(self)
	if reaction.active() or talk.active:punch_wait=-1.
	if punch_wait>=0.:
		punch_wait-=dt
		if punch_wait<=0.:
			punch_wait=-1.
			_punch()
	if not reaction.active() and not talk.active and skills.has(3) and queued_wave and cooldown[3]<=0:
		cooldown[3]=COOLDOWNS[3]
		detonate(at-Vector3.UP*.74,PlayerDamage.ATTACK_RADII[3],null,3,at)
		if dispatch.hp>0:objectives.wave(self,at-Vector3.UP*.74)
		audio.play_fx("wave")
	queued_wave=false
	var held := _key(KEY_Z)!=0 or (not auto and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if not held:hold_fire=false
	if not reaction.active() and not talk.active and dispatch.hp>0 and (fire or (held and not hold_fire)): _fire()
	fire=false
	_projectiles(dt)
	dispatch.step(dt)
	if dispatch.hp>0:impacts.vehicles(self,dt)
	if talk.active and (dispatch.hp!=talk.health or not talk.can_talk(talk.partner)):talk.close(self)
	var redraw := city.blocks.dirty
	city.blocks.flush()
	city.illumination.update_at(at,coast.hour,coast.quality)
	fx.step(dt)
	reflection.update_image(camera,dt,redraw,not fx.wrecks.is_empty())
	if time>=check_street_at:
		street=city.nearest_road(body.position)
		check_street_at=time+.5
	coast.ocean.set_shader_parameter("clock",time)
