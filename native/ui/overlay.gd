extends Control

const Sim = preload("res://game/simulation.gd")
const Coast = preload("res://game/coast.gd")
const MAP = preload("res://map/atlas.png")
const AREA := Vector2(5600,4300)
const ART = preload("res://art/gwangalli.png")
const BASE = preload("res://art/Korean.ttf")
const LATIN = preload("res://art/Barlow-Bold.ttf")
const GOLD = Color("#ffce20")
const INK = Color("#061325")
const PAPER = Color("#fffef4")
const PALE = Color("#b9d2e6")
const PANEL = Color(.018,.055,.109,.9)
const MINT = Color("#61dfb1")
const BLUE = Color("#78ceff")
const ALERT = Color("#ff765e")
const Dispatch = Sim.Dispatch
const WIDTH = 1366.0
const HEIGHT = 768.0

var font := FontVariation.new()
var heavy := FontVariation.new()
var app
var sim: Sim
var screen := "title"
var hide_hud := false
var background := "title"
var zones := {}
var cursor := Vector2(-10,-10)
var focus := ""
var elapsed := 0.0
var ratio := 1.0
var offset := Vector2.ZERO
var shade := GradientTexture2D.new()

func setup(root) -> void:
	app=root
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	font.base_font=BASE
	font.variation_opentype={2003265652:650}
	heavy.base_font=BASE
	heavy.variation_opentype={2003265652:900}
	shade.gradient=Gradient.new()
	shade.gradient.set_color(0,Color(.004,.024,.071,.67))
	shade.gradient.set_color(1,Color(.005,.028,.083,0))
	shade.fill_from=Vector2.ZERO
	shade.fill_to=Vector2.RIGHT

func show_page(id: String) -> void:
	screen=id
	if id in ["title","pause","defeat"]: background=id
	zones.clear()
	focus=""
	queue_redraw()

func local_mouse(p: Vector2) -> Vector2:
	return (p-offset)/ratio

func where(p: Vector2) -> String:
	for id in zones:
		if zones[id].has_point(p): return id
	return ""

func move_focus(direction: int) -> void:
	var entries := zones.keys()
	entries.erase("map_point")
	if entries.is_empty(): return
	var current := entries.find(focus)
	focus = entries[posmod(current+direction,entries.size())]
	cursor=Vector2(-20,-20)

func _process(delta: float) -> void:
	elapsed+=delta
	queue_redraw()

func number(n: int) -> String:
	var out := str(n)
	var k := out.length()-3
	while k>0:
		out=out.insert(k,",")
		k-=3
	return out

func txt(p: Vector2, s: String, px: int, color := PAPER, face: Font=null, centered := false, shadow := false) -> void:
	if face==null: face=font
	if centered: p.x-=face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5
	if shadow: draw_string_outline(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,5,Color(0,0,.027,.53))
	draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func area(x: float,y: float,w: float,h: float,color: Color,border := Color.TRANSPARENT,skew := 8.0) -> void:
	var pts := PackedVector2Array([Vector2(x+skew,y),Vector2(x+w+skew,y),Vector2(x+w,y+h),Vector2(x,y+h)])
	draw_colored_polygon(pts,color)
	if border.a>0:
		pts.append(pts[0])
		draw_polyline(pts,border,1.4,true)

func stripes(p: Vector2,col := GOLD) -> void:
	for i in 3: area(p.x+i*7,p.y,4.5,17,col,Color.TRANSPARENT,5)

func button(id: String, label: String,x: float,y: float,w: float,h: float,primary := false) -> void:
	zones[id]=Rect2(x,y,w+8,h)
	var hot: bool = zones[id].has_point(cursor) or focus==id
	var bg := (Color("#ffe678") if hot else GOLD) if primary else (Color("#214664") if hot else PANEL)
	var fg := INK if primary else (GOLD if hot else PAPER)
	var n := 5 if hot else 0
	area(x+n,y+5,w,h,Color(0,0,.03,.36))
	area(x+n,y,w,h,bg,GOLD if primary or hot else Color(.73,.88,1.,.45))
	var px := 25 if primary else 19
	var p := Vector2(x+w*.5+n+4,y+h*.5+px*.36)
	if primary:
		var t := p-Vector2(78,9)
		draw_colored_polygon(PackedVector2Array([t+Vector2(0,-11),t+Vector2(0,11),t+Vector2(17,0)]),INK)
		p.x+=10
		for j in 3: area(x+w-34+j*9+n,y+1,5,h-2,Color(.71,.36,0,.14))
	txt(p,label,px,fg,heavy,true)

func _backdrop() -> void:
	var aspect := float(ART.get_width())/ART.get_height()
	var w := maxf(size.x,size.y*aspect)
	var h := w/aspect
	draw_texture_rect(ART,Rect2((size.x-w)*.56,(size.y-h)*.5,w,h),false)
	draw_texture_rect(shade,Rect2(0,0,size.x*.59,size.y),false)
	for i in 62:
		var a := fposmod(i*17.73+elapsed*(.03+.017*(i%4)),1.)
		var pos := Vector2(fposmod(i*.2183+a*.22,1.)*.49,1.-a)*size
		draw_line(pos,pos+Vector2(3,-2)*ratio,Color(1,.51,.08,.66*sin(a*PI)),(.88+i%3*.62)*ratio,true)

func _headline() -> void:
	for k in 2:
		var word := "BUSAN" if k==0 else "MAYHEM"
		var pos := Vector2(105 if k==0 else 79,240 if k==0 else 373)
		draw_set_transform(offset+pos*ratio,-.058,Vector2.ONE*ratio)
		var px := 195 if k==0 else 172
		draw_string_outline(LATIN,Vector2(0,6),word,HORIZONTAL_ALIGNMENT_LEFT,-1,px,9,INK)
		txt(Vector2.ZERO,word,px,PAPER if k==0 else GOLD,LATIN)
	draw_set_transform(offset,0,Vector2.ONE*ratio)
	draw_line(Vector2(103,410),Vector2(204,410),GOLD,3)
	txt(Vector2(311,418),"부 산    대 파 괴",23,PAPER,heavy,true,true)
	draw_line(Vector2(418,410),Vector2(516,410),GOLD,3)
	if screen=="loading":
		area(94,490,360,62,PANEL)
		stripes(Vector2(126,511))
		txt(Vector2(282,528),"부산 불러오는 중",21,GOLD,heavy,true)
		return
	if app.settings.quests.count(Sim.Skills.DONE)==4:
		txt(Vector2(104,456),"기술 4개 보유    ·    K → 진행 초기화로 첫 의뢰부터 시작",15,GOLD,heavy,false,true)
	button("play","계속하기" if sim and sim.dispatch.hp>0 else "게임 시작",99,484,352,69,true)
	button("controls","조작법",98,568,170,50)
	button("settings","설정",280,568,170,50)
	button("quit","게임 종료",98,633,352,46)
	txt(Vector2(738,728),"지도  © OpenStreetMap contributors  ·  국토교통부 GIS건물통합정보",13,PALE,font,true,true)
	if app.settings.best>0:
		txt(Vector2(106,727),"최고 기록   "+number(app.settings.best),16,GOLD,heavy)
	txt(Vector2(1134,728),"BUSAN,  SOUTH KOREA",23,PAPER,LATIN,false,true)
	draw_circle(Vector2(1116,719),5,GOLD)
	draw_arc(Vector2(1116,719),10,0,TAU,28,GOLD,1.4,true)

