extends Node3D

const Incidents = preload("res://game/incidents.gd")
const Unit = preload("res://game/responder.gd")
const Vehicle = preload("res://game/response_vehicle.gd")
const Model = preload("res://game/pedestrian_mesh.gd")
const Target = preload("res://game/target.gd")
const Damage = preload("res://game/pedestrian_damage.gd")
const MAX_HP := 100
const SEARCH_TIME := 18.
enum Level { QUIET, POLICE, JOINT }

class Round:
	var position: Vector3
	var velocity: Vector3
	var left: float
	var damage: int
	var source: String
	var trail: MeshInstance3D
	var shell := false
	var originator: RID
	var age := 0.

var sim
var incidents := Incidents.new()
var units: Array[Unit]=[]
var vehicles: Array[Vehicle]=[]
var responders := {}
var rounds: Array[Round]=[]
var level := Level.QUIET
var lost := 0.
var hp := MAX_HP
var hit_flash := 0.
var last_hit := 0
var hit_from := ""
var reported_by := ""
var major := false
var tracer := BoxMesh.new()
var orange := StandardMaterial3D.new()
var red := StandardMaterial3D.new()

func setup(world) -> void:
	sim=world
	for army: bool in [false,true]:
		var material := red if army else orange
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color=Color(4.,.34,.07) if army else Color(4.,2.5,.36)
		var mesh := Model.new().create(2,2 if army else 1)
		for i in (4 if army else 3):
			var u := Unit.new()
			var air=sim.city.army if army else sim.city.response
			u.setup(self,army,air if i==0 else null,mesh)
			units.append(u)

	var crews := [[units[1],units[2]],[units[4],units[5],units[6]],[]]
	for role in crews.size():
		var v := Vehicle.new()
		v.setup_vehicle(self,role,crews[role])
		vehicles.append(v)
		units.append(v)
	for u in units:responders[u.target]=u

func _withdraw() -> void:
	for u in units:u.clear()
	for bullet in rounds:bullet.trail.queue_free()
	rounds.clear()
	incidents.clear()
	reported_by=""
	level=Level.QUIET
	lost=0.

func reset() -> void:
	_withdraw()
	hp=MAX_HP
	hit_flash=0.
	last_hit=0
	hit_from=""
	major=false

func _deploy(next: int, service: String) -> void:
	if next<=level:return
	var previous := level
	level=next
	lost=0.
	reported_by=service
	var at: Vector3=sim.body.position+Vector3.UP*.957
	var scene := incidents.last_point if service.is_empty() else incidents.report_point
	if not scene.is_finite():scene=at
	incidents.end_call()
	for u in units:
		if u.target.live or (u.army and level<Level.JOINT):continue
		if previous==Level.POLICE and not u.army:continue
		if u.air:u.deploy(at,0)
		elif u is Vehicle:u.send(sim,scene,vehicles)
	sim.audio.play_fx("siren",.76)
	sim.notify("경찰과 군대가 함께 출동했습니다" if level==Level.JOINT else service+" 신고 접수  ·  경찰 출동",2.4)

func escalate() -> void:
	if sim.destroyed<Incidents.BUILDING_LIMIT and sim.pedestrians.deaths<Incidents.DEATH_LIMIT:return
	if not major or (level!=Level.JOINT and incidents.last_damage==sim.time):
		major=true
		_deploy(Level.JOINT,"")

# Responders share the player's existing aiming and impact system. They
# have their own durability and never count towards the civilian threshold.
func damage(point: Vector3, radius: float, direct: Target, attack: int, source: Vector3, victims: Array[Target]) -> void:
	if level==Level.QUIET:return
	for u in units:
		var o := u.target
		if not o.live or not o.visible or (attack in [4,Damage.PUNCH] and direct!=o):continue
		var distance := 0. if o==direct else o.distance_to(point)
		if distance>=radius:continue
		var travel := source.distance_to(point) if source.is_finite() else 0.
		var amount := Damage.damage(attack,distance,radius,travel)
		if amount<=0 or (distance>.01 and sim.cast(point.move_toward(o.position,.08),o.position,1).found):continue
		u.hp=maxi(0,u.hp-amount)
		u.hurt=1.
		incidents.last_damage=sim.time
		if u.hp>0:
			if u.air or u is Vehicle:sim.fx.puff(point,1.9,.68)
			continue
		u.seen=false
		u.windup=0.
		u.respawn=19. if u.air else 15.
		if u is Vehicle:
			u.destroy(sim)
			victims.append(o)
			sim.notify(u.label+" 파괴",1.12)
			continue
		if u.air:
			u.air.active=false
			victims.append(o)
		else:
			o.remove()
			o.hide()
			sim.fx.puff(o.position,1.4,.14)
		sim.notify(u.label+" 무력화",.82)

