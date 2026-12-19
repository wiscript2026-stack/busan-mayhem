extends RefCounted

const People = preload("res://game/pedestrians.gd")
const Coast = preload("res://game/coast.gd")
const Skills = preload("res://game/skills.gd")
enum Topic { CHAT, OFFER, REWARD, REMINDER }
const RANGE := 3.3
const NAMES := ["지우","민재","나래","준호","현서","해린","수민","도윤","선우","혜진","서진","보람"]
const OPENING := [
	"잠깐 쉬어 가세요. 오늘은 어디로 가시나요?",
	"반가워요. 여기서 길 찾기 어렵지 않으셨어요?",
	"저도 산책 중이에요. 잠깐 얘기할까요?",
	"안녕하세요. 이 동네에서 궁금한 게 있으세요?"
]
const BEACH := [
	"전 해 질 무렵에 이 길을 걸어요. 불이 하나씩 켜지는 광안대교를 보는 게 좋거든요.",
	"저기 모래사장 끝까지 같이 걸어 볼래요? 전 파도 소리가 들리는 이쪽 길이 제일 좋아요.",
	"바다 건너 높은 건물들이 보이죠? 밤에 보면 유리창 불빛이 물결 따라 흔들려요.",
	"길 건너 가게들을 구경하고 왔어요. 모래가 신발에 잔뜩 들어가서 잠깐 쉬어 가려고요."
]
const TOWN := [
	"여기선 큰길을 따라가다가 골목으로 한 번 꺾어 보세요. 걷는 재미가 꽤 쏠쏠해요.",
	"저는 저녁마다 이 길을 한 바퀴 돌아요. 가게마다 불이 켜질 때가 가장 예쁘거든요.",
	"위에서 보면 비슷한 건물도 가까이서 보면 간판이 다 달라요. 전 그걸 보고 길을 찾아요.",
	"잠깐 바람 쐬러 나왔어요. 길 건널 땐 차를 조심하세요. 생각보다 빨리 다가오더라고요."
]
var nearby: People.Walker
var partner: People.Walker
var stage := 0
var speaker := ""
var line := ""
var place := ""
var active := false
var health := 0
var selected := 0
var topic := Topic.CHAT
var client := -1
var choices: Array[String]=[]

func can_talk(p) -> bool:
	return is_instance_valid(p) and not p.is_queued_for_deletion() and p.hp>0 and p.state==People.State.WALK and p.reporting.is_empty() and p.panic<=0.

func _visible(sim, p: People.Walker) -> bool:
	var eyes: Vector3=p.position+Vector3.UP*p.height*1.48
	return not sim.cast(sim.camera.eye,eyes,3).found

func step(sim) -> void:
	nearby=null
	if active:
		if sim.reaction.active() or sim.dispatch.hp!=health or not can_talk(partner) or partner.position.distance_to(sim.body.position)>RANGE+.4 or not _visible(sim,partner):
			close(sim)
			sim.notify("대화가 중단됐습니다")
		return
	if sim.reaction.active() or sim.swimming or sim.dispatch.hp<=0:return
	if not sim.flying and not sim.body.is_on_floor():return
	var origin: Vector3=sim.camera.eye
	var view: Vector3=-sim.camera.global_basis.z
	var best := -INF
	for p: People.Walker in sim.pedestrians.walkers:
		if p.position.distance_squared_to(sim.body.position)>RANGE*RANGE or not can_talk(p):continue
		var to: Vector3=p.position+Vector3.UP*1.45*p.height-origin
		var facing := view.dot(to.normalized())
		var score := facing-to.length()*.045
		if sim.hit.get("pedestrian")==p:score+=.45
		elif facing<.72:continue
		if p.route.client>=0 and p.route.client==sim.skills.current():score+=.32
		if score>best and _visible(sim,p):
			nearby=p
			best=score

func _index(p: People.Walker) -> int:
	return p.route.index*13+p.ordinal*7+p.dye

func name_of(p: People.Walker) -> String:
	if p.route.client>=0:return Skills.CLIENTS[p.route.client]
	return NAMES[_index(p)%NAMES.size()]

func begin(sim) -> void:
	if active or sim.reaction.active() or sim.punch_wait>=0.:return
	if not can_talk(nearby) or not _visible(sim,nearby):
		sim.notify("시민 가까이에서 바라보고 G를 누르세요",1.7)
		return
	partner=nearby
	nearby=null
	partner.talking=true
	active=true
	stage=0
	selected=0
	health=sim.dispatch.hp
	place=Coast.district(partner.position)
	speaker=name_of(partner)
	client=partner.route.client
	topic=Topic.CHAT
	choices=["이 근처 이야기 좀 해 주세요.","의뢰인은 어디에 있나요?"]
	line=OPENING[_index(partner)%OPENING.size()]
	if client>=0:
		if sim.skills.has(client):
			line="지난번엔 고마웠어요. "+Skills.NAMES[client]+" 기술은 잘 쓰고 계세요?"
		elif client!=sim.skills.current():
			line="제 일은 조금 뒤에 부탁드릴게요. 먼저 "+Skills.CLIENTS[sim.skills.current()]+" 님을 만나 보세요."
		elif sim.skills.ready(client):
			topic=Topic.REWARD
			line=Skills.THANKS[client]
			choices=[Skills.NAMES[client]+" 받기","나중에 받을게요."]
		elif sim.skills.working(client):
			topic=Topic.REMINDER
			line=sim.skills.hint(sim.settings.hour==2)
			choices=["부탁을 다시 들을게요.","다녀올게요."]
		else:
			topic=Topic.OFFER
			line=Skills.BRIEFS[client]
			choices=["의뢰 수락","다음에 할게요."]
	sim.clear_input()
	sim.body.velocity=Vector3.ZERO
	sim.boosted=false
	sim.pilot.punch_age=1.
	sim.audio.play_fx("ui",.55)

func _valid(sim) -> bool:
	return active and can_talk(partner) and sim.dispatch.hp==health and not sim.reaction.active() and partner.position.distance_to(sim.body.position)<=RANGE+.4 and _visible(sim,partner)

func choose(sim, option: int) -> void:
	if not active or stage!=0:return
	if not _valid(sim):
		close(sim)
		return
	if topic in [Topic.OFFER,Topic.REWARD,Topic.REMINDER]:
		if option==1:
			close(sim)
			return
		if topic==Topic.REMINDER:
			line=Skills.BRIEFS[client]
			stage=1
			return
		if topic==Topic.OFFER:sim.skills.accept(sim,client)
		else:sim.skills.claim(sim,client)
		close(sim)
		return
	stage=option+1
	if option==0:
		var lines := BEACH if place.begins_with("광안리") else TOWN
		line=lines[_index(partner)%lines.size()]
	else:
		line=sim.skills.hint(sim.settings.hour==2)
	sim.audio.play_fx("ui",.52)

func advance(sim) -> void:
	if not active:
		begin(sim)
	elif stage==0:
		choose(sim,selected)
	else:
		close(sim)

func close(sim) -> void:
	if is_instance_valid(partner):
		partner.talking=false
		partner.pause_time=.38
	partner=null
	nearby=null
	active=false
	sim.clear_input()
	sim.hold_fire=true