func _panel(title: String, w: float,h: float) -> Vector2:
	draw_rect(Rect2(-offset/ratio,size/ratio),Color(.004,.013,.043,.67))
	var p := Vector2((WIDTH-w)*.5,(HEIGHT-h)*.5)
	draw_rect(Rect2(p,Vector2(w,h)),Color("#0a1b2d"))
	draw_rect(Rect2(p,Vector2(w,4)),GOLD)
	stripes(p+Vector2(34,36))
	txt(p+Vector2(73,54),title,26,PAPER,heavy)
	zones.back=Rect2(p.x+w-74,p.y+14,60,54)
	txt(p+Vector2(w-44,53),"×",30,GOLD if zones.back.has_point(cursor) or focus=="back" else PAPER,heavy,true)
	draw_line(p+Vector2(32,77),p+Vector2(w-32,77),Color("#294156"),1.)
	return p

func _pause() -> void:
	var p := _panel("일시정지",466,544)
	txt(p+Vector2(44,112),"파괴 점수",15,PALE)
	txt(p+Vector2(295,112),"도시 파괴율",15,PALE)
	txt(p+Vector2(44,154),number(sim.score),38,GOLD,LATIN)
	txt(p+Vector2(295,154),"%.2f%%"%sim.percent,34,PAPER,LATIN)
	var x := p.x+38
	button("resume","계속하기",x,p.y+184,382,60,true)
	button("map","지도  M",x,p.y+258,185,49)
	button("skills","퀘스트  K",x+197,p.y+258,185,49)
	button("controls","조작법",x,p.y+322,185,48)
	button("settings","설정",x+197,p.y+322,185,48)
	button("reset","도시 복구",x,p.y+384,185,48)
	button("title","타이틀로",x+197,p.y+384,185,48)
	button("quit","게임 종료",x,p.y+450,382,48)

func _defeat() -> void:
	draw_rect(Rect2(-offset/ratio,size/ratio),Color(.025,.013,.042,.64))
	var p := Vector2(417,152)
	draw_rect(Rect2(p,Vector2(532,464)),Color("#0a1b2df5"))
	draw_rect(Rect2(p,Vector2(532,5)),ALERT)
	stripes(p+Vector2(40,38),ALERT)
	txt(p+Vector2(76,54),"생존 시간   %02d분 %02d초"%[int(sim.time/60.),int(sim.time)%60],16,PALE)
	txt(p+Vector2(41,125),"패배",54,PAPER,heavy)
	var cause := sim.dispatch.hit_from
	txt(p+Vector2(41,164),"마지막 피해   ·   "+cause if not cause.is_empty() else "체력이 0이 되었습니다.",18,ALERT,heavy)
	draw_line(p+Vector2(40,192),p+Vector2(491,192),Color("#36516a"),1.)
	for row in [[41,"파괴 점수",number(sim.score)],[222,"무너진 건물",str(sim.destroyed)],[378,"파괴율","%.2f%%"%sim.percent]]:
		txt(p+Vector2(row[0],225),row[1],15,PALE)
		txt(p+Vector2(row[0],267),row[2],32,GOLD if row[0]==41 else PAPER,LATIN)
	button("retry","다시 시작",p.x+39,p.y+302,445,60,true)
	button("title","타이틀로",p.x+39,p.y+375,211,49)
	button("quit","게임 종료",p.x+273,p.y+375,211,49)
	txt(p+Vector2(460,342),"R",22,INK,LATIN,true)

func _help() -> void:
	var p := _panel("조작법",590,700)
	var lines := [
		["이동  /  시점 조절","W A S D   /   마우스 · 방향키"],
		["1인칭 · 3인칭 전환","V"],
		["보행 · 비행 전환","F"],
		["점프 · 상승  /  하강","Space   /   C"],
		["달리기 · 비행 가속","Shift + 이동"],
		["주먹 · 파괴탄 · 열선 · 운석","Q   1   2   3   /   휠"],
		["공격","마우스 왼쪽  /  Z"],
		["주변 충격파  ·  반동 −5 HP","마우스 오른쪽  /  E"],
		["대화와 줍기 · 퀘스트 · 지도","G   /   K   /   M"],
		["시간대  /  HUD  /  전체 화면","T   /   F8   /   F11"],
		["일시정지  /  안내 보기","Esc · P   /   H"]]
	for i in lines.size():
		txt(p+Vector2(36,112+i*36),lines[i][0],17,PALE)
		txt(p+Vector2(419,112+i*36),lines[i][1],17,PAPER,heavy,true)
	txt(p+Vector2(36,516),"G로 대화하고 1로 의뢰를 받으세요. 목표를 마치면 의뢰인에게 돌아가세요.",15,GOLD)
	txt(p+Vector2(36,542),"추락과 고속 충돌로 체력을 잃습니다. C로 천천히 내려온 뒤 F를 누르세요.",14,PALE)
	txt(p+Vector2(36,567),"강한 충격에 쓰러지면 잠시 후 자동으로 일어납니다. 그동안에도 공격을 받습니다.",14,PALE)
	txt(p+Vector2(36,592),"내 공격도 위험합니다. 파괴탄 16.5m, 열선 3m, 운석 57m 밖으로 피하세요.",14,PALE)
	txt(p+Vector2(36,617),"보행자는 공격 종류와 거리에 따라 피해를 입고 체력이 0이 되면 사망합니다.",14,PALE)
	txt(p+Vector2(36,642),"신고가 접수되면 순찰차가 출동합니다. 피해가 커지면 장갑차와 전차도 옵니다.",14,PALE)
	txt(p+Vector2(36,668),"전차 포격 경고가 뜨면 6m 이상 이동하세요. 체력이 0이면 패배합니다.",14,GOLD)