func _shoot(u: Unit, from: Vector3) -> void:
	var dir := from.direction_to(u.aim)
	if dir.length_squared()<.5:return
	var bullet := Round.new()
	bullet.position=from
	bullet.shell=u is Vehicle
	bullet.originator=u.target.get_rid()
	if bullet.shell:
		bullet.left=maxf(.08,from.distance_to(u.aim)/Vehicle.SHELL_SPEED)
		bullet.velocity=(u.aim-from)/bullet.left-Vehicle.GRAVITY*bullet.left*.5
	else:
		bullet.velocity=dir*(87. if u.army else 68.)
		bullet.left=2.6
	bullet.source=u.label
	bullet.damage=u.damage
	bullet.trail=MeshInstance3D.new()
	bullet.trail.mesh=tracer
	bullet.trail.material_override=red if u.army else orange
	bullet.trail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bullet.trail.visible=false
	add_child(bullet.trail)
	rounds.append(bullet)
	if bullet.shell:
		sim.fx.line(from,from+dir*2.3,.53,Color(5.,2.1,.32),.18)
		sim.fx.puff(from,2.5,.87)
		sim.audio.play_fx("cannon",1.)
	else:
		sim.fx.line(from,from+dir*.74,.14 if u.air else .085,Color(4.,1.84,.32),.105)
		sim.audio.play_fx("shot",.47 if u.air else .34)
	u.recoil=1.

func _attack(u: Unit, at: Vector3, dt: float) -> void:
	var from := u.muzzle()
	var reach := 149. if u.air else 87.
	u.seen=at.distance_squared_to(from)<reach*reach and not sim.cast(from,at,1|Vehicle.COVER).found and not sim.cast(u.target.position,from,1|Vehicle.COVER).found
	u.cooldown=maxf(0.,u.cooldown-dt)
	if not u.seen:
		u.windup=0.
		return
	if u.windup>0.:
		u.windup=maxf(0.,u.windup-dt)
		if u.windup<=0.:
			_shoot(u,from)
			u.cooldown=2.75 if u.army else 3.13
	elif u.cooldown<=0.:
		# Commit to a fixed point at the start of the warning, even if the
		# hero changes direction, ascends or dives before launch.
		u.aim=at
		u.windup=u.delay
		sim.audio.play_fx("ui",.23)

func take_hit(source: String, amount: int, kick := .32) -> void:
	if amount<=0 or hp<=0:return
	last_hit=mini(hp,amount)
	hp-=last_hit
	hit_from=source
	hit_flash=.72
	sim.shake=maxf(sim.shake,kick)
	sim.audio.play_fx("hit",.79)

func _detonate_shell(b: Round, impact: Vector3, direct: bool) -> void:
	# Enemy fire cannot start a new player incident or score points.
	sim.fx.burst(impact,3.7,false)
	sim.audio.play_fx("boom",.83)
	var hero: Vector3=sim.reaction.center if sim.reaction.active() else sim.body.position+Vector3.UP*.957
	var distance := hero.distance_to(impact)
	var amount := 0
	if direct:
		amount=b.damage
	elif distance<Vehicle.BLAST_RADIUS and not sim.cast(impact.move_toward(b.position,.09),hero,1|Vehicle.COVER).found:
		amount=roundi(b.damage*(1.-smoothstep(0.,Vehicle.BLAST_RADIUS,distance)))
	if amount>0:
		take_hit(b.source,amount,.62)
		sim.reaction.hit(sim,b.velocity if direct else hero-impact,amount)

