extends RefCounted

signal checkpoint
const FIST := 4
const NAMES := ["파괴탄","열선","운석","충격파","주먹"]
const KEYS := ["1","2","3","E","Q"]
const ORDER := [1,3,0,2]
const BAR := [FIST,0,1,2,3]
const TOOLS := [FIST,0,1,2]

# Each entry is indexed by the reward's existing combat ID.
const CLIENTS := ["유리","가은","도현","태오"]
const JOBS := ["드론 조종사","사진작가","천문 연구원","등표 정비사"]
const SITES := [Vector2(-1624,331),Vector2(-1679,418),Vector2(-1605,295),Vector2(-1657,375)]
const TITLES := ["수영만 비행 시험","파도에 잃어버린 필름","별이 떨어진 밤","꺼진 등표"]
const BRIEFS := [
	"바다 위 비행 코스를 시험해 주세요. F로 날아올라 금빛 고리 네 개를 순서대로 통과해 주세요.",
	"파도가 촬영 가방을 덮쳤어요. 모래사장에 흩어진 필름 두 통을 찾아 주시겠어요?",
	"수영만 상공에 운석이 멈춰 있어요. 밤에 파괴탄으로 껍질을 깨고 충격파로 핵을 안정시켜 주세요.",
	"어젯밤 등표 세 개가 꺼졌어요. 가은 씨에게 배운 열선으로 바다 위 등표의 렌즈를 켜 주세요."
]
const THANKS := [
	"비행 기록이 도착했어요. 덕분에 항로를 확정했어요. 약속한 파괴탄을 드릴게요.",
	"두 통 다 무사하네요! 광안리의 마지막 노을 사진도 살렸어요. 빛을 모아 열선을 쏘는 법을 알려 드릴게요.",
	"핵의 진동이 멎었어요. 이제 이 힘을 다룰 수 있겠군요. 운석을 부르는 법을 알려 드릴게요.",
	"세 등표 모두 신호가 돌아왔어요. 고맙습니다. 제가 쓰는 충격파 기술을 전수해 드릴게요."
]
const STEPS := [4,2,2,3]
# -1 = not accepted, 0..15 = objective bits, 16 = reward claimed.
const OFFER := -1
const DONE := 16
var profile: Dictionary
var award := ""
var award_time := 0.

func setup(data: Dictionary) -> void:
	profile=data
	var saved: PackedInt32Array=profile.get("quests",PackedInt32Array())
	if saved.size()!=4:
		# 1.12 granted powers from activity counters. Import earned powers once.
		saved=PackedInt32Array([OFFER,OFFER,OFFER,OFFER])
		if profile.get("flown",0.)>=1000.:saved[0]=DONE
		if profile.get("walked",0.)>=150.:saved[3]=DONE
		var contacts := {}
		for person in profile.get("contacts",PackedStringArray()):
			if person!="":contacts[person]=true
		if contacts.size()>0:saved[1]=DONE
		if contacts.size()>=3 and saved[0]==DONE and saved[3]==DONE:saved[2]=DONE
	var first := true
	for id in ORDER:
		if saved[id]==DONE:continue
		if not first or saved[id]<0 or saved[id]>mask(id) or (id in [0,2] and (saved[id] & (saved[id]+1))!=0):
			saved[id]=OFFER
		first=false
	profile.quests=saved
	award_time=0.

func mask(id: int) -> int:
	return (1<<STEPS[id])-1

func has(id: int) -> bool:
	return id==FIST or (id>=0 and id<4 and profile.quests[id]==DONE)

func current() -> int:
	for id in ORDER:
		if not has(id):return id
	return -1

func count() -> int:
	return int(has(1))+int(has(0))+int(has(3))+int(has(2))

func ready(id: int) -> bool:
	return id>=0 and profile.quests[id]==mask(id)

func working(id: int) -> bool:
	return id>=0 and id==current() and profile.quests[id]>=0 and not ready(id)