func _settings() -> void:
	var p := _panel("설정",514,654)
	var s: Dictionary=app.settings
	var rows := [
		["quality","그래픽 품질",["낮음","기본","높음"][s.quality]],
		["hour","시간대",["낮","노을","밤"][s.hour]],
		["third_person","플레이어 시점","3인칭" if s.third_person else "1인칭"],
		["volume","효과음",str(s.volume)+"%"],
		["sensitivity","마우스 감도",str(roundi(s.sensitivity*100))+"%"],
		["shake","화면 흔들림","켬" if s.shake else "끔"],
		["minimap","미니맵","켬" if s.minimap else "끔"],
		["fullscreen","전체 화면","켬" if s.fullscreen else "끔"]]
	for i in rows.size():
		var y := p.y+96+i*58
		var row: Array=rows[i]
		txt(Vector2(p.x+36,y+29),row[1],18,PALE)
		button(row[0]+"-","‹",p.x+251,y,43,41)
		button(row[0]+"+","›",p.x+421,y,43,41)
		txt(Vector2(p.x+362,y+29),row[2],18,GOLD,heavy,true)
	button("done","적용하고 돌아가기",p.x+36,p.y+570,433,47)

func _confirm() -> void:
	var p := _panel("도시 복구",472,272)
	txt(p+Vector2(34,125),"도시와 점수, 체력, 추격 상태를 초기화할까요?",17,PAPER)
	txt(p+Vector2(34,157),"기술 진행도와 최고 기록, 설정은 유지됩니다.",16,PALE)
	button("cancel","취소",p.x+34,p.y+191,184,47)
	button("rebuild","복구하기",p.x+239,p.y+191,190,47)

func _marker(p: Vector2, scale_by: float) -> void:
	var pts := PackedVector2Array()
	for v in [Vector2(0,-14),Vector2(10,10),Vector2(0,6),Vector2(-10,10)]:
		pts.push_back(p+v.rotated(-sim.yaw)*scale_by)
	draw_colored_polygon(pts,GOLD)
	pts.push_back(pts[0])
	draw_polyline(pts,INK,2.,true)

func _distance(meters: float) -> String:
	return "%.2f km"%(meters*.001) if meters>=1000. else "%d m"%roundi(meters)

func _unit_color(v: Dispatch.Vehicle) -> Color:
	return [BLUE,ALERT,Color("#ffbf65")][v.role]

func _draw_route(r: Rect2, v: Dispatch.Vehicle) -> void:
	var center := r.get_center()
	var units := r.size/AREA
	var color := _unit_color(v)
	var trip := v.trip
	var p := center+Vector2(v.target.position.x,v.target.position.z)*units
	var last := center+Vector2(trip.destination.x,trip.destination.z)*units
	if v.state==Dispatch.Vehicle.State.DRIVING:
		var line := PackedVector2Array([p])
		for m in range(ceili(v.travel)+10,ceili(trip.meters),10):
			var x := trip.path.sample_baked(m) if m<trip.approach else trip.road.line.sample_baked(trip.start+(m-trip.approach)*trip.heading)
			line.append(center+Vector2(x.x,x.z)*units)
		line.append(last)
		var clip := PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)])
		var width := 5. if v.role==Dispatch.Vehicle.Role.APC else 3.
		for segment in Geometry2D.intersect_polyline_with_polygon(line,clip):
			if segment.size()<2:continue
			if v.role!=Dispatch.Vehicle.Role.TANK:draw_polyline(segment,INK,width+3.,true)
			draw_polyline(segment,color,width,true)
		draw_circle(last,5.,INK)
		draw_circle(last,3.,color)
	if r.has_point(p):
		draw_circle(p,8.,INK)
		draw_circle(p,6.,color)
		draw_circle(p,2.7,INK)

func _route_panel(p: Vector2, active: Array) -> void:
	txt(p+Vector2(0,24),"출동 현황",21,PAPER,heavy)
	txt(p+Vector2(0,50),"남은 도로 거리와 예상 도착 시간",14,PALE)
	var y := p.y+72.
	for v in active:
		var tint := _unit_color(v)
		var x := p.x
		draw_rect(Rect2(x,y,236,116),Color("#122c44"))
		draw_rect(Rect2(x,y,4,116),tint)
		txt(Vector2(x+17,y+28),v.label,17,tint,heavy)
		txt(Vector2(x+82,y+28),v.trip.origin,16,PAPER,heavy)
		if v.state==Dispatch.Vehicle.State.DRIVING:
			txt(Vector2(x+17,y+59),_distance(v.remaining()),21,PAPER,LATIN)
			txt(Vector2(x+142,y+58),"약 %d초"%ceili(v.eta()),17,tint,heavy)
			var status := "도로 주행 중" if v.target.visible else "지도 밖에서 접근 중"
			if v.trip.underground(v.travel):status="지하 도로 주행 중"
			txt(Vector2(x+17,y+85),status,14,PALE)
		else:
			txt(Vector2(x+17,y+62),v.status(),17,PAPER,heavy)
		draw_rect(Rect2(x+17,y+97,201,4),Color("#2c4861"))
		draw_rect(Rect2(x+17,y+97,201*v.travel/v.trip.meters,4),tint)
		y+=128.
	txt(p+Vector2(0,490),"지도 안의 남은 경로를 표시합니다.",14,PALE)
	txt(p+Vector2(0,519),"M   게임으로 돌아가기",15,GOLD,heavy)

