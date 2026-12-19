extends RefCounted
const Draw = preload("res://game/batches.gd")
const WHITE = Color("#e4e6e5")
const STEEL = Color("#93a7b5")
const BLUE = Color("#46bfff")

# The 25 m stations follow the upper carriageway. Main towers are 500 m apart.
static func cable(s: float) -> float:
	if absf(s)<=250:return 53.+56.*pow(s/250.,2)
	return 42.+67.*pow((450.-absf(s))/200.,2)

static func build(city,stations: Array,center: int) -> void:
	var b: Draw=city.b
	for i in stations.size()-1:
		var a := Vector3(stations[i][0],stations[i][1],stations[i][2])
		var c := Vector3(stations[i+1][0],stations[i+1][1],stations[i+1][2])
		var pos := (a+c)*.5
		var f := (c-a).normalized()
		var side := f.cross(Vector3.UP).normalized()
		var axes := Basis(f,side.cross(f),side)
		var length := a.distance_to(c)+.33
		var deck=city.target("deck",pos-axes.y*4.6,Vector3(length,9.2,21.5))
		deck.basis=axes
		deck.cost=550
		var g: Draw.Piece=deck.part
		b.put(g,"road",pos-axes.y*.52,Vector3(length,1.04,21.5),Color("#bebfbe"),axes)
		b.put(g,"solid",pos-axes.y*8.53,Vector3(length,1.34,21.5),STEEL,axes)
		var d := (i-center)*25
		for s: int in [-1,1]:
			var r := side*10.53*s
			for h in [-8.,-.9,.46]:
				b.put(g,"solid",pos+r+axes.y*h,Vector3(length,.86,.65),WHITE,axes)
			b.put(g,"lit",pos+r+side*.43*s-axes.y*.64,Vector3(length,.38,.22),BLUE,axes)
			b.put(g,"paint",pos+side*9.54*s+axes.y*.055,Vector3(length,.05,.22),Color("#ffaf37"),axes)
			for j in 3:
				var l := a.lerp(c,j/3.)+r-Vector3.UP*.9
				var t := a.lerp(c,(j+1)/3.)+r-Vector3.UP*.9
				var m := (l+t)*.5-Vector3.UP*7.
				b.beam(g,l,m,.52,WHITE)
				b.beam(g,m,t,.52,WHITE)
				if d>=-450 and d<450:
					var s0 := d+j*(25./3.)
					l.y=cable(s0)
					t.y=cable(s0+25./3.)
					b.beam(g,l,t,.96,WHITE)
					b.beam(g,l,Vector3(l.x,pos.y,l.z),.26,WHITE)
					b.box(g,l.x,l.y+.44,l.z,.74,.78,.74,BLUE,"lit")
			if i%2==0:
				var post := pos+r
				var top := post+Vector3.UP*8.
				b.beam(g,post,top,.19,WHITE)
				b.beam(g,top,top-side*2.3*s,.19,WHITE)
				b.put(g,"lit",top-side*2.1*s,Vector3(.52,.23,1.52),Color("#ffe3b0"),axes)
		for lane in [-5.,0.,5.]:
			for j in 2:
				b.put(g,"paint",pos+side*lane+axes.y*.043+f*(j*12.5-6.25),Vector3(5.,.036,.17),WHITE,axes)
		if abs(d)==250:
			var base=city.target("foundation",Vector3(a.x,1.,a.z),Vector3(27,8,48))
			base.parent_pier=d
			base.rotation.y=atan2(-f.z,f.x)
			b.put(base.part,"cement",base.position,base.size,WHITE,base.basis)
			var arch=city.target("arch",Vector3(a.x,100,a.z),Vector3(7,8,27))
			arch.parent_pier=d
			arch.rotation.y=base.rotation.y
			b.put(arch.part,"solid",arch.position,arch.size,WHITE,arch.basis)
			b.put(arch.part,"lit",arch.position+Vector3.UP*3.8,Vector3(7.25,.55,28),BLUE,arch.basis)
			for s: int in [-1,1]:
				var foot := Vector3(a.x,4,a.z)+side*13.9*s
				var peak := Vector3(a.x,109,a.z)+side*11.7*s
				var leg=city.target("tower",(peak+foot)*.5,Vector3(7,105,5.9))
				leg.parent_pier=d
				leg.rotation.y=base.rotation.y
				leg.cost=1650
				b.beam(leg.part,foot,peak,6.51,WHITE)
				b.beam(leg.part,foot+side*3.26*s,peak+side*3.26*s,.96,BLUE,"lit")
				b.put(leg.part,"solid",peak,Vector3(7.8,1.38,7.9),WHITE,leg.basis)
				b.put(leg.part,"lit",peak+Vector3.UP,Vector3.ONE,Color.RED)
				b.beam(arch.part,peak-Vector3.UP*20,arch.position,3.9,WHITE)
			b.put(base.part,"solid",base.position+Vector3.UP*26.,Vector3(7,4,29),WHITE,base.basis)
		if abs(d)>=450 and (i%3==0 or abs(d)==450) and a.y>10.:
			var h := a.y-6.5
			var pier=city.target("pier",Vector3(a.x,h*.5-2.,a.z),Vector3(6,h,15))
			pier.rotation.y=atan2(-f.z,f.x)
			b.put(pier.part,"cement",pier.position,pier.size,WHITE,pier.basis)
			b.put(pier.part,"cement",Vector3(a.x,-.15,a.z),Vector3(12,4,24),WHITE,pier.basis)
			b.put(pier.part,"solid",Vector3(a.x,a.y-9.3,a.z),Vector3(7,2.51,21),WHITE,pier.basis)
