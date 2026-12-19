extends SceneTree

# Exercise the same impact calculation for every playable GIS footprint.
# Reuse a bare target so this check needs no render meshes or physics world.
const Blocks = preload("res://game/blocks.gd")
const Target = preload("res://game/target.gd")
const Damage = preload("res://game/building_damage.gd")

func _initialize() -> void:
	var blocks := Blocks.new()
	blocks.add_child(blocks.fittings)
	blocks.cut_texture=ImageTexture.create_from_image(blocks.cuts)
	var o := Target.new()
	o.blocks=blocks
	var packed := FileAccess.get_file_as_bytes("res://map/footprints.bin")
	var data := packed.slice(4).decompress(packed.decode_u32(0),FileAccess.COMPRESSION_DEFLATE)
	var cursor := 0
	var failed := 0
	var low_rise := 0
	var partial := 0
	var counts := PackedInt32Array()
	counts.resize(8)
	while cursor<data.size():
		var center := Vector2(data.decode_float(cursor),data.decode_float(cursor+4))
		o.map_id+=1
		o.base_y=data.decode_float(cursor+8)
		o.full=data.decode_float(cursor+12)
		var n := data.decode_u32(cursor+20)
		o.level_count=data.decode_u32(cursor+24)
		cursor+=36
		var bound := Vector2.ZERO
		for i in n:
			var v := Vector2(data.decode_float(cursor),data.decode_float(cursor+4))
			bound=bound.max((v-center).abs())
			cursor+=8
		o.size=Vector3(2.*bound.x,o.full,2.*bound.y)
		var hit := Damage.Impact.new()
		hit.at=Vector3(center.x,o.base_y+1.,center.y)
		hit.glass=true
		blocks.damage.strike(o,hit,1,1.)
		blocks.damage.strike(o,hit,3,1.)
		var site := blocks.damage.sites[o.map_id]
		var ok := site.wear==0. and hit.cut<0. and site.marks.size()==1
		var shots := 0
		while hit.cut<0. and shots<7:
			blocks.damage.strike(o,hit,0,1.)
			shots+=1
		counts[shots]+=1
		var lost := roundi((o.full-hit.cut)*o.level_count/o.full)
		ok=ok and shots>=3 and hit.cut>=0. and lost in [1,2] and site.wear==0.
		# Use the intact height again, independently of the shell result.
		hit.cut=-1.
		blocks.damage.strike(o,hit,2,1.)
		ok=ok and hit.cut>=0. and hit.cut<o.full and (o.level_count<=8 or hit.cut>.01)
		if hit.cut<.01:low_rise+=1
		else:partial+=1
		if not ok:
			if failed<3:push_error("Damage balance failed at map ID "+str(o.map_id))
			failed+=1
	blocks.flush()
	print("Buildings=",o.map_id," failed=",failed," shots until first collapse [3..7]=",counts.slice(3))
	print("Direct meteor full=",low_rise," partial=",partial," impact texture rows=",blocks.damage.texture.get_height())

	var complete := o.map_id>18000 and blocks.damage.sites.size()==o.map_id
	blocks.restore()
	complete=complete and blocks.damage.sites.is_empty()
	o.free()
	blocks.free()
	quit(0 if complete and failed==0 else 1)
