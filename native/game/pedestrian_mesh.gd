extends RefCounted

# One resting pose per outfit, facing -Z. UV.x selects the moving joint
# (sign for left/right), UV.y marks fabric dyed with the instance colour.
const COUNT := 6
const DARK := Color("#202129")
const WHITE := Color("#ecebe3")
const LEATHER := Color("#694435")
const LENS := Color("#293743")
const SHADOW := Color("#303440")
const SEAM := Color("#abaeb7")
var st := SurfaceTool.new()

func ring(color: Color, joint: int, x: float, sections: Array, dye := false, sides := 10) -> void:
	st.set_color(color.srgb_to_linear())
	st.set_uv(Vector2(joint,1. if dye else 0.))
	var prev := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in sections.size():
		var r: Array=sections[i]
		var center := Vector3(x,r[0],r[3])
		var row := PackedVector3Array()
		var ns := PackedVector3Array()
		var lo: Array=sections[maxi(i-1,0)]
		var hi: Array=sections[mini(i+1,sections.size()-1)]
		for j in sides:
			var angle := TAU*j/sides
			var u := sin(angle)
			var v := cos(angle)
			row.append(center+Vector3(u*r[1],0,v*r[2]))
			var slope: float=(lo[1]-hi[1])*u*u+(lo[2]-hi[2])*v*v+(lo[3]-hi[3])*v
			ns.append(Vector3(u,clampf(slope/maxf(.028,hi[0]-lo[0]),-1.,1.),v*r[1]/r[2]).normalized())
		for j in sides:
			var k := (j+1)%sides
			if i==0 or i==sections.size()-1:
				st.set_normal(Vector3.DOWN if i==0 else Vector3.UP)
				st.add_vertex(center)
				st.add_vertex(row[j if i==0 else k])
				st.add_vertex(row[k if i==0 else j])
			if i==0:continue
			st.set_normal(normals[j])
			st.add_vertex(prev[j])
			st.set_normal(ns[j])
			st.add_vertex(row[j])
			st.set_normal(ns[k])
			st.add_vertex(row[k])
			st.add_vertex(row[k])
			st.set_normal(normals[k])
			st.add_vertex(prev[k])
			st.set_normal(normals[j])
			st.add_vertex(prev[j])
		prev=row
		normals=ns

func trim(color: Color, joint: int, p: Vector3, size: Vector3, tilt := 0.) -> void:
	st.set_color(color.srgb_to_linear())
	st.set_uv(Vector2(joint,0))
	var b := Basis(Vector3.BACK,tilt)*Basis.from_scale(size*.5)
	for i in 3:
		var u := b[(i+1)%3]
		var v := b[(i+2)%3]
		for side in [-1,1]:
			var axis: Vector3=b[i]*side
			st.set_normal(axis.normalized())
			var a := p+axis
			var w: Vector3=v*side
			for point in [a-u-w,a-u+w,a+u+w,a+u+w,a+u-w,a-u-w]:
				st.add_vertex(point)

func distant() -> ArrayMesh:
	# Distant figures keep the same joint axes and clothing colours.
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := Color("#d59c78")
	ring(WHITE,0,0,[[.83,.17,.123,0],[1.33,.208,.128,0],[1.4,.129,.079,0]],true,6)
	ring(skin,6,0,[[1.379,.068,.068,-.01],[1.57,.107,.12,-.01],[1.679,.081,.1,0]],false,6)
	ring(DARK,6,0,[[1.546,.106,.092,.033],[1.651,.108,.132,-.01],[1.72,.049,.06,.01]],false,6)
	for s: int in [-1,1]:
		ring(SHADOW,s,.09*s,[[.44,.069,.078,0],[.91,.096,.109,0]],false,5)
		ring(SHADOW,2*s,.09*s,[[.086,.055,.062,0],[.49,.073,.087,0]],false,5)
		ring(SEAM,3*s,.09*s,[[.002,.07,.148,-.062],[.121,.064,.089,-.021]],false,5)
		ring(WHITE,4*s,.217*s,[[1.009,.054,.056,0],[1.332,.077,.084,0]],true,5)
		ring(skin,5*s,.217*s,[[.667,.032,.039,0],[1.054,.058,.062,0]],false,5)
	st.index()
	return st.commit()

