extends Node3D
const Skills = preload("res://game/skills.gd")
const Prop = preload("res://game/quest_prop.gd")
const Terrain = preload("res://game/terrain.gd")
const FILMS := [Vector2(-1669,393),Vector2(-1695,452)]
const LIGHTS := [Vector3(-1614,4.4,405),Vector3(-1576,4.4,372),Vector3(-1574,4.4,324)]
const GATES := [Vector3(-1530,21,346),Vector3(-1400,43,391),Vector3(-1320,52,522),Vector3(-1440,29,590)]
const RADIUS := 14.
const STAR := Vector3(-1432,47,235)
const PICKUP := 3.
var solids: Array[Prop]=[]
var last_job := -2
var last_mask := -2
var last_night := false
var waypoint := Vector3.ZERO
var label := ""
var instruction := ""
var step := -1
var lost := false
var collecting := false

func film_position(index: int) -> Vector3:
	var p: Vector2=FILMS[index]
	return Vector3(p.x,Terrain.height(p.x,p.y),p.y)

func normal(index: int) -> Vector3:
	var start := Vector3(Skills.SITES[0].x,0.,Skills.SITES[0].y) if index==0 else Vector3(GATES[index-1])
	return (GATES[index]-start).slide(Vector3.UP).normalized()

func _add(at: Vector3) -> Prop:
	var obj := Prop.new()
	add_child(obj)
	obj.position=at
	solids.append(obj)
	return obj

func _refresh(k: Skills, id: int, night: bool) -> void:
	var bits: int=k.profile.quests[id] if id>=0 else -1
	if id==last_job and bits==last_mask and (id!=2 or night==last_night):return
	last_job=id
	last_mask=bits
	last_night=night
	for obj in solids:
		remove_child(obj)
		obj.queue_free()
	solids.clear()
	if not k.working(id):return
	match id:
		1:
			for i in FILMS.size():
				if not k.marked(id,i):_add(film_position(i)).film()
		3:
			for i in LIGHTS.size():_add(LIGHTS[i]).buoy(i,k.marked(id,i))
		0:
			var start := k.progress(id)
			for i in range(start,GATES.size()):_add(GATES[i]).gate(RADIUS,normal(i),i==start)
		2:_add(STAR).meteor(k.marked(id,0),night)

func update_goal(sim) -> void:
	var k: Skills=sim.skills
	var id := k.current()
	var night: bool=sim.settings.hour==2
	_refresh(k,id,night)
	collecting=false
	lost=false
	step=-1
	if id<0:return
	var pos: Vector3=sim.body.position
	if not k.working(id):
		var giver=sim.pedestrians.resident(id)
		lost=sim.pedestrians.unavailable(id)
		waypoint=giver.position if giver else sim.pedestrians.stations[id].center
		label=Skills.CLIENTS[id]
		instruction=("G  "+label+"에게 보상 받기") if k.ready(id) else ("G  "+label+"에게 의뢰 받기")
		if lost:instruction="의뢰인 사망   ·   Esc → 도시 복구"
		elif giver and not sim.talk.can_talk(giver):instruction="의뢰인이 진정될 때까지 기다리기"
		return
	instruction=k.instruction(id,night)
	match id:
		1,3:
			var best := INF
			for i in Skills.STEPS[id]:
				if k.marked(id,i):continue
				var at: Vector3=film_position(i) if id==1 else LIGHTS[i]
				var d := pos.distance_to(at)
				if d>=best:continue
				best=d
				step=i
				waypoint=at
			label="필름 통" if id==1 else "등표 "+str(step+1)
			collecting=id==1 and best<=PICKUP and not sim.reaction.active() and not sim.swimming and not sim.cast(sim.camera.eye,waypoint+Vector3.UP*.28,3).found
		0:
			step=k.progress(id)
			waypoint=GATES[step]
			label="고리 %d   ·   고도 %d m"%[step+1,waypoint.y]
		2:
			waypoint=STAR
			label="별의 핵" if k.marked(2,0) else "운석"

func collect(sim) -> bool:
	if not collecting or not sim.skills.working(1) or sim.talk.active or sim.reaction.active() or sim.punch_wait>=0.:return false
	if sim.body.position.distance_to(waypoint)>PICKUP:return false
	if not sim.skills.mark(sim,1,step):return false
	sim.fx.ring(waypoint+Vector3.UP*.12,.97,Color(1.8,.84,.1),.42)
	collecting=false
	return true

func flight(sim, before: Vector3, after: Vector3) -> void:
	if not sim.skills.working(0) or not sim.flying or sim.reaction.active():return
	var i: int=sim.skills.progress(0)
	var n := normal(i)
	var at: Vector3=GATES[i]
	var a := before+Vector3.UP-at
	var b := after+Vector3.UP-at
	var t := a.dot(n)
	var end := b.dot(n)
	if t*end>0. or absf(t-end)<.0001:return
	# Intersect the swept player's centre with the actual plane of the hoop.
	if a.lerp(b,t/(t-end)).length()>=RADIUS-.24:return
	if sim.skills.mark(sim,0,i):sim.fx.ring(at,RADIUS,Color(.32,2.,1.2),.68)

func strike(sim, job: int, index: int, attack: int) -> void:
	if not sim.skills.working(job):return
	if job==3 and attack==1:
		if sim.skills.mark(sim,3,index):sim.fx.ring(LIGHTS[index],4.,Color(.21,2.,1.5),.61)
	elif job==2 and attack==0:
		if sim.settings.hour!=2:
			sim.notify("T로 밤으로 바꾸면 운석이 반응합니다")
		elif sim.skills.mark(sim,2,0):
			sim.fx.ring(STAR,16.,Color(1.9,.65,.19),.82)

func wave(sim, at: Vector3) -> void:
	if not sim.skills.working(2) or not sim.skills.marked(2,0) or sim.settings.hour!=2:return
	if at.distance_to(STAR)<=12. and not sim.cast(at,STAR,1).found and sim.skills.mark(sim,2,1):
		sim.fx.ring(STAR,23.,Color(.21,2.,1.5),.92)