func _atlas() -> void:
	var active := sim.dispatch.vehicles.filter(func(v):return v.target.live and v.trip!=null)
	var p := _panel("지도 · 빠른 이동",794 if active.is_empty() else 1050,708)
	var r := Rect2(p+Vector2(42,90),Vector2(710,545))
	zones.map_point=r
	draw_texture_rect(MAP,r,false)
	var units := r.size/AREA
	var origin := r.get_center()
	for o in sim.city.blocks.changed.values():
		if not o.live:
			draw_circle(origin+Vector2(o.start.x,o.start.z)*units,1.83,Color.ORANGE_RED)
	for d in sim.city.decks:
		if not d.live:draw_circle(origin+Vector2(d.start.x,d.start.z)*units,2.,Color.DARK_RED)
	if not active.is_empty():
		for v in active:_draw_route(r,v)
		_route_panel(p+Vector2(778,90),active)
	for entry in [["남천동",-2040,1030],["광안리",-1780,-635],["민락동",-796,-505],["센텀시티",32,-1690],["마린시티",977,-490],["광안리 해수욕장",-1470,351],["광안대교",-478,841],["수영만",490,1233],["동백섬",1590,-48],["해운대",2260,-901],["수영강",-718,-1555]]:
		txt(origin+Vector2(entry[1],entry[2])*units+Vector2(0,5),entry[0],16,PAPER,heavy,true,true)
	var at := sim.body.position
	_marker(origin+Vector2(at.x,at.z)*units,1.22)
	_quest_map(origin,units,r)
	txt(p+Vector2(397,665),"지도를 클릭해 이동    ·    I  건물 정보    ·    5.6 × 4.3 km",15,GOLD,heavy,true)
	txt(p+Vector2(397,691),"국토교통부 GIS건물통합정보  ·  © OpenStreetMap contributors (ODbL)  ·  3D-GloBFP",12,PALE,font,true)

func _radar() -> void:
	var at := sim.body.position
	var p := Vector2(123,624)
	var s := .168 if sim.flying else .43
	var r := Rect2(p-Vector2(90,68),Vector2(180,136))
	draw_rect(r,Color(.029,.122,.19,.9))
	var origin := p-Vector2(at.x,at.z)*s
	var visible_region := r.intersection(Rect2(origin-AREA*.5*s,AREA*s))
	var scale_map := MAP.get_size()/AREA
	var from := Rect2(((visible_region.position-origin)/s+AREA*.5)*scale_map,visible_region.size/s*scale_map)
	draw_texture_rect_region(MAP,visible_region,from,Color(1.,1.,1.,.87))
	for obj in sim.city.blocks.changed.values():
		var t := origin+Vector2(obj.start.x,obj.start.z)*s
		if r.has_point(t):draw_circle(t,2.8,Color.ORANGE_RED)
	for u in sim.dispatch.units:
		if not u.target.live or not u.target.visible:continue
		var t := origin+Vector2(u.target.position.x,u.target.position.z)*s
		if not r.has_point(t):continue
		if u is Dispatch.Vehicle:
			draw_rect(Rect2(t-Vector2.ONE*5.,Vector2.ONE*10.),INK)
			draw_rect(Rect2(t-Vector2.ONE*3.55,Vector2.ONE*7.1),ALERT if u.army else BLUE)
			continue
		draw_circle(t,5. if u.air else 3.8,INK)
		draw_circle(t,3.7 if u.air else 2.6,ALERT if u.army else BLUE)
	draw_rect(r,Color(.9,.96,1,.67),false,1.5)
	_marker(p,1.)
	_quest_map(origin,Vector2.ONE*s,r)
	txt(Vector2(43,575),"N",16,PAPER,LATIN,false,true)

func _icon(o: Vector2, id: int, col: Color) -> void:
	if id==Sim.Skills.FIST:
		for j in 4:
			draw_rect(Rect2(o.x-12+6*j,o.y-12+absf(1.5-j)*2,6,12),col,false,1.8)
		draw_polyline(PackedVector2Array([o+Vector2(-11,2),o+Vector2(-7,12),o+Vector2(8,12),o+Vector2(12,2),o+Vector2(3,-3),o+Vector2(-2,1),o+Vector2(3,6)]),col,2.,true)
	elif id==3:
		for j in 3: draw_arc(o,5+j*5,-PI*.76,PI*1.08,28,col,2.,true)
	else:
		if id!=1:
			draw_arc(o+Vector2(5,-5),8.,0.,TAU,20,col,2.5,true)
			if id==2: draw_circle(o+Vector2(5,-5),4,col)
		for i in range(-1,2):
			var a := o+Vector2(i*5,i*5)
			draw_line(a+Vector2(-11,11),a+Vector2(12,-12)*(1. if id==1 else -.14),col,2.3,true)

func _lock(p: Vector2, col: Color) -> void:
	draw_arc(p+Vector2(0,-3),6.3,PI,TAU,24,col,2.2,true)
	draw_rect(Rect2(p.x-9,p.y-3,18,14),col)
	draw_circle(p+Vector2(0,3),2.2,INK)
	draw_line(p+Vector2(0,3),p+Vector2(0,7),INK,1.8)

func _skills() -> void:
	var p := _panel("퀘스트 수첩",752,636)
	var k := sim.skills
	txt(p+Vector2(586,52),"기술   %d / 4"%k.count(),18,MINT,heavy,true)
	for row in 4:
		var id: int=Sim.Skills.ORDER[row]
		var active := id==k.current()
		var done := k.has(id)
		var col := MINT if done or k.ready(id) else (GOLD if active else PALE)
		var line := p+Vector2(34,99+103*row)
		draw_rect(Rect2(line,Vector2(684,91)),Color("#193950") if active else Color("#10273e"))
		draw_rect(Rect2(line,Vector2(4,91)),col if active or done else Color("#355069"))
		_icon(line+Vector2(42,44),id,col)
		var state := "보상 수령" if done else "잠김"
		if active:state="보고 가능" if k.ready(id) else ("진행 중" if k.working(id) else "수락 가능")
		txt(line+Vector2(81,32),Sim.Skills.TITLES[id],20,PAPER,heavy)
		txt(line+Vector2(326,31),Sim.Skills.CLIENTS[id]+"   ·   "+Sim.Skills.JOBS[id],15,PALE)
		txt(line+Vector2(615,31),state,15,col,heavy,true)
		var summary: String=["수영만의 비행 고리 4개 통과","해변에서 필름 2통 회수","야간 운석 조사와 핵 안정화","열선으로 해상 등표 3개 점등"][id]
		if active:
			summary=k.goal(id)
			if k.working(id):summary=k.instruction(id,app.settings.hour==2)+"    %d / %d"%[k.progress(id),k.STEPS[id]]
			if sim.pedestrians.unavailable(id):summary="의뢰인 사망    ·    Esc 메뉴에서 도시 복구"
		txt(line+Vector2(81,60),summary,16,col if active else PALE)
		txt(line+Vector2(608,60),"%s  [ %s ]"%[Sim.POWERS[id],Sim.Skills.KEYS[id]],17,col,heavy,true)
		draw_rect(Rect2(line+Vector2(81,74),Vector2(580,3)),Color("#345068"))
		var progress: float=1. if done or k.ready(id) else float(k.progress(id))/k.STEPS[id]
		if progress>0.:draw_rect(Rect2(line+Vector2(81,74),Vector2(580*progress,3)),col)
	var note := "광안리 해변에서 G로 의뢰를 받으세요. 목표를 마친 뒤 의뢰인에게 돌아가면 기술을 배웁니다."
	if k.current()<0:note="모든 기술을 배웠습니다. 진행 초기화를 선택하면 네 의뢰를 처음부터 다시 진행할 수 있습니다."
	txt(p+Vector2(34,536),note,15,PALE)
	button("forget","진행 초기화",p.x+34,p.y+558,180,50)
	button("resume","계속하기",p.x+452,p.y+558,260,50,true)
	txt(p+Vector2(677,590),"K",20,INK,LATIN,true)