func create(style: int, uniform := 0) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := Color(["dca37a","f2c7a7","bd825f","eab899","d79c7b","f4c9ac"][style])
	var hair := Color(["261e1c","513023","2d2323","332420","454448","221b1d"][style])
	var pants := Color(["364766","d1b490","2b303a","404657","252d38","54728a"][style])
	var short_sleeve := style in [0,2,5]
	if uniform:
		short_sleeve=false
		pants=Color("#414a32") if uniform==2 else Color("#1a2c46")
	var jacket := style in [1,4]
	var slim := style%2==1
	var width := .187 if slim else .205
	var pack := style==0 or style==3
	# Hip, waist, shoulders, collar and neck.
	ring(pants,0,0,[[.801,.146,.093,.008],[.887,.17,.127,.008],[.968,.147,.097,0]])
	ring(WHITE,0,0,[[.887,.173,.13,.004],[.918,.17,.123,.005],[1.06,.144 if slim else .162,.11,0],[1.226,width,.131,-.009],[1.35,width+.01,.108,0],[1.397,.13,.081,0],[1.412,.08,.068,0]],true)
	ring(skin,6,0,[[1.376,.062,.061,0],[1.5,.055,.056,-.005]])
	ring(SEAM if jacket else WHITE,0,0,[[1.38,.094,.085,0],[1.412,.072,.074,0],[1.433,.068,.069,0]],not jacket)
	if jacket:
		trim(WHITE,0,Vector3(0,1.242,-.121),Vector3(.093,.282,.037))
		trim(SHADOW,0,Vector3(0,1.028,-.115),Vector3(.012,.23,.02))
		if style==4:
			trim(Color("#9d3a38"),0,Vector3(0,1.239,-.146),Vector3(.042,.248,.01))
	elif style==2:
		for y in [1.2,1.237]:
			ring(WHITE,0,0,[[y,.211,.134,-.009],[y+.017,.211,.134,-.009]])
	elif style==5:
		trim(LEATHER,0,Vector3(0,1.159,-.131),Vector3(.042,.601,.026),-.511)
		ring(LEATHER,0,.158,[[.757,.098,.051,-.092],[.934,.108,.071,-.085]])
	if pack:
		ring(SHADOW,0,0,[[.942,.13,.064,.184],[1.001,.161,.094,.172],[1.291,.151,.089,.161],[1.375,.105,.059,.14]])
		ring(Color("#515d61"),0,0,[[.995,.109,.041,.24],[1.135,.123,.047,.235],[1.16,.1,.033,.227]])
		trim(Color("#d9a353"),0,Vector3(0,1.24,.25),Vector3(.059,.043,.012))
	# Chin and cheekbone profiles, hairline, fringe and facial features.
	ring(skin,6,0,[[1.467,.042,.061,-.05],[1.515,.079,.093,-.028],[1.595,.092,.105,-.018],[1.651,.091,.106,-.01],[1.69,.067,.073,-.004]],false,14)
	ring(hair,6,0,[[1.515,.095,.076,.024],[1.606,.104,.093,.016],[1.654,.103,.13,-.013],[1.698,.081,.101,-.007],[1.718,.036,.056,.003]],false,14)
	if style!=2:ring(hair,6,.043,[[1.603,.009,.009,-.111],[1.659,.05,.032,-.109],[1.688,.043,.026,-.083]])
	ring(skin.darkened(.045),6,0,[[1.538,.016,.016,-.119],[1.557,.012,.019,-.122],[1.591,.007,.01,-.114]],false,6)
	trim(Color("#99534b"),6,Vector3(0,1.517,-.122),Vector3(.042,.007,.005))
	if style==1:
		ring(hair,6,0,[[1.38,.117,.064,.065],[1.456,.127,.082,.049],[1.622,.108,.075,.036]])
	elif style in [3,5]:
		ring(hair,6,0,[[1.371,.032,.027,.154],[1.514,.061,.048,.13],[1.592,.048,.05,.103]])
	if style==2 and uniform!=2:
		ring(WHITE,6,0,[[1.624,.114,.144,-.009],[1.68,.116,.144,-.01],[1.726,.072,.084,0]],true)
		ring(SHADOW,6,0,[[1.62,.103,.079,-.112],[1.635,.108,.092,-.105]])
	if style in [2,4]:trim(DARK,6,Vector3(0,1.58,-.124),Vector3(.052,.009,.015))
	for s: int in [-1,1]:
		ring(skin,6,.091*s,[[1.535,.012,.015,-.003],[1.589,.017,.019,-.006]],false,6)
		if style in [2,4]:
			ring(LENS,6,.045*s,[[1.554,.031,.014,-.118],[1.597,.04,.016,-.118]],false,8)
			trim(DARK,6,Vector3(.09*s,1.587,-.067),Vector3(.009,.009,.115))
		else:
			trim(hair,6,Vector3(.036*s,1.579,-.117),Vector3(.017,.011,.01))
			trim(hair,6,Vector3(.038*s,1.598,-.117),Vector3(.035,.007,.012),-.105*s)
		if style==1:
			ring(hair,6,.089*s,[[1.403,.025,.033,-.036],[1.58,.036,.074,-.029],[1.654,.018,.058,-.018]])
		if pack:trim(SHADOW,0,Vector3(.129*s,1.255,-.081),Vector3(.041,.27,.045),.095*s)
		# Legs, articulated knees and low-top shoes.
		var x := .09*s
		ring(pants,s,x,[[.46,.062,.068,-.012],[.61,.073,.084,-.006],[.814,.089,.117,.003],[.916,.082,.101,.002]])
		ring(pants,2*s,x,[[.105,.056,.057,0],[.319,.073,.079,.016],[.497,.064,.07,-.01]])
		ring(WHITE if style!=4 and not uniform else DARK,3*s,x,[[.035,.061,.137,-.057],[.081,.062,.127,-.054],[.142,.058,.074,-.002]])
		ring(DARK if uniform else (SEAM if style!=4 else LEATHER),3*s,x,[[.001,.061,.135,-.058],[.037,.067,.141,-.058]])
		trim(SHADOW,3*s,Vector3(x,.086,-.114),Vector3(.081,.009,.022))
		# Sleeves, forearms, wrists and hands.
		x=.215*s
		ring(WHITE if not short_sleeve else skin,4*s,x,[[1.007,.051,.054,0],[1.177,.062,.066,0],[1.32,.067,.069,0]],not short_sleeve)
		ring(WHITE,4*s,x,[[1.149,.071,.073,0],[1.296,.072,.081,0],[1.35,.06,.063,0],[1.37,.032,.033,0]],true)
		ring(skin if short_sleeve else WHITE,5*s,x,[[.758,.037,.042,0],[.942,.054,.06,.002],[1.045,.05,.053,0]],not short_sleeve)
		if s==1:ring(DARK,5*s,x,[[.768,.042,.047,0],[.794,.043,.048,0]])
		ring(skin,5*s,x,[[.656,.024,.035,-.009],[.705,.038,.049,-.008],[.768,.032,.033,0]])
	if uniform:_equipment(uniform==2)
	st.index()
	return st.commit()

