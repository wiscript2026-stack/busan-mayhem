extends RefCounted

# Fictional shop names and fittings. Split the long seafront walls into
# individual storefronts. Only the wall and floor elevations come from GIS.
const Draw = preload("res://game/batches.gd")
const Target = preload("res://game/target.gd")
const WORDS := ["부산 밀면","바다 편의점","M O R N I N G","민락 활어회","해변약국","광안 온천","파도 제과","광안리 국밥","웨이브 서핑","마린 호텔","오션 카페","해운 서점","남천 식당","수영 초밥","모래 공방","동백 다방"]
const SHORT := ["밀면","마트","CAFE","횟집","약국","온천","빵집","국밥","서핑","호텔","카페","책방","식당","초밥","공방","다방"]
const COLORS := ["782f1f","177158","35383c","15526c","187658","753a20","915534","65221d","246283","1e2d3c","2a393d","274c69","902d1c","2c4251","815533","20433d"]
const FRAME := Color("#383b3c")
const CREAM := Color("#d8cab0")
const LIGHT := Color("#ffda9a")
var heavy := FontVariation.new()
var signs := 0

func _label(o: Target, at: Vector3, axes: Basis, text: String, max_width: float, scale: float) -> void:
	var label := Label3D.new()
	label.text=text
	label.font=heavy
	label.font_size=88
	label.pixel_size=minf(scale,max_width/heavy.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,88).x)
	label.position=at-o.start
	label.basis=axes
	label.outline_size=3
	label.outline_modulate=Color("#201811")
	label.modulate=Color("#fff4db")
	label.visibility_range_end=154.
	label.visibility_range_end_margin=10.
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.add_child(label)
	signs+=1

func _unit(city, o: Target, mid: Vector3, axes: Basis, w: float, k: int, detail: bool) -> void:
	var b: Draw=city.b
	var g := o.part
	var out := axes.z
	var right := axes.x
	var color := Color(COLORS[k])
	var face := mid+out*.49
	var floor_h := Vector3.UP
	b.put(g,"shop",face+floor_h*1.48,Vector3(w,3.06,.19),color,axes,o.map_id)
	b.put(g,"trim",face+floor_h*3.78,Vector3(w,1.45,.43),FRAME,axes)
	b.put(g,"sign",face+out*.243+floor_h*3.78,Vector3(w-.14,1.24,.14),color,axes)
	_label(o,face+out*.346+floor_h*3.82,axes,WORDS[k],w-.57,.0094)
	b.put(g,"trim",face+out*.08+floor_h*.204,Vector3(w,.41,.39),FRAME,axes)
	var bays := maxi(3,roundi(w/1.59))
	var gap := w/bays
	for i in bays+1:
		var pillar := face+out*.14+right*(gap*i-w*.5)
		b.put(g,"trim",pillar+floor_h*1.49,Vector3(.105,3.08,.21),FRAME,axes)
	var eyebrow := face+floor_h*3.05+out*.48
	b.put(g,"trim",eyebrow,Vector3(w,.15,1.43),CREAM,axes)
	if not detail:return
	city.illumination.add_fixture(o,face+out*1.38+floor_h*2.83,true)
	var door := face+right*(gap*(1.5 if k%2==0 else bays-1.5)-.5*w)+out*.173
	city.shop_door.emit(o.map_id,door,out)
	b.put(g,"trim",face+out*.15+floor_h*2.46,Vector3(w,.086,.14),FRAME,axes)
	b.put(g,"trim",door+floor_h*1.23,Vector3(.066,2.47,.14),FRAME,axes)
	b.put(g,"trim",door+floor_h*.089,Vector3(gap+.28,.177,.82),CREAM,axes)
	for side: float in [-1.,1.]:
		b.put(g,"trim",door+floor_h*1.12+right*side*.14+out*.084,Vector3(.046,.69,.092),CREAM,axes)
		var end := face+right*side*(w*.5-.13)
		b.put(g,"trim",end+floor_h*1.5+out*.14,Vector3(.265,3.05,.5),FRAME if k%2 else CREAM,axes)
		b.put(g,"trim",end+floor_h*3.82+out*.31,Vector3(.045,1.16,.063),CREAM,axes)
	b.put(g,"lit",eyebrow+out*.53-floor_h*.09,Vector3(w*.91,.042,.08),LIGHT,axes)
	if k%3!=1:
		var slope := axes*Basis(Vector3.RIGHT,.226)
		b.put(g,"trim",eyebrow+out*.22-floor_h*.14,Vector3(w,.12,1.47),color,slope)
		b.put(g,"trim",eyebrow+out*.93-floor_h*.36,Vector3(w,.22,.084),color,axes)
		b.put(g,"trim",eyebrow+out*.968-floor_h*.428,Vector3(w,.044,.03),CREAM,axes)
		for j in bays+1:
			var rib := eyebrow+right*(gap*j-.5*w)+out*.22-floor_h*.14
			b.put(g,"trim",rib,Vector3(.037,.132,1.47),CREAM,slope)
	if w>5.2:
		# Projecting sign, legible from both directions along the street.
		var blade := face+out*1.02+right*(w*.5-.43)+floor_h*3.92
		b.put(g,"trim",blade,Vector3(.237,1.45,1.43),FRAME,axes)
		b.put(g,"sign",blade,Vector3(.264,1.29,1.27),color,axes)
		for side: float in [-1.,1.]:
			_label(o,blade+right*side*.153,axes*Basis(Vector3.UP,side*PI*.5),SHORT[k],1.11,.0064)

