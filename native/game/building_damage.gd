extends RefCounted

# Structural wear is stored separately from the bounded set of rendering
# samples. These values are gameplay units, independent of character HP.
const Target = preload("res://game/target.gd")
const MARK_LIMIT := 12
const WIDTH := 256

class Site:
	var first := 0
	var wear := 0.
	var marks: Array[Vector4]=[]
	var cursor := 0
	var rewarded := 0

class Impact:
	var at := Vector3.ZERO
	var normal := Vector3.UP
	var glass := false
	var scale := 1.
	var score := 0
	var cut := -1.
	var fresh := false

var sites: Dictionary[int,Site]={}
var marks := Image.create(WIDTH,16,false,Image.FORMAT_RGBAF)
var texture := ImageTexture.create_from_image(marks)
var dirty := false

func clear() -> void:
	sites.clear()
	# The index is cleared in Blocks.restore. Unreferenced texels are inert.
	dirty=false

func flush() -> void:
	if not dirty:return
	if texture.get_height()!=marks.get_height():texture.set_image(marks)
	else:texture.update(marks)
	dirty=false

func _store(o: Target, site: Site) -> void:
	if site.first+MARK_LIMIT>marks.get_width()*marks.get_height():
		var grown := Image.create(WIDTH,marks.get_height()*2,false,Image.FORMAT_RGBAF)
		grown.blit_rect(marks,Rect2i(Vector2i.ZERO,marks.get_size()),Vector2i.ZERO)
		marks=grown
	for i in site.marks.size():
		var m := site.marks[i]
		var address := site.first+i
		marks.set_pixel(address%WIDTH,address>>8,Color(m.x,m.y,m.z,m.w))
	var id := o.map_id
	var cuts: Image=o.blocks.cuts
	var entry := cuts.get_pixel(id%256,id>>8)
	entry.b=site.first
	entry.a=site.marks.size()
	cuts.set_pixel(id%256,id>>8,entry)
	o.blocks.dirty=true
	dirty=true

# A GIS height can include a raised rooftop service room. The glazing
# occupies the lower shell, starting at the bottom of the foundation.
func facade_height(o: Target) -> float:
	if o.full<=9.:return o.full
	var area := 0.
	for i in o.footprint.size():area+=o.footprint[i].cross(o.footprint[i-1])
	return o.full-minf(2.35,o.full*.065) if absf(area)>204. else o.full

# Project splash onto the nearest real wall or roof of the polygon. The
# room coordinates follow the facade UVs used by tools/map/buildings.py.
func surface(o: Target, point: Vector3) -> Impact:
	var hit := Impact.new()
	var local := point-o.start
	var xy := Vector2(local.x,local.z)
	var roof := o.base_y+o.size.y
	var best := INF
	var wall := Vector2.ZERO
	var along := 0.
	for i in o.footprint.size():
		var a := o.footprint[i]
		var b := o.footprint[(i+1)%o.footprint.size()]
		var at := Geometry2D.get_closest_point_to_segment(xy,a,b)
		var d := at.distance_squared_to(xy)
		if d>=best:continue
		best=d
		wall=at
		var edge := b-a
		hit.normal=Vector3(edge.y,0.,-edge.x).normalized()
		var length := maxf(.001,edge.length())
		var bays := maxf(1.,roundf(length/(2.78 if o.skin<1. else 1.87)))
		if o.skin<2. and length<1.24:bays=length*.5
		along=bays*a.distance_to(at)/length
	if point.y>=roof-.015 and (best<.0001 or Geometry2D.is_point_in_polygon(xy,o.footprint)):
		hit.at=Vector3(point.x,roof,point.z)
		hit.normal=Vector3.UP
	else:
		hit.at=Vector3(wall.x+o.start.x,clampf(point.y,o.base_y,roof),wall.y+o.start.z)
		var span := minf(facade_height(o),o.size.y)+o.foundation_depth
		var v := fposmod((hit.at.y-o.base_y+o.foundation_depth)*o.level_count*o.size.y/(span*o.full),1.)
		var trim := .165 if o.skin<1. else (.081 if o.skin<2. else .113)
		var bar := .328 if o.skin<1. else (.247 if o.skin<2. else .737)
		var offset := absf(fposmod(along,1.)-.5)
		hit.glass=o.skin<3. and minf(v,1.-v)>trim and absf(v-bar)>.018 and offset>.02 and offset<.445
		if o.part and hit.at.y-o.base_y<3.:hit.glass=true
	return hit