func _forget() -> void:
	var p := _panel("퀘스트 초기화",508,273)
	txt(p+Vector2(34,125),"배운 기술과 퀘스트 기록을 모두 지울까요?",17,PAPER)
	txt(p+Vector2(34,158),"도시와 점수는 유지됩니다. 되돌릴 수 없습니다.",16,PALE)
	button("cancel","취소",p.x+34,p.y+191,204,47)
	button("clear_skills","초기화",p.x+257,p.y+191,207,47)

func _dialogue() -> void:
	var talk := sim.talk
	var quest := talk.topic!=talk.Topic.CHAT
	var p := Vector2(256,484 if quest else 520)
	var h := 240. if quest else 204.
	draw_rect(Rect2(p,Vector2(854,h)),Color("#071627f5"))
	draw_rect(Rect2(p,Vector2(854,3)),GOLD)
	stripes(p+Vector2(25,24))
	txt(p+Vector2(62,42),talk.speaker,22,GOLD,heavy)
	var role: String=Sim.Skills.JOBS[talk.client] if talk.client>=0 else "시민"
	txt(p+Vector2(143,41),role+"   ·   "+talk.place,15,PALE)
	txt(p+Vector2(778,40),"Esc   취소",15,PALE,font,true)
	var y := 0.
	if quest:
		var status := "새 의뢰" if talk.topic==talk.Topic.OFFER else ("의뢰 완료" if talk.topic==talk.Topic.REWARD else "진행 중")
		txt(p+Vector2(32,84),status+"    /    "+Sim.Skills.TITLES[talk.client],18,MINT,heavy)
		_icon(p+Vector2(676,77),talk.client,GOLD)
		txt(p+Vector2(707,84),"보상   "+Sim.POWERS[talk.client],17,GOLD,heavy)
		y=36.
	var px := 19
	while px>13 and font.get_string_size(talk.line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>792.:px-=1
	txt(p+Vector2(32,94+y),talk.line,px,PAPER)
	if talk.stage==0:
		for i in 2:
			var x := 29.+i*402.
			var chosen := i==talk.selected
			area(p.x+x,p.y+130+y,386,48,GOLD if chosen else Color("#1c3852"))
			txt(p+Vector2(x+195,161+y),str(i+1)+"    "+talk.choices[i],17,INK if chosen else PAPER,heavy,true)
	else:
		area(p.x+528,p.y+130+y,286,48,GOLD)
		txt(p+Vector2(675,161+y),"G    고마워요. 다음에 봬요!",17,INK,heavy,true)

func _vitals() -> void:
	var d := sim.dispatch
	var hp_color := MINT if d.hp>50 else (GOLD if d.hp>25 else ALERT)
	area(30,165,270,54,PANEL,Color.TRANSPARENT,0.)
	draw_rect(Rect2(30,165,4,54),hp_color)
	draw_rect(Rect2(49,181,14,4),hp_color)
	draw_rect(Rect2(54,176,4,14),hp_color)
	txt(Vector2(72,189),"체력",15,PAPER,heavy)
	txt(Vector2(236,190),"%d / %d"%[d.hp,Dispatch.MAX_HP],19,hp_color,LATIN,true)
	draw_rect(Rect2(50,199,228,7),Color("#34495e"))
	if d.hit_flash>0.:
		draw_rect(Rect2(50,199,228.*(d.hp+d.last_hit*d.hit_flash/.72)/Dispatch.MAX_HP,7),ALERT)
	draw_rect(Rect2(50,199,228.*d.hp/Dispatch.MAX_HP,7),hp_color)
	for j in range(1,10):draw_line(Vector2(50+j*22.8,199),Vector2(50+j*22.8,206),INK,1.)
	if d.hit_flash>0.:
		var fade := d.hit_flash/.72
		draw_rect(Rect2(-offset/ratio,size/ratio),Color(.77,.047,.023,fade*fade*.22))
		txt(Vector2(124,190),"−%d"%d.last_hit,19,ALERT,heavy)
		var opacity := minf(1.,fade*3.)
		area(566,486,234,38,Color(.16,.04,.055,.9*opacity),Color(1.,.37,.28,opacity))
		txt(Vector2(683,511),"%s    −%d HP"%[d.hit_from,d.last_hit],17,Color(1.,.8,.72,opacity),heavy,true)
	var call := d.incidents
	var heat := sim.city.response.heat
	var y := 225.
	if not call.service.is_empty():
		area(30,y,270,57,PANEL,Color.TRANSPARENT,0.)
		txt(Vector2(50,y+25),"목격자  ·  "+call.service+" 신고 중",16,GOLD,heavy)
		txt(Vector2(235,y+25),"%.1f초"%call.remaining,14,PAPER)
		draw_rect(Rect2(50,y+38,228,6),Color("#34495e"))
		draw_rect(Rect2(50,y+38,228.*(1.-call.remaining/call.REPORT_TIME),6),GOLD)
		if is_instance_valid(call.caller):
			var at := call.caller.position+Vector3.UP*2.1
			if not sim.camera.is_position_behind(at):
				var p := local_mouse(sim.camera.unproject_position(at))
				if Rect2(316,90,702,520).has_point(p):
					txt(p-Vector2(0,8),call.service+" 신고",15,GOLD,heavy,true,true)
		y+=63.
	if d.level!=Dispatch.Level.QUIET:
		var army := d.level==Dispatch.Level.JOINT
		var tint := ALERT if army else BLUE
		area(30,y,270,42,PANEL,Color.TRANSPARENT,0.)
		stripes(Vector2(49,y+12),tint)
		txt(Vector2(85,y+27),"경찰 · 군 합동 출동" if army else "경찰 출동",16,tint,heavy)
		if d.lost>1.:
			txt(Vector2(207,y+26),"수색 %d초"%ceili(Dispatch.SEARCH_TIME-d.lost),13,PAPER)
		elif not d.reported_by.is_empty():
			txt(Vector2(209,y+26),d.reported_by+" 접수",14,PALE)
		y+=48.
		for v in d.vehicles:
			if not v.target.live or v.state==Dispatch.Vehicle.State.PARKED:continue
			area(30,y,270,34,PANEL,Color.TRANSPARENT,0.)
			txt(Vector2(42,y+22),v.label,14,_unit_color(v),heavy)
			if v.state==Dispatch.Vehicle.State.DRIVING:
				txt(Vector2(94,y+22),v.trip.origin,13,PAPER)
				txt(Vector2(188,y+22),_distance(v.remaining()),14,PALE,LATIN)
				txt(Vector2(251,y+22),"%d초"%ceili(v.eta()),14,_unit_color(v),heavy)
			else:
				txt(Vector2(94,y+22),v.status(),14,PAPER)
			y+=36.
		_threats(d)
	if heat>1.:
		area(30,y,203,31,PANEL,Color.TRANSPARENT,0.)
		txt(Vector2(48,y+21),"혼란도",14,PAPER,heavy)
		for i in 5:
			area(104+i*23,y+10,17,12,(GOLD if i<3 else ALERT) if heat>20.*i else Color("#3c5166"),Color.TRANSPARENT,3.)

func _threats(d: Dispatch) -> void:
	var soon := INF
	var label := ""
	var shell_in := INF
	var occupied: Array[Vector2]=[]
	for u in d.units:
		if not u.target.live or not u.target.visible:continue
		if u is Dispatch.Vehicle and sim.body.position.distance_squared_to(u.target.position)>300.*300.:continue
		if not u.seen and not u is Dispatch.Vehicle:continue
		var at := u.target.position
		var aiming := u.windup>0.
		if aiming and u is Dispatch.Vehicle:shell_in=u.windup
		var tint := ALERT if aiming else (Color("#ffc184") if u.army else BLUE)
		if aiming:
			if u.windup<soon:
				soon=u.windup
				label=u.label
			# Point toward the source even when the attacker is behind the camera.
			var v := sim.camera.to_local(at)
			var a := Vector2(v.x,v.z).angle()
			draw_arc(Vector2(683,384),62.,a-.21,a+.21,22,INK,6.,true)
			draw_arc(Vector2(683,384),62.,a-.21,a+.21,22,tint,3.5,true)
		at.y+=u.target.size.y*.5+.54 if u is Dispatch.Vehicle else (3.7 if u.air else 1.12)
		if sim.camera.is_position_behind(at):continue
		var p := local_mouse(sim.camera.unproject_position(at))
		if not Rect2(65,99,1236,523).has_point(p):continue
		if p.x<320. and p.y<409.:continue
		if sim.info and p.x>1024. and p.y<223.:continue
		if occupied.any(func(prev):return absf(p.x-prev.x)<86. and absf(p.y-prev.y)<28.):continue
		occupied.append(p)
		draw_colored_polygon(PackedVector2Array([p+Vector2(-5,-5),p+Vector2(5,-5),p]),tint)
		if aiming or u.air or u is Dispatch.Vehicle or sim.body.position.distance_squared_to(at)<35.*35.:
			txt(p-Vector2(0,11),u.label,14,tint,heavy,true,true)
	var incoming := d.rounds.any(func(b):return b.shell)
	if shell_in<INF or incoming:
		area(510,86,338,47,Color("#7e2419f2"),ALERT)
		stripes(Vector2(528,101),GOLD)
		txt(Vector2(700,115),"포탄 접근 중   ·   폭발 반경 6m" if incoming else "전차 포격까지 %.1f초   ·   벗어나세요"%shell_in,17,PAPER,heavy,true)
	elif soon<INF:
		area(542,89,274,38,Color("#571f21ee"),ALERT)
		txt(Vector2(683,114),label+" 조준 중   ·   이동해 피하세요",16,PAPER,heavy,true)

func _danger() -> bool:
	if sim.reaction.active():return true
	var center := sim.body.position+Sim.PlayerDamage.CENTER
	var warning := ""
	if not sim.flying and sim.body.velocity.y < -Sim.PlayerDamage.FALL_LIMIT:
		warning="추락 위험   ·   F  비행으로 전환"
	elif sim.power!=Sim.Skills.FIST and sim.dispatch.hit_flash<=0. and sim.hit.get("found",false) and sim.cooldown[sim.power]<=0.:
		var d := center.distance_to(sim.hit.point)
		var predicted := Sim.PlayerDamage.blast_damage(sim.power,d,Sim.PlayerDamage.ATTACK_RADII[sim.power])
		if predicted>0:warning="%s 근접 위험   ·   %.1f m"%[Sim.POWERS[sim.power],d]
	for shot in sim.shots:
		if shot.rock and center.distance_to(shot.end)<Sim.PlayerDamage.ATTACK_RADII[2]:
			warning="운석 착탄 %.1f초 전   ·   피하세요"%maxf(0.,shot.life-shot.age)
	if warning.is_empty():return false
	area(551,408,264,33,Color("#371c12ed"),Color("#ecab50"))
	txt(Vector2(683,430),warning,15,GOLD,heavy,true)
	return true

func _diamond(p: Vector2, r: float, col: Color) -> void:
	for size_offset in [2.,0.]:
		var d := r+float(size_offset)
		draw_colored_polygon(PackedVector2Array([p+Vector2(0,-d),p+Vector2(d,0),p+Vector2(0,d),p-Vector2(d,0)]),INK if size_offset>0. else col)
	draw_circle(p,r*.3,INK)

func _quest_map(origin: Vector2, scale_map: Vector2, bounds: Rect2) -> void:
	var job := sim.skills.current()
	if job<0:return
	var at := sim.objectives.waypoint
	var pt := origin+Vector2(at.x,at.z)*scale_map
	var tint := MINT if sim.skills.ready(job) else GOLD
	var small := bounds.size.x<200.
	pt=pt.clamp(bounds.position+Vector2.ONE*10.,bounds.end-Vector2.ONE*10.)
	_diamond(pt,6. if small else 10.,tint)
	if not small:
		draw_line(pt+Vector2(5,-5),pt+Vector2(27,-38),INK,4.)
		draw_line(pt+Vector2(5,-5),pt+Vector2(27,-38),tint,2.)
		txt(pt+Vector2(32,-33),sim.objectives.label,16,tint,heavy,false,true)

func _quest_hud() -> void:
	var k := sim.skills
	var id := k.current()
	if id<0 or sim.reaction.active():return
	var q := sim.objectives
	var col := ALERT if q.lost else (MINT if k.ready(id) else GOLD)
	var y := 237. if sim.info else 82.
	var dist := sim.body.position.distance_to(q.waypoint)
	draw_rect(Rect2(1026,y,302,102),PANEL)
	draw_rect(Rect2(1026,y,3,102),col)
	_diamond(Vector2(1049,y+23),8.,col)
	txt(Vector2(1067,y+29),Sim.Skills.TITLES[id],17,PAPER,heavy)
	var status := "%d / %d"%[k.progress(id),k.STEPS[id]] if k.working(id) else ("보고" if k.ready(id) else "수락")
	txt(Vector2(1292,y+29),status,15,col,heavy,true)
	txt(Vector2(1043,y+58),q.instruction,15,col,heavy)
	txt(Vector2(1043,y+84),Sim.Skills.CLIENTS[id]+"   ·   보상  "+Sim.POWERS[id],14,PALE)
	txt(Vector2(1280,y+84),_distance(dist),15,PAPER,LATIN,true)
	if q.collecting:
		area(564,469,238,41,PANEL,GOLD)
		txt(Vector2(687,496),"G    필름 통 줍기",17,GOLD,heavy,true)
		return
	var target := q.waypoint
	if not k.working(id):target.y+=2.13
	elif id==1:target.y+=.79
	var local := sim.camera.to_local(target)
	var center := Vector2(683,384)
	var point := center
	if local.z<-.01:point=local_mouse(sim.camera.unproject_position(target))
	var edge := local.z>=-.01 or not Rect2(102,124,1162,448).has_point(point)
	if edge:
		var dir := point-center
		if local.z>=-.01:dir=Vector2(local.x if absf(local.x)>.03 else .05,-local.y)
		if dir.length_squared()<.0001:dir=Vector2.RIGHT
		dir=dir.normalized()
		if local.z>=0. and absf(local.x)<absf(local.z)*.2:dir=Vector2(signf(dir.x),0.)
		point=center+dir/maxf(absf(dir.x)/424.,absf(dir.y)/182.)
		var side := dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([point+dir*26.,point+dir*14.+side*8.,point+dir*14.-side*8.]),col)
	elif k.working(id) and id!=1:
		# Leave the lens, meteor core and the gate centre clear for aiming.
		point.y-=46.
	_diamond(point,9.,col)
	if dist>4. or k.working(id) or edge:
		var caption := q.label+"    "+_distance(dist)
		txt(point-Vector2(0,16),caption,15,col,heavy,true,true)
	else:
		txt(point-Vector2(0,16),q.label,16,col,heavy,true,true)

