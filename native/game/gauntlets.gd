extends Node3D

# The first-person forearms share the pilot's shell material and colours.
# Anchor each elbow behind the moving glove, never advance the camera.
const Suit = preload("res://game/flight_suit.gd")
var arms: Array[Node3D]=[]

func setup() -> void:
	var suit := Suit.new()
	for s: float in [-1.,1.]:
		var fore := suit.joint(self,Vector3.ZERO)
		arms.append(fore)
		suit.shell(fore,Suit.FABRIC,[[-.245,.063,.068,0.],[-.108,.088,.09,0.],[.028,.08,.081,0.],[.18,.089,.091,0.],[.48,.115,.117,0.]],0)
		suit.shell(fore,Suit.COAL,[[-.07,.082,.087,0.],[-.014,.092,.097,0.],[.036,.083,.086,0.]],1)
		suit.shell(fore,Suit.ARMOUR,[[.041,.084,.088,0.],[.13,.099,.1,0.],[.232,.103,.104,0.]])
		suit.shell(fore,Suit.AMBER,[[.116,.1,.102,0.],[.15,.103,.103,0.]],4)
		suit.shell(fore,Suit.ARMOUR,[[-.237,.068,.072,0.],[-.125,.091,.094,0.],[-.054,.083,.089,0.]])
		suit.shell(fore,Suit.AMBER,[[-.231,.07,.074,0.],[-.184,.084,.086,0.]],4)
		suit.shell(fore,Suit.COAL,[[-.296,.052,.061,0.],[-.247,.063,.069,0.],[-.227,.063,.067,0.]],0)
		suit.shell(fore,Suit.FABRIC,[[-.42,.052,.042,0.],[-.388,.078,.064,0.],[-.325,.073,.067,0.],[-.28,.051,.056,0.]],0)
		suit.panel(fore,Vector3(0,-.345,.055),Vector3(.119,.074,.03),Suit.ARMOUR)
		suit.panel(fore,Vector3(0,-.339,.071),Vector3(.079,.012,.006),Suit.AMBER,4)
		for j in 4:
			var x := (j-1.5)*.034
			suit.panel(fore,Vector3(x,-.395+.045*absf(x),.036),Vector3(.031,.056,.063),Suit.ARMOUR)
			suit.panel(fore,Vector3(x,-.41+.045*absf(x),-.018),Vector3(.031,.04,.048),Suit.COAL)
		suit.panel(fore,Vector3(-s*.065,-.36,-.014),Vector3(.053,.078,.065),Suit.FABRIC,0,s*.28)
	suit.finish()
	for arm in arms:
		for child in arm.get_children():child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func pose(pilot, equipped: bool) -> void:
	visible=equipped
	if not visible:return
	for i in 2:
		var s := float(2*i-1)
		var reach: float=pilot.extension() if pilot.leading==i else 0.
		var bob: float=sin(pilot.clock*3.1+s)*.008+pilot.gait*.028*sin(pilot.phase+s*1.57)
		var ready := Vector3(s*.392,-.244+bob,-.56)
		var glove := ready.lerp(Vector3(s*.044,-.042,-.883),reach)
		var axis := Vector3(s*(.26+.26*reach),-.80+.36*reach,.47+.34*reach).normalized()
		arms[i].basis=Basis(Quaternion(Vector3.UP,axis))*Basis(Vector3.UP,s*(.62-.39*reach))
		arms[i].position=glove+axis*.366