func _equipment(army: bool) -> void:
	var vest := Color("#414933") if army else Color("#152a45")
	var band := Color("#b7ad7c") if army else Color("#cced65")
	ring(vest,0,0,[[.96,.18,.14,0],[1.18,.216,.172,0],[1.34,.212,.143,0],[1.39,.147,.126,0]])
	ring(DARK,0,0,[[.899,.186,.131,0],[.951,.183,.137,0]])
	if army:
		ring(vest,6,0,[[1.601,.13,.154,0],[1.69,.126,.157,0],[1.749,.087,.103,0],[1.767,.046,.06,0]])
		ring(DARK,6,0,[[1.604,.131,.156,0],[1.627,.133,.156,0]])
	else:
		trim(band,6,Vector3(0,1.663,-.148),Vector3(.032,.042,.012))
	for side: int in [-1,1]:
		ring(DARK,2*side,.09*side,[[.095,.061,.077,0],[.204,.066,.079,0]])
		trim(vest,side,Vector3(side*.156,.719,0),Vector3(.058,.128,.131))
		trim(band,0,Vector3(side*.106,1.266,-.136),Vector3(.103,.038,.048))
		trim(vest.lightened(.12),0,Vector3(.079*side,1.086,-.146),Vector3(.115,.139,.067))
		trim(DARK,0,Vector3(side*.183,.901,0),Vector3(.072,.135,.106))
		ring(band,4*side,.215*side,[[1.212,.074,.081,0],[1.264,.075,.083,0]])
	trim(band,0,Vector3(0,1.226,.156),Vector3(.285,.05,.046))
	# The weapon and forearms share a shoulder pivot in the responder shader.
	trim(DARK,7,Vector3(0,1.343,-.46),Vector3(.078,.088,.55 if army else .39))
	trim(DARK,7,Vector3(0,1.262,-.52),Vector3(.066,.153,.091))
	if army:
		trim(SHADOW,7,Vector3(0,1.354,-.82),Vector3(.041,.042,.25))
		trim(SHADOW,7,Vector3(0,1.413,-.41),Vector3(.059,.066,.152))