func _hud() -> void:
	if sim.flash>.008:
		draw_rect(Rect2(-offset/ratio,size/ratio),Color(.18,.81,1.,sim.flash) if sim.shock else Color(1.,.61,.09,sim.flash))
	var center := Vector2(683,384)
	var target := GOLD if sim.hit.get("target") or sim.hit.get("pedestrian") or sim.hit.has("job") else PAPER
	if not sim.reaction.active():
		for v in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			draw_line(center+v*6,center+v*14,INK,4,true)
			draw_line(center+v*6,center+v*14,target,2.25,true)
		draw_circle(center,2.45,target)
	var warned := _danger()
	if sim.impact_flash>0.:
		for v in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]:
			draw_line(center+v*7,center+v*13,GOLD,2.6,true)
	if sim.skills.award_time>0.:
		area(475,139,416,51,PANEL,GOLD)
		stripes(Vector2(495,156))
		txt(Vector2(697,172),"기술 습득     "+sim.skills.award,20,GOLD,heavy,true)
	if not warned and not sim.objectives.collecting and sim.message_to<=sim.time and sim.dispatch.hit_flash<=0. and is_instance_valid(sim.talk.nearby):
		area(566,469,234,41,PANEL,MINT)
		txt(Vector2(687,496),"G    "+sim.talk.name_of(sim.talk.nearby)+" 님과 대화",17,MINT,heavy,true)
	var since := sim.time-sim.last_score
	if since<1:
		txt(center+Vector2(29,-24-since*36),"+"+number(sim.gained),30,Color(1,.84,.13,1.-since),LATIN,false,true)
	if sim.message_to>sim.time and sim.dispatch.hit_flash<=0. and not warned:
		txt(center+Vector2(0,80),sim.message,19,PAPER,heavy,true,true)
	area(30,30,270,130,PANEL,Color.TRANSPARENT,0)
	draw_rect(Rect2(30,30,4,130),GOLD)
	stripes(Vector2(50,46))
	txt(Vector2(84,61),"파괴 점수",16,PAPER,heavy)
	txt(Vector2(49,106),number(sim.score),43 if sim.score<999999 else 34,PAPER,LATIN)
	if sim.combo>=2: txt(Vector2(243,98),"x%d"%sim.combo,24,GOLD,LATIN)
	draw_rect(Rect2(50,117,228,4),Color("#536276"))
	draw_rect(Rect2(50,117,2.28*sim.percent,4),GOLD)
	txt(Vector2(50,144),"파괴율  %.2f%%"%sim.percent,13,GOLD)
	txt(Vector2(161,144),"건물  %d / %d"%[sim.destroyed,sim.city.houses.size()],13,PAPER)
	_vitals()
	if sim.info:
		var o=sim.hit.get("target")
		var person=sim.observed
		area(1034,80,294,131 if is_instance_valid(person) else (144 if o and o.map_id else 113),PANEL)
		if is_instance_valid(person):
			var health := float(person.hp)/Sim.Pedestrians.Damage.MAX_HP
			var tint := Color("#61dfb1") if health>.6 else (GOLD if health>.3 else Color("#ff795e"))
			txt(Vector2(1054,108),"I    보행자",15,GOLD,heavy)
			txt(Vector2(1223,108),"%.1f m"%sim.body.position.distance_to(person.position),14,PALE)
			txt(Vector2(1054,138),person.activity(),16,tint if person.hp==0 else PAPER,heavy)
			txt(Vector2(1054,171),"체력   %d / %d"%[person.hp,Sim.Pedestrians.Damage.MAX_HP],15,PAPER,heavy)
			if person.hit_flash>0.:
				txt(Vector2(1223,171),"−%d"%person.last_damage,16,Color("#ff9275"),heavy)
			area(1054,184,251,7,Color("#364657"))
			if health>0.:area(1054,184,251*health,7,tint)
		elif o and sim.dispatch.responders.has(o):
			var u: Dispatch.Unit=sim.dispatch.responders[o]
			txt(Vector2(1054,108),"I    "+u.label,16,ALERT if u.army else BLUE,heavy)
			txt(Vector2(1054,141),"내구도" if u.air or u is Dispatch.Vehicle else "체력",15,PALE)
			txt(Vector2(1120,141),"%d / %d"%[u.hp,u.max_hp],16,PAPER,heavy)
			txt(Vector2(1054,173),u.status() if u is Dispatch.Vehicle else ("조준 중" if u.windup>0. else "추격 중"),15,GOLD)
		elif o and o.map_id:
			var title: String=sim.city.blocks.landmarks.get(str(o.map_id),"건물 정보")
			txt(Vector2(1054,108),"I    "+title.left(18),14,GOLD,heavy)
			var floors := "%d층"%o.level_count if o.known_floors else "층수 미상"
			txt(Vector2(1054,143),"%.1f m   ·   %s   ·   #%d"%[o.full,floors,o.geo_id],16,PAPER,heavy)
			var nearby := sim.city.nearest_road(o.start)
			var caption: String=o.SOURCE[o.height_source]
			if not nearby.is_empty():caption+="   ·   "+nearby.left(12)
			txt(Vector2(1054,174),caption,14,PALE)
			var status: String=sim.city.blocks.damage.status(o)
			var remaining := roundi(o.level_count*o.size.y/o.full)
			txt(Vector2(1054,204),"%s   ·   현재 %s%d층"%[status,"" if o.known_floors else "약 ",remaining],15,PALE if status=="정상" else GOLD,heavy)
		else:
			txt(Vector2(1054,108),"I    현장 정보",15,GOLD,heavy)
			txt(Vector2(1054,148),"건물, 보행자나 출동 대원을 조준하세요",14,PALE)
	area(984,32,344,36,PANEL)
	txt(Vector2(1160,56),"K   퀘스트     V   "+sim.perspective()+"     T   "+["낮","노을","밤"][app.settings.hour]+"     ESC   메뉴",14,PAPER,font,true)
	if app.settings.minimap: _radar()
	_quest_hud()
	area(30,700,207,35,PANEL)
	txt(Vector2(48,724),"M",22,GOLD,LATIN)
	txt(Vector2(75,723),Coast.district(sim.body.position),16,PAPER,heavy)
	if sim.street!="" and sim.body.position.y<24:
		area(30,739,207,24,PANEL)
		txt(Vector2(48,757),sim.street.left(17),14,PALE)
	txt(Vector2(1267,673),"%d m"%maxi(0,roundi(sim.body.position.y)),32,PAPER,LATIN,true,true)
	if sim.reaction.active():
		var k := sim.reaction
		area(536,667,294,65,PANEL,Color.TRANSPARENT,7.)
		txt(Vector2(683,696),k.status(),18,PAPER,heavy,true)
		var progress := clampf(k.grounded/(k.rest+k.duration),0.,1.)
		draw_rect(Rect2(560,711,246,4),Color("#435165"))
		draw_rect(Rect2(560,711,246*progress,4),GOLD)
		return
	for slot in Sim.Skills.BAR.size():
		var i: int=Sim.Skills.BAR[slot]
		var x := 441.+slot*96.+(10 if i==3 else 0)
		var active := i==sim.power
		var locked := not sim.skills.has(i)
		var col := GOLD if active else PAPER
		area(x,654,86,78,PANEL,GOLD if active else Color(.8,.9,1.,.44))
		if active: area(x,731,86,4,GOLD,Color.TRANSPARENT,0)
		if sim.cooldown[i]>.02:
			var h: float = sim.cooldown[i]/Sim.COOLDOWNS[i]*75.
			area(x+1,731-h,84,h,Color(1.,.83,.34,.21),Color.TRANSPARENT,h*.1)
		txt(Vector2(x+14,677),Sim.Skills.KEYS[i],18,PALE if locked else col,LATIN)
		if locked:
			_lock(Vector2(x+49,682),PALE)
			txt(Vector2(x+46,720),Sim.POWERS[i],16,PALE,font,true)
			draw_rect(Rect2(x+2,731,82*sim.skills.fraction(i),3),MINT)
			continue
		_icon(Vector2(x+49,683),i,col)
		var caption: String=Sim.POWERS[i] if i not in [2,3] or sim.cooldown[i]<=0 else "%.1f초"%sim.cooldown[i]
		if i==3 and sim.cooldown[i]<=0.:
			txt(Vector2(x+34,720),caption,15,col,heavy,true)
			txt(Vector2(x+69,720),"−%d"%Sim.PlayerDamage.SELF_PEAK[3],15,ALERT,heavy,true)
		else:
			txt(Vector2(x+46,720),caption,16,col,heavy,true)
	area(1203,689,125,43,PANEL)
	txt(Vector2(1229,719),"F",23,GOLD,LATIN)
	txt(Vector2(1259,717),sim.mode(),18,PAPER,heavy)
	if sim.time<sim.hint_to:
		var y := 32. if app.settings.third_person else 599.
		area(337,y,682,36,PANEL)
		var tip := "WASD  이동     Shift  가속     V  시점     F  비행     Space / C  상승 · 하강     클릭  공격     I  현장 정보"
		if sim.flying and sim.body.position.y>20.:tip="WASD  이동     Shift  가속     V  시점     클릭  공격     착지할 때는 C로 내려온 뒤 F를 누르세요"
		elif sim.skills.current()>=0:tip="WASD  이동     G  대화와 줍기     클릭  공격     Q  주먹     F  비행     K  퀘스트 수첩"
		txt(Vector2(683,y+24),tip,15,PAPER,heavy,true)

func _draw() -> void:
	if app==null: return
	ratio=minf(size.x/WIDTH,size.y/HEIGHT)
	offset=(size-Vector2(WIDTH,HEIGHT)*ratio)*.5
	zones.clear()
	if screen=="loading" or screen=="title" or (screen!="game" and background=="title"):
		_backdrop()
	draw_set_transform(offset,0,Vector2.ONE*ratio)
	match screen:
		"title","loading": _headline()
		"game":
			if sim.talk.active:_dialogue()
			elif not hide_hud: _hud()
		"pause": _pause()
		"skills": _skills()
		"forget": _forget()
		"defeat": _defeat()
		"controls": _help()
		"settings": _settings()
		"map": _atlas()
		"reset": _confirm()