func _advance_rounds(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in range(rounds.size()-1,-1,-1):
		var b := rounds[i]
		var step := minf(dt,b.left)
		var end := b.position+b.velocity*step
		if b.shell:
			end+=Vehicle.GRAVITY*.5*step*step
			b.velocity+=Vehicle.GRAVITY*step
		b.age+=step
		# A swept segment checks cover and the actual player capsule in
		# one query. The first physical surface absorbs the round.
		var q := PhysicsRayQueryParameters3D.create(b.position,end,1|8|Vehicle.COVER)
		if b.shell:q.exclude=[b.originator]
		q.hit_from_inside=true
		var hit := space.intersect_ray(q)
		b.left-=dt
		if hit or b.left<=0.:
			b.trail.queue_free()
			rounds.remove_at(i)
			var struck_hero: bool=not hit.is_empty() and (hit.collider==sim.body or hit.collider==sim.reaction.hurt)
			if b.shell:_detonate_shell(b,hit.position if hit else end,struck_hero)
			elif hit:
				if struck_hero:take_hit(b.source,b.damage)
				else:sim.fx.puff(hit.position,.74,.2)
			if hp==0:return
			continue
		var length := minf(5.4 if b.shell else 3.4,b.velocity.length()*b.age)
		var width := .19 if b.shell else .064
		var axis := b.velocity.normalized()
		b.trail.position=end-axis*length*.5
		b.trail.basis=Basis(Quaternion(Vector3.BACK,axis))*Basis.from_scale(Vector3(width,width,length))
		b.trail.visible=true
		b.position=end

func _vehicle_step(v: Vehicle, at: Vector3, dt: float) -> void:
	if not v.target.live:
		v.respawn-=dt
		if v.state==Vehicle.State.WRECKED:v.wreck_step(sim,dt)
		if v.respawn<=0. and lost<5.:
			if v.role==Vehicle.Role.TANK or v.squad.any(func(u):return not u.target.live):v.send(sim,at,vehicles)
		return
	if v.state==Vehicle.State.PARKED and ((at-v.target.position)*Vector3(1,0,1)).length_squared()>246.*246.:
		v.clear()
		v.respawn=3.
		return
	v.drive(sim,dt,at)
	if not v.target.live:return
	if v.role==Vehicle.Role.TANK and v.state!=Vehicle.State.DRIVING:
		if v.track(sim,dt,at):_shoot(v,v.muzzle())
	elif v.state==Vehicle.State.PARKED and v.squad.all(func(u):return not u.target.live and u.respawn<=0.):
		v.clear()
		v.respawn=1.

func step(dt: float) -> void:
	if hp<=0:return
	hit_flash=maxf(0.,hit_flash-dt)
	if incidents.advance(dt):_deploy(Level.POLICE,incidents.service)
	var at: Vector3=sim.reaction.center if sim.reaction.active() else sim.body.position+Vector3.UP*.957
	var night: bool=sim.settings.hour==2
	var volume: float=sim.city.response.tick(dt,at,night)
	volume+=sim.city.army.tick(dt,at,night)
	sim.audio.helicopter(volume)
	if level==Level.QUIET:return
	var spotted: bool=sim.time-incidents.last_damage<1.
	for u in units:
		if u.army and level!=Level.JOINT:continue
		if u is Vehicle:
			_vehicle_step(u,at,dt)
			if u.state==Vehicle.State.DRIVING and u.trip.scene.distance_squared_to(at)<160.*160.:spotted=true
			if u.seen:spotted=true
			continue
		if not u.target.live:
			u.respawn-=dt
			if u.air and u.respawn<=0. and lost<5.:u.deploy(at,0)
			continue
		if not u.air:
			# Pursuit can request another road trip when the player leaves
			# the dismounted patrol behind.
			var gap := (at-u.target.position)*Vector3(1,0,1)
			if gap.length_squared()>185.*185.:
				u.clear()
				u.respawn=3.
				continue
			u.advance(dt,at)
			if u.exiting>0.:continue
		_attack(u,at,dt)
		if u.seen:spotted=true
	_advance_rounds(dt)
	lost=0. if spotted else lost+dt
	if lost>=SEARCH_TIME and hp>0:
		_withdraw()
		sim.notify("추격에서 벗어났습니다",2.)