func _mark(site: Site, p: Vector3, radius: float, beam: bool) -> bool:
	for i in site.marks.size():
		var m := site.marks[i]
		var d := Vector3(m.x,m.y,m.z).distance_to(p)
		if d>clampf(absf(m.w)*.32,.48,1.65):continue
		# A pressure wave cannot repair a burnt wall. A sustained beam
		# enlarges one local scar, never the structural damage counter.
		if radius<0. and m.w>0.:return false
		if beam and m.w>0.:radius=maxf(radius,minf(1.18 if radius<1.3 else 2.15,m.w+.24))
		if signf(m.w)==signf(radius) and absf(m.w)>=absf(radius)-.01:return false
		site.marks[i]=Vector4(p.x,p.y,p.z,radius)
		return true
	var mark := Vector4(p.x,p.y,p.z,radius)
	if site.marks.size()<MARK_LIMIT:site.marks.append(mark)
	else:
		site.marks[site.cursor]=mark
		site.cursor=(site.cursor+1)%MARK_LIMIT
	return true

func strike(o: Target, hit: Impact, attack: int, falloff: float) -> void:
	var id := o.map_id
	if not sites.has(id):
		var next := Site.new()
		next.first=sites.size()*MARK_LIMIT
		sites[id]=next
	var site := sites[id]
	hit.scale=falloff
	var radius: float=[3.7+2.8*site.wear,1.46,12.8,-4.4][attack]
	if attack==1 and not hit.glass:radius=.96
	if attack!=1:radius*=sqrt(falloff)
	hit.fresh=_mark(site,hit.at,radius,attack==1)
	if hit.fresh and site.rewarded<MARK_LIMIT:
		hit.score=3 if attack==1 else 5
		site.rewarded+=1
	# Larger and taller buildings withstand more hits. Only shells and
	# meteors stress the structure. Near misses lose energy quadratically.
	if attack==0 or attack==2:
		var capacity := clampf(78.+sqrt(o.size.x*o.size.z)*1.31+o.full*.43,92.,210.)
		var energy := (32. if attack==0 else 252.)*falloff*falloff
		if energy>=2.:
			site.wear+=energy/capacity
			hit.score+=roundi(energy*.21)
		if site.wear>=1.:
			# Never lop off everything above a low strike. A failure
			# consumes one or two floors, or a larger band for a meteor.
			var floor_h := o.full/o.level_count
			var left := maxi(1,roundi(o.size.y/floor_h))
			var lost := 1 if left<6 else 2
			if attack==2:lost=ceili((6.+.21*left)*falloff)
			hit.cut=maxi(0,left-lost)*floor_h
			site.wear=0.
			for i in range(site.marks.size()-1,-1,-1):
				if site.marks[i].y>=o.base_y+hit.cut-.02:site.marks.remove_at(i)
			if hit.cut>0.:
				var edge := hit.at
				edge.y=o.base_y+hit.cut-.48
				_mark(site,edge,7.8 if attack==2 else 3.7,false)
	if hit.fresh or hit.cut>=0.:_store(o,site)

func status(o: Target) -> String:
	var site := sites.get(o.map_id) as Site
	if not site:return "정상"
	if site.wear>.65:return "심한 균열"
	if site.wear>0.:return "구조 손상"
	if o.size.y<o.full-.01:return "부분 붕괴"
	return "표면 손상"