func build(city) -> void:
	heavy.base_font=preload("res://art/Korean.ttf")
	heavy.variation_opentype={2003265652:870}
	var shore := PackedVector2Array()
	for item in city.streets.roads:
		if item[4]!="광안해변로":continue
		var pts: Array=item[5]
		for i in range(2,pts.size(),2):
			shore.append(Vector2(pts[i-2],pts[i-1]))
			shore.append(Vector2(pts[i],pts[i+1]))
	for o: Target in city.houses:
		var p := o.start
		if p.x< -1950 or p.x> -820 or p.z< -480 or p.z>770 or o.full<5. or o.skin>=3.:continue
		var lot := Vector2(p.x,p.z)
		var dist := INF
		var aim := Vector2(-765.-p.x,540.-p.z)
		for i in range(0,shore.size(),2):
			var to_street := Geometry2D.get_closest_point_to_segment(lot,shore[i],shore[i+1])-lot
			if to_street.length_squared()<dist:
				dist=to_street.length_squared()
				if dist<55.*55.:aim=to_street
		var detail := dist<55.*55.
		if not detail and (o.skin<1. or o.geo_id%4!=0):continue
		var best := 3.7
		var edge := -1
		for j in o.footprint.size():
			var vec := o.footprint[(j+1)%o.footprint.size()]-o.footprint[j]
			var normal := Vector2(vec.y,-vec.x)
			var score := normal.dot(aim.normalized())
			if score>best and normal.normalized().dot(aim.normalized())>.6:
				edge=j
				best=score
		if edge<0:continue
		var a := o.footprint[edge]
		var c := o.footprint[(edge+1)%o.footprint.size()]
		var w := minf(51. if detail else 17.,a.distance_to(c)*.966)
		var fwd := Vector3(a.x-c.x,0,a.y-c.y).normalized()
		var axes := Basis(fwd,Vector3.UP,fwd.cross(Vector3.UP))
		var mid := Vector3(p.x+.5*(a.x+c.x),o.base_y,p.z+.5*(a.y+c.y))
		var count := maxi(1,roundi(w/9.5)) if detail else 1
		o.part=Draw.Piece.new()
		for i in count:
			var center := mid+fwd*(w*((i+.5)/count-.5))
			_unit(city,o,center,axes,w/count-.026,(o.geo_id*7+o.map_id+5*i)%WORDS.size(),detail)
	print("Shop signs ",signs)