func marked(id: int, step: int) -> bool:
	return profile.quests[id]>=0 and (profile.quests[id] & (1<<step))!=0

func progress(id: int) -> int:
	if has(id):return STEPS[id]
	var n := 0
	for step in STEPS[id]:n+=int(marked(id,step))
	return n

func fraction(id: int) -> float:
	if has(id):return 1.
	if profile.quests[id]==OFFER:return 0.
	return float(1+progress(id))/(STEPS[id]+2)

func instruction(id: int, night: bool) -> String:
	match id:
		1:return "필름 통 가까이에서 G로 줍기"
		3:return "2  열선으로 등표의 렌즈 켜기"
		0:return "F  비행으로 금빛 고리 통과하기"
		2:
			if not night:return "T  밤으로 바꾸기"
			if marked(2,0):return "핵에서 12m 이내로 접근한 뒤 E"
			return "1  파괴탄으로 운석 껍질 깨기"
	return ""

func goal(id: int) -> String:
	if has(id):return "보상 수령 완료"
	if current()!=id:return TITLES[current()]+" 먼저 완료하기"
	if ready(id):return CLIENTS[id]+"에게 돌아가 보상 받기"
	if working(id):return instruction(id,true)+"   %d/%d"%[progress(id),STEPS[id]]
	return "광안리에서 "+CLIENTS[id]+" 만나기"

func hint(night: bool) -> String:
	var id := current()
	if id<0:return "해변 사람들의 부탁을 모두 들어주셨군요! Q로 주먹을 다시 쓸 수도 있어요."
	if not working(id):return "광안리 해변에 있는 "+JOBS[id]+" "+CLIENTS[id]+" 님을 찾아보세요. 지도에 표시돼 있어요."
	match id:
		1:return "금빛 표시를 따라가 보세요. 필름 통에서 세 걸음 안으로 다가가 G를 누르세요."
		3:return "2로 열선을 고르고 등표 위쪽 둥근 렌즈를 조준해 쏘세요. 불이 켜지면 성공이에요."
		0:return "F로 비행하고 Space로 올라가고 C로 내려가세요. 고리 가장자리 대신 한가운데를 지나세요."
		2:
			if not night:return "T를 눌러 밤으로 바꾸세요. 운석은 밤에만 반응해요."
			if marked(id,0):return "빛나는 핵에서 12m 안으로 날아가 E로 충격파를 쓰세요. 반동으로 체력이 5 줄어들어요."
			return "운석에서 20m 이상 떨어져 1로 파괴탄을 고르고 껍질을 조준해 쏘세요."
	return ""

# Only the corresponding resident's confirmed dialogue calls these transitions.
func accept(sim, id: int) -> bool:
	if id<0 or id!=current() or profile.quests[id]!=OFFER:return false
	profile.quests[id]=0
	sim.notify("의뢰 수락   ·   "+TITLES[id],1.6)
	sim.audio.play_fx("ui")
	checkpoint.emit()
	return true

func mark(sim, id: int, step: int) -> bool:
	if not working(id) or step<0 or step>=STEPS[id] or marked(id,step):return false
	if id in [0,2] and progress(id)!=step:return false
	profile.quests[id]|=1<<step
	sim.notify("목표 달성   ·   "+goal(id) if ready(id) else TITLES[id]+"    %d / %d"%[progress(id),STEPS[id]],1.6)
	sim.audio.play_fx("ui",.85)
	checkpoint.emit()
	return true

func claim(sim, id: int) -> bool:
	if id<0 or id!=current() or not ready(id):return false
	profile.quests[id]=DONE
	award=NAMES[id]+"  ["+KEYS[id]+"]"
	award_time=3.2
	sim.message_to=0.
	sim.audio.play_fx("unlock",.68)
	checkpoint.emit()
	return true

func clear() -> void:
	profile.quests=PackedInt32Array([OFFER,OFFER,OFFER,OFFER])
	award_time=0.
	checkpoint.emit()
