extends Node

# Opt-in integration replay for both the editor and the exported Windows build.
# Does not capture input, load settings or overwrite the player's record.
var failed := 0
var checks := 0
var headed := false
var out := ""

func expect(condition: bool, what: String) -> void:
	checks+=1
	if not condition:
		failed+=1
		push_error("FAIL  "+what)
	else: print("PASS  ",what)

func frames(n: int) -> void:
	for i in n: await get_tree().physics_frame

func key(app, code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	app.handle_event(event)

func click(app, point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position=point*app.ui.ratio+app.ui.offset
	event.button_index=button
	event.pressed=true
	app.handle_event(event)
	event.pressed=false
	app.handle_event(event)

func menu(app, id: String) -> void:
	if not headed:
		app.action(id)
		return
	await RenderingServer.frame_post_draw
	if not app.ui.zones.has(id):
		expect(false,"missing UI button "+id)
		app.action(id)
		return
	click(app,app.ui.zones[id].get_center())

func capture(label: String) -> void:
	if not headed: return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(out.path_join(label+".png"))
	if err!=OK: push_warning("Could not save preview "+label)
	print("Frame ",label,"  ",img.get_size(),"  fps=",Engine.get_frames_per_second())

func check_graphics(app) -> void:
	var s=app.sim
	var city=s.city
	var details=city.blocks.fittings
	expect(details.totals[0]>100000 and details.totals[1]>50000 and details.totals[2]>1000,"architecture batches loaded")
	expect(details.material.get_shader_parameter("cuts")==city.blocks.cut_texture,"shared damage mask for architectural details")
	key(app,KEY_F8)
	expect(app.ui.hide_hud,"hide HUD")
	key(app,KEY_F8)
	expect(not app.ui.hide_hud,"restore HUD")
	app.action("quality-")
	await frames(2)
	expect(not details.groups[0].visible and not details.groups[1].visible and details.groups[2].visible and not s.reflection.active and not s.coast.sun.shadow_enabled,"low graphics culls fine detail and reflection")
	app.action("quality-")
	await frames(4)
	expect(details.groups[0].visible and details.groups[0].get_child(0).visibility_range_end>200. and s.coast.sun.shadow_enabled,"high graphics geometry and shadows")
	if headed:
		expect(s.reflection.active and s.reflection.size.x==640,"high quality reflection target")
		if RenderingServer.get_current_rendering_method()=="forward_plus":
			expect(get_viewport().use_taa and s.coast.env.ssao_enabled,"temporal AA and ambient occlusion")
	app.action("quality-")
	await frames(3)
	expect(app.settings.quality==1 and not get_viewport().use_taa and is_equal_approx(get_viewport().scaling_3d_scale,1.),"native resolution in standard quality")
	expect(city.b.lists.sedan.mm.instance_count>200 and city.b.lists.bus.mm.instance_count>0,"instanced sedans and buses")
	var corner=city.houses.filter(func(o):return o.part!=null and o.full>=10. and o.get_child_count()>2)[0]
	var label: Label3D=corner.get_child(1)
	var center := label.global_position
	corner.trim(6.)
	expect(center.is_equal_approx(label.global_position) and label.visible,"sign stays in place under a partial collapse")
	corner.trim(3.)
	expect(not label.visible,"short remnant hides the storefront")
	corner.trim(0.)
	city.blocks.flush()
	var id: int=corner.map_id
	expect(city.blocks.cuts.get_pixel(id%256,id>>8).g<0. and not corner.live,"demolition removes the shell and fittings")
	city.blocks.restore()
	expect(label.visible and label.global_position.distance_to(center)<.0001 and city.blocks.cuts.get_pixel(id%256,id>>8).g==0.,"restore sign location and clear damage")
	var here := Vector3(-1758,2,503)
	city.illumination.update_at(here,2,1)
	var lamps: Array=city.illumination.active
	expect(lamps.size()>0 and lamps.size()<=12,"night lighting budget on the promenade")
	var fixture=lamps[0][0]
	fixture.live=false
	city.illumination.update_at(here,2,1)
	expect(not lamps.any(func(e):return e[0]==fixture),"destroyed fixture stops emitting light")
	fixture.live=true
	city.illumination.update_at(here,0,1)
	expect(lamps.is_empty(),"daylight disables street lamps")
	s.reflection.changed=true

# Short, fixed-camera graphics replay. Give temporal AA and sky reflections
# several frames to converge after each camera cut or time-of-day change.
func gallery(app) -> void:
	var s=app.sim
	key(app,KEY_F8)
	expect(app.ui.hide_hud,"hide HUD for photography")
	app.settings.quality=2
	s.apply_settings()
	for shot in [
		["coast",Vector3(-1680,84,419),-.92,-.115,1],
		["terrace",Vector3(-1680,84,419),-.03,-.43,1],
		["street",Vector3(-1765.97,0.,532.36),-.34,.017,0],
		["shops",Vector3(-1758,0.,503),.18,.16,0],
		["lane",Vector3(-1701,0.,377),-.22,.093,0],
		["lamps",Vector3(-1758,0.,503),.18,.08,2],
		["marina",Vector3(460,74,160),-.53,.084,0],
		["skyline",Vector3(460,74,160),-.50,.097,2],
		["beach",Vector3(-1680,0.,419),-.92,-.055,0]
	]:
		s.body.position=shot[1]
		s.yaw=shot[2]
		s.pitch=shot[3]
		app.settings.hour=shot[4]
		s.coast.set_hour(shot[4])
		s.reflection.changed=true
		await frames(14)
		await capture("high-"+shot[0])
	key(app,KEY_F8)
	get_tree().quit(0 if failed==0 else 1)

func _meet(app, id: int) -> bool:
	var s=app.sim
	var pos: Vector3=s.pedestrians.stations[id].center
	s.flying=false
	s.body.position=pos+Vector3(-1.,.038,2.)
	s.body.velocity=Vector3.ZERO
	_face(s,pos+Vector3.UP*1.47)
	await frames(6)
	key(app,KEY_G)
	await frames(3)
	var valid: bool=s.talk.active and s.talk.client==id
	if not valid:
		print("Quest meeting ",id," at ",s.body.position," sight ",s.cast(s.camera.eye,pos+Vector3.UP*1.47,3)," nearby ",s.talk.nearby)
	expect(valid,"meet "+s.skills.CLIENTS[id]+" on the beach")
	return valid

func _report(app, id: int) -> void:
	var s=app.sim
	var k=s.skills
	expect(k.ready(id) and not k.has(id),"objectives completed without early payout for "+k.NAMES[id])
	if not await _meet(app,id):return
	expect(s.talk.topic==s.talk.Topic.REWARD,"return offers "+k.NAMES[id])
	if id==1:
		await capture("quest-report")
		key(app,KEY_2)
		expect(k.ready(id) and not k.has(id),"postponed reward stays available")
		await frames(3)
		key(app,KEY_G)
	key(app,KEY_1)
	await frames(3)
	expect(k.has(id) and not s.talk.active and not k.claim(s,id),"one skill per hand-in, no repeat claim")
	if id==1:await capture("quest-earned")

func _round_trip(k) -> bool:
	var saved := ConfigFile.new()
	saved.set_value("play","quests",k.profile.quests)
	var read := ConfigFile.new()
	if read.parse(saved.encode_to_text())!=OK:return false
	var fresh=preload("res://game/skills.gd").new()
	fresh.setup({"quests":read.get_value("play","quests")})
	return fresh.profile.quests==k.profile.quests and fresh.count()==k.count()

func check_skills(app) -> void:
	var s=app.sim
	var k=s.skills
	var b=s.body
	var q=s.objectives
	var initial: Vector3=b.position
	var legacy=preload("res://game/skills.gd").new()
	legacy.setup({"best":500})
	expect(legacy.count()==0 and legacy.profile.best==500 and legacy.has(k.FIST),"pre-upgrade settings preserve the score and start with fists")
	legacy.setup({"walked":150.,"flown":88.,"contacts":PackedStringArray(["r"])})
	expect(legacy.count()==2 and legacy.has(1) and legacy.has(3) and legacy.current()==0,"1.12 only earned skills migrate")
	legacy.setup({"walked":150.,"flown":1000.,"contacts":PackedStringArray(["r","s","t"])})
	expect(legacy.count()==4 and legacy.current()==-1,"all 1.12 powers retained")
	legacy.clear()
	legacy.setup(legacy.profile)
	expect(legacy.count()==0,"old counters cannot unlock skills after reset")
	expect(k.count()==0 and s.power==k.FIST and not s.flying and b.is_on_floor(),"new arrival on the beach with only fists")
	await capture("quest-arrival")
	key(app,KEY_K)
	await frames(3)
	expect(app.ui.screen=="skills" and get_tree().paused,"quest journal pauses play")
	await capture("quest-book")
	key(app,KEY_K)
	for code in [KEY_1,KEY_2,KEY_3,KEY_E]:key(app,code)
	click(app,Vector2.ZERO,MOUSE_BUTTON_WHEEL_UP)
	click(app,Vector2.ZERO,MOUSE_BUTTON_WHEEL_DOWN)
	click(app,Vector2.ZERO,MOUSE_BUTTON_RIGHT)
	await frames(2)
	expect(s.power==k.FIST and s.shots.is_empty() and s.cooldown[3]==0. and s.dispatch.hp==100,"hotkeys, wheel and right click respect locked powers")
	var guide=s.talk.nearby
	expect(is_instance_valid(guide) and guide.route.client==1,"first speaker is the photographer")
	if not is_instance_valid(guide):return
	var guide_pos: Vector3=guide.position
	key(app,KEY_G)
	await frames(14)
	expect(s.talk.active and guide.talking and guide.position==guide_pos and guide.activity()=="대화 중","G starts a face-to-face conversation and stops the speaker")
	await capture("quest-talk")
	key(app,KEY_Z)
	click(app,Vector2.ZERO)
	s.test_dir=Vector3.FORWARD
	await frames(12)
	s.test_dir=Vector3.ZERO
	expect(s.talk.topic==s.talk.Topic.OFFER and guide.hp==100 and b.position.distance_to(initial)<.08 and s.cooldown[k.FIST]==0.,"dialogue blocks movement and attack")
	key(app,KEY_ESCAPE)
	expect(not s.talk.active and not guide.talking and not k.working(1) and app.ui.screen=="game","cancelled conversations give no credit")
	await frames(2)
	key(app,KEY_G)
	key(app,KEY_2)
	expect(not k.working(1) and not k.mark(s,1,0) and not k.accept(s,3),"declining, pre-collection and out-of-order acceptance cannot advance quests")
	await frames(2)
	key(app,KEY_G)
	key(app,KEY_1)
	await frames(3)
	expect(k.working(1) and k.count()==0 and q.solids.size()==2,"accepting spawns two films and gives no skill")
	if await _meet(app,3):
		expect(s.talk.topic==s.talk.Topic.CHAT,"other client cannot hand out a reward")
		key(app,KEY_2)
		key(app,KEY_G)
	expect(not s.talk.active and k.count()==0 and k.progress(1)==0,"a normal conversation leaves quest state alone")
	for i in 2:
		var at: Vector3=q.film_position(i)
		b.position=at+Vector3(-1.,.04,1.5)
		b.velocity=Vector3.ZERO
		_face(s,at+Vector3.UP*.25)
		await frames(5)
		expect(q.collecting and q.step==i,"film pickup in reach "+str(i))
		if i==0:await capture("quest-film")
		key(app,KEY_G)
		await frames(3)
		expect(k.progress(1)==i+1 and not k.mark(s,1,i),"film counted once "+str(i))
		if i==0:
			expect(_round_trip(k),"partial quest and pickup ID survive serialization")
			s.reset()
			await frames(5)
			expect(k.working(1) and q.solids.size()==1 and q.step==1,"rebuilding restores only uncollected items")
	expect(_round_trip(k) and not k.claim(s,3),"ready quest persists and rejects wrong claim")
	if await _meet(app,1):
		var contact=s.talk.partner
		s.pedestrians.react(contact.impact_center(),.35,2)
		await frames(3)
		expect(q.lost and not s.talk.active and k.ready(1),"loss of a quest giver interrupts hand-in without taking away progress")
		b.position=Vector3(-1173.,60.,700.)
		s.flying=true
		await frames(3)
		expect(s.pedestrians.resident(1)==null and q.lost,"distant markers retain the giver's unavailable status")
		app.action("quality-")
		key(app,KEY_V)
		s.reset()
		await frames(10)
		expect(not q.lost and k.ready(1) and s.talk.nearby==s.pedestrians.resident(1),"recover contact at low quality in third person by restoring the city")
		key(app,KEY_V)
		app.action("quality+")
	await _report(app,1)
	if not k.has(1):return
	click(app,Vector2.ZERO,MOUSE_BUTTON_WHEEL_DOWN)
	expect(s.power==1,"wheel skips locked shell")
	key(app,KEY_Q)
	guide=s.pedestrians.resident(1)
	key(app,KEY_Z)
	await frames(11)
	expect(s.power==k.FIST and s.gloves.visible and guide.hp==100,"fist swing misses beyond reach")
	await frames(18)
	key(app,KEY_V)
	var dir: Vector3=(b.position-guide.position).slide(Vector3.UP).normalized()
	b.position=guide.position+dir*1.33
	_face(s,guide.impact_center()+Vector3.UP*.41)
	await frames(3)
	key(app,KEY_Z)
	await frames(5)
	expect(guide.hp==100,"punch waits for extension")
	await frames(5)
	expect(guide.hp==90 and s.pedestrians.just_hurt.size()==1 and not s.gloves.visible and s.pilot.visible,"third-person punch affects a single nearby walker")
	await frames(12)
	expect(guide.hp==90 and s.dispatch.hp==100 and not s.talk.can_talk(guide),"punch does not repeat or hurt the player and fleeing people cannot talk")
	key(app,KEY_V)
	s.reset()
	await frames(5)
	expect(k.has(1) and k.current()==3 and s.talk.nearby==s.pedestrians.resident(3),"city rebuild keeps progress and starts at the next giver")
	key(app,KEY_G)
	key(app,KEY_1)
	await frames(3)
	expect(k.working(3) and q.solids.size()==3,"technician commissions three sea lights")
	key(app,KEY_2)
	s.flying=true
	b.position=Vector3(-1643.,9.,370.)
	b.velocity=Vector3.ZERO
	_face(s,q.LIGHTS[0])
	await frames(5)
	key(app,KEY_Z)
	await frames(10)
	expect(k.marked(3,0) and not k.has(3),"lens turns on with the beam")
	key(app,KEY_Z)
	await frames(10)
	expect(k.progress(3)==1,"same lens gives credit once")
	for i in [2,1]:
		_face(s,q.LIGHTS[i])
		await frames(5)
		if i==1:await capture("quest-lights")
		expect(s.hit.get("step")==i and s.hit.get("job")==3,"aim at lamp "+str(i))
		key(app,KEY_Z)
		await frames(11)
	await _report(app,3)
	if not k.has(3):return
	if not await _meet(app,0):return
	key(app,KEY_1)
	await frames(3)
	expect(k.working(0) and not k.mark(s,0,2),"gates require sequential crossings")
	s.flying=true
	s.travel_pending=Vector2(q.GATES[0].x,q.GATES[0].z)
	await frames(4)
	expect(k.progress(0)==0,"fast travel cannot pass a gate")
	var n: Vector3=q.normal(0)
	q.flight(s,q.GATES[0]-n+Vector3.UP*17.,q.GATES[0]+n+Vector3.UP*17.)
	expect(k.progress(0)==0,"passing outside a ring is not a crossing")
	for i in 4:
		n=q.normal(i)
		b.velocity=Vector3.ZERO
		b.position=q.GATES[i]-n*(40. if i==0 else 5.)-Vector3.UP
		_face(s,q.GATES[i])
		await frames(3)
		if i==0:await capture("quest-rings")
		s.test_dir=n
		s.test_boost=true
		await frames(28 if i==0 else 11)
		s.test_dir=Vector3.ZERO
		s.test_boost=false
		b.velocity=Vector3.ZERO
		expect(k.progress(0)==i+1,"boost flight crosses ring "+str(i+1))
	await _report(app,0)
	if not k.has(0):return
	if not await _meet(app,2):return
	key(app,KEY_1)
	await frames(3)
	expect(k.working(2) and not k.mark(s,2,1),"final mission requires breaking the shell first")
	s.flying=true
	b.position=q.STAR+Vector3(-71,2,19)
	b.velocity=Vector3.ZERO
	_face(s,q.STAR)
	key(app,KEY_1)
	await frames(4)
	key(app,KEY_Z)
	await frames(25)
	expect(k.progress(2)==0 and s.hit.get("job")==2,"meteor resists shells before dark")
	key(app,KEY_T)
	await frames(7)
	await capture("quest-meteor")
	key(app,KEY_Z)
	await frames(1)
	expect(k.progress(2)==0,"shell must arrive to break the meteor")
	await frames(8)
	expect(k.progress(2)==1 and _round_trip(k),"night shell reveals the core and the stage persists")
	q.wave(s,b.position)
	expect(k.progress(2)==1,"distant wave cannot stabilize the core")
	b.position=q.STAR+Vector3(-9.,0,0)
	_face(s,q.STAR)
	await frames(4)
	await capture("quest-core")
	key(app,KEY_E)
	await frames(3)
	expect(s.dispatch.hp==95,"stabilizing the core uses the real shockwave with recoil")
	await _report(app,2)
	expect(k.count()==4 and k.current()==-1 and _round_trip(k),"all four claimed powers survive serialization")
	key(app,KEY_K)
	await frames(2)
	await capture("quest-complete")
	await menu(app,"forget")
	await menu(app,"cancel")
	expect(k.count()==4 and app.ui.screen=="skills","cancel reset preserves all rewards")
	await menu(app,"forget")
	await menu(app,"clear_skills")
	key(app,KEY_K)
	await frames(3)
	expect(k.count()==0 and s.power==k.FIST and not k.working(1) and s.dispatch.hp==95,"clearing quests restores fists and keeps the city")
	app.settings.hour=1
	s.apply_settings()

func check_buildings(app) -> void:
	var s=app.sim
	var blocks=s.city.blocks
	var damage=blocks.damage
	var tower=s.city.houses.filter(func(o):return o.map_id==14601)[0]
	var edge: Vector2=tower.footprint[0]-tower.footprint[-1]
	var at: Vector2=tower.footprint[-1]+edge*.487
	var story: float=(damage.facade_height(tower)+tower.foundation_depth)/tower.level_count
	var window := Vector3(tower.start.x+at.x,tower.base_y-tower.foundation_depth+story*11.55,tower.start.z+at.y)
	var normal := Vector3(edge.y,0,-edge.x).normalized()
	var side := Vector3.UP.cross(normal)
	var concrete := window+side*2.53-Vector3.UP*story*.55
	s.reset()
	app.settings.hour=0
	app.settings.third_person=false
	s.apply_settings()
	s.hint_to=0.
	s.body.position=window+normal*4.16-Vector3.UP*1.78
	_face(s,window)
	app.ui.hide_hud=true
	await frames(6)
	var original=tower.hull.shape
	expect(s.hit.target==tower and damage.surface(tower,window).glass and not damage.surface(tower,concrete).glass,"resolve glazing and concrete on the same GIS facade")
	expect(s.city.b.shop_mat.get_shader_parameter("impact_marks")==damage.texture and blocks.fittings.material.get_shader_parameter("impact_marks")==damage.texture,"storefronts and projecting trim share local impact data")
	await capture("wall-intact")
	key(app,KEY_2)
	key(app,KEY_Z)
	await frames(4)
	expect(tower.hull.shape==original and tower.size.y==tower.full and s.destroyed==0 and s.percent==0. and blocks.changed.is_empty(),"one beam leaves all floors and collisions intact")
	expect(damage.sites.size()==1 and s.fx.chips.multimesh.visible_instance_count>0 and s.fx.wrecks.is_empty(),"beam hits one building and sheds lightweight shards")
	await capture("wall-strike")
	await frames(36)
	await capture("wall-glass")
	s.detonate(concrete,3.,tower,1)
	s.body.position+=side*1.32
	await frames(4)
	var id: int=tower.map_id
	expect(blocks.cuts.get_pixel(id%256,id>>8).a==2. and damage.sites[id].wear==0.,"two spatially separate surface marks without structural wear")
	await frames(45)
	await capture("wall-surface")
	app.ui.hide_hud=false
	s.info=true
	_face(s,concrete)
	await frames(3)
	await capture("wall-info")
	s.info=false
	app.ui.hide_hud=true
	for i in 24:s.detonate(concrete,3.,tower,1)
	var score: int=s.score
	s.detonate(concrete,3.,tower,1)
	expect(damage.sites[id].marks.size()==2 and s.score==score and tower.size.y==tower.full and s.destroyed==0,"a held beam cannot cut, farm points or stack unbounded decals")
	s.detonate(window,.1,tower,3)
	expect(damage.sites[id].wear==0. and tower.hull.shape==original,"pressure wave cannot collapse the facade")
	s.body.position=window+normal*10.-Vector3.UP*1.78
	_face(s,window)
	s.detonate(window,.1,tower,0)
	expect(damage.sites[id].wear>0. and tower.size.y==tower.full,"direct shell cracks concrete")
	await frames(115)
	await capture("wall-shell")
	var wear: float=damage.sites[id].wear
	s.detonate(window+normal*8.,16.,null,0)
	var extra: float=damage.sites[id].wear-wear
	expect(extra>0. and extra<wear*.35,"a half-radius splash does less structural damage than a direct shell")
	var initial_radius: float=damage.sites[id].marks[0].w
	s.detonate(window,.1,tower,0)
	expect(damage.sites[id].marks[0].w>initial_radius and damage.sites[id].wear>wear+extra,"repeated shells progressively enlarge the damaged area")
	for i in 24:s.detonate(window+Vector3.UP*(i-12)*1.64,.1,tower,1)
	expect(damage.sites[id].marks.size()==damage.MARK_LIMIT and damage.sites[id].wear>wear+extra and tower.hull.shape==original,"many cosmetic impacts keep bounded storage and preserve structural wear")
	s.reset()
	expect(damage.sites.is_empty() and blocks.cuts.get_pixel(id%256,id>>8)==Color(0.,0.,0.,0.) and s.fx.chips.pieces.is_empty(),"reset clears superficial damage and fragments without rebuilding an untouched hull")
	s.body.position=window+normal*67.-Vector3.UP*1.78
	_face(s,tower.start)
	s.hint_to=0.
	await frames(4)
	await capture("wall-wide")
	s.detonate(window,57.,tower,2)
	await frames(5)
	var roof: float=tower.base_y+tower.size.y
	var above: Vector3=tower.start
	above.y=tower.full+tower.base_y+2.
	var top=s.cast(above,above-Vector3.UP*tower.full,1)
	expect(tower.live and tower.size.y<tower.full*.7 and tower.size.y>0. and s.percent>0.,"meteor inflicts major but bounded damage on a high-rise")
	expect(top.target==tower and absf(top.point.y-roof)<.1 and tower.hull.shape!=original,"collision roof agrees with the surviving floors")
	await frames(155)
	await capture("wall-meteor")
	expect(s.fx.wrecks.all(func(item):return item[0].get_child(0).shape.size.y<tower.full*.45),"collapse leaves small debris instead of detached upper floors")
	s.reset()
	app.ui.hide_hud=false
	expect(tower.live and tower.size.y==tower.full and blocks.changed.is_empty() and damage.sites.is_empty() and s.destroyed==0,"restore collapsed floors and clear structural damage")

func check_flight(app) -> void:
	var s=app.sim
	s.reset()
	# Hit the actual GIS wall straight on and keep pushing after impact.
	var tower=s.city.houses.filter(func(o):return o.geo_id==92826 and o.start.x< -1600)[0]
	var edge: Vector2=tower.footprint[0]-tower.footprint[-1]
	var mid: Vector2=(tower.footprint[0]+tower.footprint[-1])*.5
	var wall := Vector3(tower.start.x+mid.x,21.,tower.start.z+mid.y)
	var outward := Vector3(edge.y,0,-edge.x).normalized()
	var home := wall+outward*24.
	s.yaw=atan2(outward.x,outward.z)
	s.pitch=0.
	var old_score: int=s.score
	var old_h: float=tower.size.y
	var normal_hit := 0
	for boost: bool in [false,true]:
		var hp_before: int=s.dispatch.hp
		s.body.position=home
		s.body.velocity=-outward*(162. if boost else 50.)
		s.test_dir=-outward
		s.test_boost=boost
		await frames(41 if not boost else 20)
		var gap: float=(s.body.position-wall).dot(outward)
		print("Wall contact boost=",boost," gap=",gap," speed=",s.body.velocity.length())
		if boost:
			expect(gap>1. and s.reaction.active() and s.body.velocity.dot(outward)>1.,"rebound away from facade at boost speed")
		else:
			expect(gap>.44 and gap<.6 and s.body.velocity.length()<.3 and not s.reaction.active(),"stop outside facade at flight speed")
		expect(tower.live and tower.size.y==old_h and s.score==old_score and s.city.blocks.changed.is_empty(),"contact does not break buildings or score")
		var lost: int=hp_before-s.dispatch.hp
		expect(lost>0 and lost==s.dispatch.last_hit and s.dispatch.hit_from=="건물 충돌","one impact per continuous wall contact")
		if boost:expect(lost>normal_hit,"boosted head-on flight takes more damage")
		else:normal_hit=lost
		s.test_dir=Vector3.ZERO
		s.test_boost=false
		if not boost:
			key(app,KEY_V)
			await frames(5)
			expect(s.camera.third_person and s.pilot.visible,"third person on approach")
	# Reposition at the same wall for the independent camera-arm trial.
	s.reaction.reset(s)
	s.flying=true
	s.body.position=wall+outward*.49
	s.body.velocity=Vector3.ZERO
	s.yaw+=PI
	await frames(3)
	expect(s.camera.arm<.45 and (s.camera.global_position-wall).dot(outward)>.17 and not s.pilot.visible,"camera retracts against solid wall")
	s.test_dir=outward
	await frames(23)
	s.test_dir=Vector3.ZERO
	s.body.velocity=Vector3.ZERO
	await frames(15)
	expect(s.camera.arm>3. and s.pilot.visible,"back away from wall and extend camera")
	s.yaw-=PI
	await frames(4)
	expect(s.hit.target==tower,"third person crosshair aims at facade")
	key(app,KEY_1)
	key(app,KEY_Z)
	await frames(2)
	expect(s.shots.size()==1 and s.shots[0].start.distance_to(s.body.position)<1.95,"third person shot starts at player")
	await frames(12)
	expect(s.score>old_score and tower.size.y==old_h and s.city.blocks.damage.sites[tower.map_id].wear>0.,"one shell damages the facade without severing the building")
	for i in 7:
		if tower.size.y<old_h:break
		s.detonate(wall,.1,tower,0)
	expect(tower.size.y<old_h and tower.size.y>=old_h*.85,"concentrated shelling breaks a limited number of floors")
	var reduced: float=tower.size.y
	# Independent collision trials on the remaining geometry.
	s.dispatch.reset()
	s.body.position=home-Vector3.UP*17.
	s.body.velocity=-outward*162.
	s.test_boost=true
	s.test_dir=-outward
	await frames(18)
	expect((s.body.position-wall).dot(outward)>.44 and tower.size.y==reduced,"remaining floors are still solid")
	expect(s.dispatch.hp<100,"impact on remaining floors damages player")
	s.dispatch.reset()
	s.reaction.reset(s)
	s.flying=true
	s.test_dir=Vector3.ZERO
	s.test_boost=false
	s.body.position=wall-outward*4.+Vector3.UP*(reduced+10.-wall.y)
	s.body.velocity=Vector3.DOWN*139.
	s.test_dir=Vector3.DOWN
	s.test_boost=true
	await frames(14)
	expect(absf(s.body.position.y-(tower.base_y+reduced))<.1,"high speed vertical contact with damaged roof")
	expect(s.dispatch.hp<100 and s.dispatch.hit_from=="건물 충돌","fast downward flight damages player on the roof")
	s.test_dir=Vector3.ZERO
	s.test_boost=false
	key(app,KEY_V)
	await frames(2)
	expect(not s.camera.third_person and not s.pilot.visible and s.camera.global_position.distance_to(s.camera.eye)<.01,"return to the player eye")
	await _recover(s)
	expect(s.body.is_on_floor() and absf(s.body.position.y-(tower.base_y+reduced))<.15,"stand back up on the damaged rooftop")

func _recover(s) -> void:
	for i in 355:
		if not s.reaction.active() or s.dispatch.hp==0:break
		await frames(1)
	expect(not s.reaction.active() and s.dispatch.hp>0,"automatic recovery completes while alive")

func check_impacts(app) -> void:
	var s=app.sim
	var d=s.dispatch
	var damage=preload("res://game/player_damage.gd")
	var beach := Vector3(-1680.,.02,419.)
	var sea := Vector3(460.,0.,160.)
	app.settings.hour=0
	app.settings.third_person=false
	s.apply_settings()
	s.reset()
	expect(damage.fall_damage(10.)==0 and damage.fall_damage(30.)<damage.fall_damage(60.),"jump is safe and fall damage scales with speed")
	expect(damage.vehicle_damage(8.,false)==0 and damage.vehicle_damage(14.,false)<damage.vehicle_damage(22.,false) and damage.vehicle_damage(18.,false)<damage.vehicle_damage(18.,true),"vehicle speed threshold and heavy hull impacts")
	s.impacts.solid(s,Vector3(160.,0.,-8.),Vector3.BACK,s.city.houses[0])
	expect(d.hp==100,"glancing flight does not use total airspeed")
	s.flying=false
	s.body.position=beach
	await frames(4)
	key(app,KEY_SPACE)
	await frames(46)
	expect(s.body.is_on_floor() and d.hp==100,"ordinary jump lands without damage")
	s.body.position=beach+Vector3.UP*20.
	s.pitch=-.36
	s.hint_to=0.
	await frames(45)
	await capture("impact-fall")
	await frames(29)
	var land: int=100-d.hp
	print("Impact fall ",land," at ",s.body.position)
	expect(land>0 and land==d.last_hit and d.hit_from=="추락" and s.body.is_on_floor(),"one landing hit from a twenty metre fall")
	expect(s.reaction.active() and s.reaction.pose.slam and s.reaction.pose.face_down,"hard landing buckles the knees in the travel direction")
	await capture("impact-land")
	await frames(12)
	expect(100-d.hp==land,"standing on the floor never repeats fall damage")
	s.reset()
	s.flying=false
	s.body.position=sea+Vector3.UP*18.35
	await frames(74)
	expect(s.swimming and d.hp<100 and 100-d.hp<land and d.hit_from=="수면 충돌","water softens a fall of the same height")
	s.reset()
	s.flying=false
	s.body.position=beach+Vector3.UP*20.
	s.body.velocity=Vector3.DOWN*32.
	key(app,KEY_F)
	await frames(5)
	expect(s.flying and d.hp==100 and s.body.position.y>20.,"switching to flight arrests a fall")
	s.test_dir=Vector3.DOWN
	await frames(42)
	expect(s.body.position.y<.1 and d.hp==100,"controlled flight descent lands safely")
	s.test_dir=Vector3.ZERO
	await check_traffic_impacts(app)
	s.reset()
	for kind in 3:
		var radius: float=damage.ATTACK_RADII[kind]
		var peak: int=damage.blast_damage(kind,0.,radius)
		var middle: int=damage.blast_damage(kind,radius*.5,radius)
		expect(peak>middle and middle>0 and damage.blast_damage(kind,radius,radius)==0,"self damage falls off to zero for weapon "+str(kind))
	s.body.position=Vector3(-1760.,.02,503.)
	await frames(3)
	var shop=s.pedestrians.doors.filter(func(p):return p.house.map_id==14642)[0]
	var wall: Vector3=shop.threshold+Vector3.UP*1.24
	s.body.position=wall+shop.normal*4.-damage.CENTER
	s.detonate(wall-shop.normal*2.,16.5,shop.house,0,s.body.position+Vector3.UP)
	expect(d.hp==100 and shop.house.live and shop.house.size.y==shop.house.full,"wall remains solid and blocks the shooter's own explosion")
	s.reset()
	s.body.position=beach
	s.pitch=-1.49
	s.hint_to=0.
	await frames(4)
	key(app,KEY_2)
	key(app,KEY_Z)
	await frames(3)
	var beam: int=100-d.hp
	expect(beam>0 and beam==d.last_hit and d.hit_from=="자신의 열선","two visual beams deliver one nearby self hit")
	key(app,KEY_1)
	key(app,KEY_Z)
	await frames(12)
	print("Own beam ",beam," shell ",d.last_hit," hp ",d.hp)
	expect(d.hp==100-beam-d.last_hit and d.last_hit>beam and d.hit_from=="자신의 파괴탄","close shell hurts its shooter once even on sand")
	s.pitch=-.05
	await frames(3)
	await capture("impact-blast")
	expect(s.reaction.active(),"close blast launches the shooter")
	await _recover(s)
	var before: int=d.hp
	key(app,KEY_E)
	await frames(2)
	expect(d.hp==before-5 and d.hit_from=="충격파 반동","wave has a limited single recoil cost")
	s.reset()
	s.body.position=sea+Vector3.UP*14.
	s.pitch=-1.05
	s.hint_to=0.
	await frames(4)
	key(app,KEY_3)
	key(app,KEY_Z)
	await frames(5)
	expect(s.shots.size()==1 and d.hp==100,"no early damage at meteor launch")
	s.pitch=-.46
	await frames(4)
	await capture("impact-warning")
	s.test_dir=Vector3.RIGHT
	s.test_boost=true
	await frames(65)
	s.test_dir=Vector3.ZERO
	s.test_boost=false
	expect(s.shots.is_empty() and d.hp==100,"leaving the blast before impact avoids meteor damage")
	s.reset()
	s.body.position=sea+Vector3.UP*14.
	s.pitch=-1.4
	await frames(3)
	key(app,KEY_3)
	key(app,KEY_Z)
	await frames(72)
	expect(d.hp>0 and d.hp<40 and d.hit_from=="자신의 운석","remaining near the same impact incurs meteor splash")
	await _recover(s)
	expect(s.swimming and not s.flying,"recover in the water without standing on it")
	s.body.position=beach+Vector3.UP*.2
	s.flying=false
	s.pitch=-1.47
	key(app,KEY_1)
	await frames(4)
	key(app,KEY_Z)
	await frames(11)
	expect(d.hp==0 and d.hit_from=="자신의 파괴탄" and app.ui.screen=="defeat","lethal self damage ends the game without enemy fire")
	await capture("impact-defeat")
	if app.ui.screen=="defeat":key(app,KEY_R)
	await frames(4)
	expect(d.hp==100 and d.hit_from.is_empty() and s.impacts.last_vehicle_hit.is_empty() and s.shots.is_empty(),"retry restores health and clears impact history")
	s.reset()

func check_traffic_impacts(app) -> void:
	var s=app.sim
	var d=s.dispatch
	s.reset()
	var car=s.city.traffic.filter(func(o):return o.on_bridge and o.speed>0. and o.size.x<5.)[0]
	var old_progress: float=car.progress
	var old_speed: float=car.speed
	car.progress=s.city.main_span*25.-18.
	car.speed=18.
	s.city._position(car)
	var f: Vector3=car.basis.x
	s.body.position=car.position+f*(car.size.x*.5+3.2)-Vector3.UP*.68
	s.yaw=atan2(f.x,f.z)
	s.pitch=-.16
	s.hint_to=0.
	key(app,KEY_V)
	await frames(12)
	var hit: int=d.last_hit
	print("Impact traffic ",d.hp," ",d.hit_from," ",car.position," ",s.body.position)
	expect(hit>0 and d.hp==100-hit and d.hit_from=="차량 충돌","moving traffic strikes an idle player and applies one hit")
	expect(s.reaction.active() and s.reaction.momentum.dot(f)>1.,"vehicle transfers forward momentum to the suit")
	var offset: Vector3=car.to_local(s.body.position+s.impacts.CENTER)
	expect(offset.x>car.size.x*.5+.41,"vehicle bumper pushes the hero outside its hull")
	await frames(10)
	expect(d.hp==100-hit,"one passing vehicle never drains HP every frame")
	offset=car.to_local(s.body.position+s.impacts.CENTER)
	expect(absf(offset.z)>car.size.z*.5+.35,"passing car deflects the hero clear of its lane")
	await capture("impact-car")
	car.progress=old_progress
	car.speed=old_speed
	s.city._position(car)
	key(app,KEY_V)
	s.reset()
	s.body.position=Vector3(-1680.,.02,419.)
	d._deploy(1,"112")
	_approach(s)
	var patrol=d.vehicles[0]
	var o=patrol.target
	s.body.position=o.position+o.basis.x*(o.size.x*.5+1.1)-Vector3.UP*.74
	await frames(5)
	expect(d.hp<100 and d.hit_from=="순찰차 충돌","dispatch vehicle deals physical damage before unloading")
	s.reset()
	# Check a real oriented hull with controlled sub-frame transforms.
	var center: Vector3=car.position
	f=car.basis.x
	s.body.position=center-f*(car.size.x*.5+.60)-s.impacts.CENTER
	s.impacts.begin_motion(s)
	car.position=center+f*.32
	s.impacts.vehicles(s,1./60.)
	expect(d.hp==100,"moving away from the hero is safe")
	car.position=center-f*40.
	s.impacts.begin_motion(s)
	car.position=center+f*40.
	s.impacts.vehicles(s,1./60.)
	expect(d.hp==100,"traffic wrap does not create a collision")
	car.position=center
	s.body.position=center+f*(car.size.x*.5+.6)-s.impacts.CENTER
	s.impacts.begin_motion(s)
	s.body.position-=f*2.6
	s.boosted=true
	s.impacts.vehicles(s,1./60.)
	print("Impact ram ",d.last_hit," HP ",d.hp," car live ",car.live)
	expect(not car.live and d.hp>0 and d.hp==100-d.last_hit and d.last_hit>hit,"boost ramming destroys the car and charges exactly one physical hit")
	s.reset()

func check_recovery(app) -> void:
	var s=app.sim
	var k=s.reaction
	var d=s.dispatch
	var b=s.body
	var p=s.pilot
	var beach := Vector3(-1680.,.03,419.)
	app.settings.hour=0
	app.settings.third_person=true
	s.apply_settings()
	s.reset()
	s.flying=false
	s.hint_to=0.
	s.yaw=-.92
	s.pitch=-.13
	b.position=beach
	await frames(5)
	var push := Vector3.RIGHT.rotated(Vector3.UP,s.yaw)
	var shell=d.Round.new()
	shell.source="전차"
	shell.damage=32
	shell.position=b.position+Vector3.UP-push*1.4
	d._detonate_shell(shell,b.position+Vector3.UP*.957-push*.9,false)
	expect(k.active() and k.momentum.dot(push)>8.,"nearby explosion launches across the view")
	var hp: int=d.hp
	await frames(13)
	expect(b.position.y>.18 and (b.position-beach).dot(push)>1.,"impulse displaces the actual player")
	await capture("recovery-thrown")
	var pause_at: Vector3=b.position
	var pause_age: float=k.elapsed
	key(app,KEY_P)
	await frames(3)
	expect(k.elapsed==pause_age and b.position==pause_at,"pause freezes knockback and pose")
	key(app,KEY_P)
	key(app,KEY_F)
	key(app,KEY_SPACE)
	key(app,KEY_Z)
	key(app,KEY_E)
	s.test_boost=true
	s.test_dir=-push
	await frames(42)
	expect(k.state==k.State.DOWN and not s.flying and not s.boosted and s.shots.is_empty() and s.cooldown[3]==0.,"recovery blocks attacks and movement")
	s.test_boost=false
	s.test_dir=Vector3.ZERO
	var prone: float=p.head.global_position.y-b.position.y
	print("Recovery down ",b.position," head ",prone," elapsed ",k.elapsed)
	expect(prone<.5 and d.hp==hp and not p.jets[0].visible,"body rests low without a second landing hit")
	await capture("recovery-down")
	var space=s.get_world_3d().direct_space_state
	var high: Vector3=b.position+Vector3.UP*1.4
	var above=space.intersect_ray(PhysicsRayQueryParameters3D.create(high-push,high+push,8))
	var through=space.intersect_ray(PhysicsRayQueryParameters3D.create(k.center-Vector3.UP,k.center+Vector3.UP,8))
	expect(above.is_empty() and through.get("collider")==k.hurt,"projectiles can pass above the prone suit but hit the chest")
	key(app,KEY_V)
	await frames(5)
	expect(not p.visible and s.camera.eye.y-b.position.y<.61,"first person follows the lowered head")
	key(app,KEY_V)
	for i in 85:
		if k.rise>.51:break
		await frames(1)
	expect(k.state==k.State.RISING and p.visible and p.torso.position.y>.29,"brace and kneel before standing")
	await capture("recovery-kneel")
	var here: Vector3=p.torso.global_position
	shell.position=b.position+Vector3.UP+push*1.4
	d._detonate_shell(shell,k.center+push*.92,false)
	expect(k.state==k.State.THROWN and k.momentum.dot(push)<-6. and p.torso.global_position.distance_to(here)<.01,"second hit redirects the current pose during recovery")
	await _recover(s)
	await frames(3)
	expect(b.collision_layer==8 and k.hurt.collision_layer==0 and p.torso.position.y>.9 and s.camera.eye.y-b.position.y>1.7,"standing collider and eye restored")
	expect(not s.queued_wave and s.shots.is_empty(),"blocked input does not fire on recovery")
	key(app,KEY_F)
	await frames(2)
	expect(s.flying and b.velocity.y>0.,"flight is available again after recovery")
	k.hit(s,Vector3.BACK,24)
	s.travel_pending=Vector2(460.,160.)
	await frames(2)
	expect(not k.active() and k.hurt.collision_layer==0 and b.collision_layer==8,"fast travel cancels the physical reaction")
	s.reset()
	k.hit(s,Vector3.LEFT,k.MIN_HIT-1)
	expect(not k.active() and s.flying,"light impacts preserve flight and control")
	k.hit(s,Vector3.LEFT,k.MIN_HIT)
	var weak: Vector3=k.momentum
	var delay: float=k.rest+k.duration
	s.reset()
	k.hit(s,Vector3.LEFT,73)
	expect(weak.x<0. and k.momentum.x<weak.x and k.momentum.y>weak.y and k.rest+k.duration>delay,"stronger impacts launch farther and take longer to recover")
	s.reset()
	app.settings.third_person=false

func recovery_preview(app) -> void:
	var s=app.sim
	var d=s.dispatch
	var clips := out.path_join("recovery-frames")
	DirAccess.make_dir_recursive_absolute(clips)
	app.ui.hide_hud=true
	app.settings.hour=0
	app.settings.shake=false
	app.settings.third_person=true
	s.apply_settings()
	var cam := Camera3D.new()
	s.add_child(cam)
	cam.make_current()
	cam.fov=42.
	for take in 3:
		s.reset()
		s.flying=false
		s.yaw=0.
		s.body.position=Vector3(-1680.,.02,419.)
		var offset := Vector3(-3.56,1.59,1.04)
		if take==1:
			s.body.position+=Vector3.UP*20.
			offset=Vector3(-3.53,1.63,-1.34)
		if take==2:
			var car=s.city.traffic.filter(func(o):return o.on_bridge and o.speed>0. and o.size.x<5.)[0]
			car.progress=s.city.main_span*25.-18.
			car.speed=21.
			s.city._position(car)
			var f: Vector3=car.basis.x
			s.body.position=car.position+f*12.-Vector3.UP*.68-car.basis.z*.25
			s.yaw=atan2(f.x,f.z)-1.42
			offset=-car.basis.z*2.32+Vector3.UP*2.33+f*2.41
		var look_y := .89
		for i in 216:
			if i==28 and take==0:
				var shell=d.Round.new()
				shell.source="전차"
				shell.damage=32
				shell.position=s.body.position+Vector3(0,.86,-2.)
				d._detonate_shell(shell,s.body.position+Vector3(0,.78,-1.71),false)
			var at: Vector3=s.body.position
			if take==1:at.y+=maxf(-at.y,s.body.velocity.y/60.)
			look_y=lerpf(look_y,lerpf(.32,.89,smoothstep(.32,1.72,s.reaction.eye_height)),.19)
			cam.position=at+offset
			cam.look_at(at+Vector3.UP*look_y)
			await get_tree().physics_frame
			if i%2==0:
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.save_jpg(clips.path_join("%04d.jpg"%(take*108+i/2)),.95)
			if i==90:expect(s.reaction.active() and d.hp<100,"replay impact "+str(take))
		expect(not s.reaction.active() and d.hp>0,"replay stand "+str(take))
	print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
	get_tree().quit(0 if failed==0 else 1)

func view_preview(app) -> void:
	var s=app.sim
	app.settings.quality=2
	s.apply_settings()
	key(app,KEY_V)
	await frames(16)
	s.message_to=0.
	s.hint_to=0.
	await capture("third-flight")
	s.test_dir=Vector3.FORWARD.rotated(Vector3.UP,s.yaw)
	s.test_boost=true
	await frames(23)
	await capture("third-boost")
	s.test_dir=Vector3.ZERO
	s.test_boost=false
	s.body.velocity=Vector3.ZERO
	key(app,KEY_F)
	s.travel_pending=Vector2(-1758,503)
	app.settings.hour=0
	s.coast.set_hour(0)
	await frames(6)
	s.yaw=.18
	s.pitch=-.042
	s.message_to=0.
	await frames(23)
	await capture("third-walk")
	s.test_dir=Vector3.FORWARD.rotated(Vector3.UP,s.yaw)
	await frames(15)
	await capture("third-stride")
	s.test_dir=Vector3.ZERO
	s.body.position=Vector3(-1758,0,503)
	s.body.velocity=Vector3.ZERO
	key(app,KEY_V)
	s.message_to=0.
	await frames(15)
	await capture("first-walk")
	key(app,KEY_ESCAPE)
	await menu(app,"controls")
	await frames(4)
	await capture("controls")
	get_tree().quit(0 if failed==0 else 1)

func check_people(app) -> void:
	var s=app.sim
	var c=s.pedestrians
	var damage=preload("res://game/pedestrian_damage.gd")
	expect(damage.damage(0,0.,16.5)==125 and damage.damage(1,0.,3.)==40 and damage.damage(2,0.,57.)==180 and damage.damage(3,0.,45.)==80,"per-weapon pedestrian damage")
	for kind in 4:
		var radius: float=[16.5,3.,57.,45.][kind]
		var half: int=damage.damage(kind,radius*.5,radius)
		expect(half>0 and half<damage.damage(kind,.1,radius) and damage.damage(kind,radius,radius)==0,"distance falloff and outer edge "+str(kind))
	expect(damage.damage(1,0.,3.,150.)==20 and damage.damage(0,0.,16.5,170.)==94,"beam and projectile attenuate over travel distance")
	s.reset()
	s.flying=false
	s.body.position=Vector3(-1760.,.02,503.)
	await frames(4)
	expect(c.paths.count>5000 and c.paths.entrance_count>3000,"citywide sidewalk and entrance data")
	expect(c.walkers.size()<=c.LIMITS[app.settings.quality] and c.render.drawn>20,"crowd obeys graphics budget")
	var shop=c.doors.filter(func(d):return d.house.map_id==14642)[0]
	var resident=c.walkers.filter(func(p):return p.state==c.State.INSIDE and p.route.doors.has(shop))[0]
	var door=resident.door
	expect(door.reserved and resident.collision_layer==0,"indoor visitor is hidden from aim")
	# Accelerate just the sidewalk clock while following complete visits.
	var opened := false
	var entered := false
	var walked := false
	var original: Vector3=resident.position
	for i in 440:
		c.step(.05,s.body.position,app.settings.quality)
		if resident.state==c.State.EXIT and door.open>.9:opened=true
		if opened and resident.state==c.State.WALK and resident.position.distance_to(original)>1.:walked=true
		if c.entries>0 and c.walkers.any(func(p):return p.state==c.State.INSIDE and p.collision_layer==0):entered=true
		if opened and walked and entered:break
	expect(opened and c.exits>0,"sliding shop door opens before exit")
	expect(walked and resident.collision_layer==c.MASK,"visitor walks away onto the sidewalk")
	expect(entered,"walking pedestrians visit buildings")
	var stamp: Vector3=resident.position
	key(app,KEY_P)
	await frames(3)
	expect(resident.position==stamp,"pausing freezes pedestrians")
	key(app,KEY_P)
	await frames(3)
	var walkers=c.walkers.filter(func(p):return p.route.doors.has(shop) and p.state==c.State.WALK)
	var near=walkers[0]
	for p in walkers:
		if p.position.distance_to(shop.threshold)<near.position.distance_to(shop.threshold):near=p
	var behind: Vector3=shop.threshold-shop.normal*2.+Vector3.UP
	var chest: Vector3=near.position+Vector3.UP
	expect(s.cast(behind,chest,1).found,"building between impulse and walker")
	c.react(behind,chest.distance_to(behind)+4.,0)
	expect(near.state==c.State.FLEE and near.hp==100,"wall blocks damage but people react to danger")
	var at: Vector3=near.position
	s.detonate(at+Vector3.UP*.95,16.5,null,0)
	await frames(4)
	expect(near.state==c.State.DEAD and near.hp==0 and near.position.distance_to(at)>.1,"lethal blast imparts momentum")
	expect(shop.usable() and c.escapes>0,"light damage keeps shop entrances open as bystanders flee")
	s.detonate(shop.threshold+Vector3.UP,.1,shop.house,2)
	await frames(2)
	expect(not shop.usable(),"a collapsed shop closes its entrance")
	s.reset()
	s.flying=false
	s.body.position=Vector3(-1680.,.02,419.)
	await frames(5)
	expect(c.falls==0 and c.deaths==0 and c.escapes==0 and shop.usable() and c.walkers.all(func(p):return p.hp==100),"restoring city resets health, crowd and doors")
	var beach=c.walkers.filter(func(p):return p.route.tier==2 and p.position.distance_to(s.body.position)<32. and p.along>10. and p.along<p.route.length-10.)
	expect(not beach.is_empty(),"people walk on the beach")
	var person=beach[0]
	s.body.position=person.position+Vector3(2.7,.008,.2)
	var aim: Vector3=person.position+Vector3.UP-s.body.position-Vector3.UP*1.78
	s.yaw=atan2(-aim.x,-aim.z)
	s.pitch=asin(aim.normalized().y)
	await frames(2)
	expect(s.hit.get("pedestrian")==person and not s.hit.target,"crosshair resolves a pedestrian before the background")
	key(app,KEY_I)
	await frames(1)
	expect(s.info and person.activity()=="걷는 중","pedestrian inspection reports activity")
	var score: int=s.score
	key(app,KEY_2)
	key(app,KEY_Z)
	await frames(2)
	expect(person.state==c.State.FALL and person.hp==60 and s.score==score,"direct beam applies one hit without awarding points")
	expect(s.observed==person and person.last_damage==40,"inspection retains recent hit and HP")
	key(app,KEY_I)
	var max_error := 0.
	for i in 18:
		c.step(.05,s.body.position,app.settings.quality)
		var joints: PackedVector3Array=person.rig.points
		for j in [4,8]:
			max_error=maxf(max_error,absf(joints[j].distance_to(joints[j+1])-.367))
			max_error=maxf(max_error,absf(joints[j+2].distance_to(joints[j+3])-.333))
	expect(max_error<.001,"forearms and shins retain their lengths through ground contact")
	expect(person.rig!=null and person.rig.pelvis().y<.5 and person.rig.bones[4].basis.is_finite(),"articulated body reaches the ground")
	for i in 50:c.step(.05,s.body.position,app.settings.quality)
	expect(person.hp==60 and person.state==c.State.FLEE and person.rig==null and person.stride>1.,"survivor gets up with health loss intact")
	key(app,KEY_E)
	await frames(3)
	expect(person.state==c.State.DEAD and person.hp==0 and person.collision_layer==c.INSPECT_ONLY,"cumulative damage reaches zero")
	var fatalities: int=c.deaths
	for i in 70:c.step(.05,s.body.position,app.settings.quality)
	var final_pose: Vector3=person.impact_center()
	c.react(final_pose,3.,1)
	for i in 4:c.step(.05,s.body.position,app.settings.quality)
	expect(c.deaths==fatalities and person.state==c.State.DEAD and person.activity()=="사망" and person.impact_center()==final_pose,"casualty stays at rest and cannot die twice")
	await frames(2)
	var above := final_pose+Vector3.UP*2.
	expect(s.cast(above,final_pose,c.INSPECT_ONLY).get("pedestrian")==person and not s.cast(above,final_pose,c.MASK).found,"dead pedestrians are inspectable without blocking future shots")
	var street=person.route
	var slot: int=c.groups[street].find(person)
	c.step(.017,Vector3(460.,0.,160.),app.settings.quality)
	c.step(.017,s.body.position,app.settings.quality)
	var restored=c.groups[street][slot]
	expect(restored.hp==0 and restored.state==c.State.DEAD and restored.impact_center()==final_pose,"casualty persists across streaming")
	s.reset()
	await frames(4)
	var victim=c.walkers.filter(func(p):return p.state==c.State.WALK and p.route.tier==2)[0]
	var strike: Vector3=victim.impact_center()
	c.react(strike,3.,1)
	c.step(.05,s.body.position,app.settings.quality)
	expect(victim.hp==60 and victim.rig!=null,"first hit leaves 60 HP")
	c.react(victim.impact_center(),3.,1)
	expect(victim.state==c.State.FALL and victim.hp==20,"repeated hits while falling accumulate")
	c.react(victim.impact_center(),3.,1)
	expect(victim.hp==0 and victim.state==c.State.DEAD and victim.last_damage==20,"final hit clamps health to zero during fall")
	var injured=c.walkers.filter(func(p):return p.hp==100 and p.state==c.State.WALK and p.route.tier==2)[0]
	var lane=injured.route
	var index: int=c.groups[lane].find(injured)
	c.react(injured.impact_center(),3.,1)
	c.step(.017,Vector3(460.,0.,160.),app.settings.quality)
	c.step(.017,s.body.position,app.settings.quality)
	expect(c.groups[lane][index].hp==60,"surviving injuries persist after leaving an area")
	s.reset()
	await frames(3)
	s.detonate(Vector3(-1680,1.,419.),57.,null,2)
	expect(c.deaths>0 and c.escapes>0 and c.walkers.any(func(p):return p.hp>0 and p.hp<100),"meteor differentiates fatal, injury, and alarm zones")

func fall_preview(app) -> void:
	var s=app.sim
	var c=s.pedestrians
	var record := OS.get_cmdline_user_args().has("--record")
	app.settings.hour=0
	app.settings.shake=false
	s.apply_settings()
	s.reset()
	await frames(5)
	s.hint_to=0.
	s.message_to=0.
	s.power=1
	key(app,KEY_I)
	var beach=c.walkers.filter(func(p):return p.route.tier==2 and p.position.distance_to(Vector3(-1680.,0.,419.))<30. and p.along>11. and p.along<p.route.length-14.)
	var p=beach[0]
	print("Beach subject ",p.position," outfit ",p.style," heading ",p.yaw)
	s.body.position=p.position+Vector3(3.72,.7,1.9*p.sign_dir)
	var clips := out.path_join("fall-frames")
	if record:DirAccess.make_dir_recursive_absolute(clips)
	var marks := {35:"walk",51:"hit",65:"fall",95:"ground",165:"rise",237:"recovered",275:"second",304:"last",410:"rest"}
	var lock: Vector3=p.impact_center()
	for i in 436:
		var at: Vector3=p.impact_center()
		lock=at if i<45 or (i>=222 and i<259) or (i>=279 and i<302) else lock.lerp(at,.21)
		var aim: Vector3=lock-s.body.position-Vector3.UP*1.78
		s.yaw=atan2(-aim.x,-aim.z)
		s.pitch=asin(aim.normalized().y)
		if i==43 or i==256 or i==299:key(app,KEY_Z)
		await get_tree().physics_frame
		if marks.has(i) or (record and i%2==0):
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if record and i%2==0:img.save_jpg(clips.path_join("%04d.jpg"%(i/2)),.95)
			if marks.has(i):
				img.save_png(out.path_join("response-"+marks[i]+".png"))
				print("Pose ",marks[i]," HP ",p.hp," center ",p.impact_center()," activity ",p.activity())
	expect(p.hp==0 and p.rig.settled and p.state==c.State.DEAD,"three consecutive beam hits and stable final pose")
	get_tree().quit(0 if failed==0 else 1)

func crowd_preview(app) -> void:
	var s=app.sim
	var c=s.pedestrians
	app.settings.hour=0
	app.settings.quality=2
	s.apply_settings()
	key(app,KEY_F)
	s.travel_pending=Vector2(-1765.8,513.)
	await frames(6)
	s.hint_to=0.
	s.message_to=0.
	s.yaw=-.13
	s.pitch=-.086
	await frames(18)
	await capture("people-sidewalk")
	s.body.position=Vector3(-1760.4,0.,509.)
	s.yaw=.64
	s.pitch=-.093
	await frames(16)
	await capture("people-street")
	var resident=c.walkers.filter(func(p):return p.door and p.door.shop and p.route.doors.size()==7 and p.state==c.State.INSIDE and p.route.center.z>430)[0]
	var d=resident.door
	s.body.position=d.threshold+d.normal*4.9+d.axes.x*1.6
	var view: Vector3=s.body.position-d.threshold
	s.yaw=atan2(view.x,view.z)
	s.pitch=-.144
	resident.timer=.73
	await frames(16)
	await capture("people-store")
	await frames(73)
	await capture("people-exit")
	key(app,KEY_I)
	var aim: Vector3=resident.position+Vector3.UP*1.07-s.camera.eye
	s.yaw=atan2(-aim.x,-aim.z)
	s.pitch=asin(aim.normalized().y)
	await frames(5)
	await capture("people-info")
	key(app,KEY_I)
	# Find an inbound customer in the same block and move only the camera.
	var visitor=null
	for i in 360:
		c.step(.05,s.body.position,app.settings.quality)
		for p in c.groups[resident.route]:
			if p.state==c.State.ENTER and p.into>.62 and p.into<.77:
				visitor=p
				break
		if visitor:break
	if visitor:
		d=visitor.door
		s.body.position=d.threshold+d.normal*4.2-d.axes.x*3.8
		view=s.body.position-d.threshold-d.normal*1.14
		s.yaw=atan2(view.x,view.z)
		s.pitch=-.132
		await frames(11)
		await capture("people-enter")
	s.body.position=Vector3(-1765.8,0.,513.)
	s.yaw=-.13
	s.pitch=-.086
	await frames(20)
	await capture("people-walk")
	key(app,KEY_E)
	await frames(42)
	await capture("people-impact")
	await frames(149)
	await capture("people-flee")
	print("Traffic ",c.walkers.size()," visits ",c.entries," exits ",c.exits," falls ",c.falls," escapes ",c.escapes)
	get_tree().quit(0 if failed==0 else 1)

func _face(s, point: Vector3) -> void:
	var aim: Vector3=point-s.body.position-Vector3.UP*1.78
	s.yaw=atan2(-aim.x,-aim.z)
	s.pitch=asin(aim.normalized().y)

func _combat_time(s, steps: int) -> void:
	for i in steps:
		if s.dispatch.hp==0:break
		s.time+=.05
		s.dispatch.step(.05)

# Advance real vehicle physics without spending helicopter combat time
# when setting up the individual close-up and damage tests.
func _approach(s) -> void:
	for v in s.dispatch.vehicles:
		if not v.target.live:continue
		var left: float=[66.,73.,78.][v.role]
		for i in 3000:
			if v.state!=v.State.DRIVING or v.remaining()<=left:break
			v.drive(s,.05,s.body.position+Vector3.UP)

func check_routes(s) -> void:
	var d=s.dispatch
	var patrol=d.vehicles[0]
	var apc=d.vehicles[1]
	var tests := [Vector3(-1800,0,-1400),Vector3(-1680,0,419),Vector3(1600,0,-600),Vector3(-2600,0,1700)]
	var lengths := []
	var times := []
	var stations := []
	var posts := []
	for scene in tests:
		d.reset()
		s.body.position=scene
		d._deploy(2,"")
		expect(patrol.trip!=null and apc.trip!=null,"reachable roads near %s"%scene)
		if not patrol.trip or not apc.trip:return
		var start: Vector3=patrol.target.position
		var eta: float=patrol.eta()
		var armor_eta: float=apc.eta()
		var tank=d.vehicles[2]
		var tank_eta: float=tank.eta()
		lengths.append(patrol.remaining())
		times.append(eta)
		stations.append(patrol.trip.origin)
		posts.append(apc.trip.origin)
		print("Dispatch test ",scene," ",patrol.trip.origin," ",patrol.remaining()," m / ",eta," s, ",apc.trip.origin," ",apc.remaining()," m")
		expect(not patrol.target.visible and patrol.target.collision_layer==0 and patrol.trip.path.point_count>10,"depart at off-map station without a local collider")
		if scene==tests[3]:
			var limits: PackedFloat32Array=patrol.trip.tunnel_limits
			expect(limits.size()>=2 and patrol.trip.underground((limits[0]+limits[1])*.5),"Namcheon access via underground road included in travel")
		for u in d.units:
			if u.air:u.cooldown=120.
		_combat_time(s,20)
		expect(patrol.travel>100. and patrol.target.position.distance_to(start)>20. and patrol.eta()<eta,"remote drive advances through pursuit without respawning")
		if scene==tests[3]:
			_until(s,func():return patrol.trip.underground(patrol.travel),400)
			expect(patrol.trip.underground(patrol.travel) and not patrol.target.visible and patrol.target.collision_layer==0,"no surface vehicle or collider while using tunnel")
		_until(s,func():return patrol.state!=patrol.State.DRIVING,2200)
		expect(patrol.state==patrol.State.UNLOADING and patrol.target.visible and patrol.target.collision_layer!=0 and patrol.target.position.distance_to(patrol.trip.destination)<1.5,"patrol reaches a legal mapped stop")
		expect(absf(patrol.clock-eta)<1.,"distance-based ETA matches uninterrupted arrival")
		if scene==tests[1]:
			_until(s,func():return apc.state!=apc.State.DRIVING,600)
			expect(apc.state==apc.State.UNLOADING and absf(apc.clock-armor_eta)<1.,"armored carrier drives the whole route before unloading")
			_until(s,func():return tank.state!=tank.State.DRIVING,600)
			expect(tank.state==tank.State.PARKED and absf(tank.clock-tank_eta)<1. and tank.fired==0,"tank arrival includes its staggered start and parking time")
			print("Joint arrival ETA ",eta," / ",armor_eta," / ",tank_eta," actual tank ",tank.clock)
	expect(lengths[0]<lengths[1] and times[0]<times[1],"nearer road trip arrives sooner from same station")
	expect(stations[0]=="수영경찰서" and stations[1]==stations[0] and stations[2]=="해운대경찰서","different police districts win by connected distance")
	expect(posts[1]=="남구 지원대" and posts[2]=="해운대 지원대","military staging follows the road network too")
	expect(stations[3]=="남부경찰서","southern road approach wins in Namcheon")
	d.reset()
	var bridge := Vector3(-513.61,45.,802.52)
	var roads=s.city.dispatch_roads
	var approach=roads.plan(s,bridge,0,[])
	expect(approach!=null and approach.road.bridge and approach.meters>2000.,"bridge can be reached from a mapped approach")
	if approach:
		var segment=s.city.decks[int((approach.start+approach.stop)/50.)]
		segment.live=false
		var alternative=roads.plan(s,bridge,0,[])
		expect(alternative!=null and alternative.heading!=approach.heading and roads.intact(s.city,alternative.start,alternative.stop),"broken deck forces opposite bridge approach")
		segment.live=true
	expect(roads.plan(s,Vector3(400.,0.,1200.),0,[])==null,"no land dispatch over open water")

func check_response(app) -> void:
	var s=app.sim
	var d=s.dispatch
	var c=s.pedestrians
	var call=d.incidents
	var police=d.units[0]
	var military=d.units[3]
	var patrol=d.vehicles[0]
	var armor=d.vehicles[1]
	var tank=d.vehicles[2]
	var beach := Vector3(-1680.,.02,419.)
	var street := Vector3(-1760.,.02,503.)
	app.settings.hour=0
	app.settings.third_person=false
	s.apply_settings()
	s.reset()
	check_routes(s)
	s.reset()
	s.body.position=street
	await frames(5)
	var shop=c.doors.filter(func(p):return p.house.map_id==14642)[0]
	var spot: Vector3=shop.threshold+Vector3.UP*1.24
	var outside: Vector3=spot+shop.normal*4.
	var behind: Vector3=spot-shop.normal*3.
	expect(not call._sees(s,outside,behind),"solid walls block witnesses")
	s.body.position=outside-Vector3.UP*.957
	await frames(2)
	police.aim=outside
	d._shoot(police,behind)
	d._advance_rounds(.15)
	expect(d.hp==100 and d.rounds.is_empty(),"building stops an incoming shot before the hero")
	tank.aim=outside
	d._shoot(tank,behind)
	d._advance_rounds(.18)
	expect(d.hp==100 and d.rounds.is_empty(),"a wall also shields the hero from tank splash damage")
	# Move the streamed population away before damaging the same shop.
	c.step(.017,Vector3(460.,0.,160.),app.settings.quality)
	s.detonate(spot,1.,shop.house,1)
	s.city.response.alarm(9000)
	_combat_time(s,42)
	expect(shop.house.live and s.city.blocks.damage.sites.has(shop.house.map_id) and call.service=="" and d.level==0 and not s.city.response.active,"no ordinary dispatch for unwitnessed facade damage even at high chaos")
	s.reset()
	s.body.position=street
	s.hint_to=0.
	await frames(5)
	s.detonate(spot,1.,shop.house,1)
	expect(call.service=="119" and is_instance_valid(call.caller) and d.level==0,"witnessed facade damage starts a 119 call")
	if is_instance_valid(call.caller):
		expect(call.caller.hp>0 and call.caller.activity()=="119 신고 중","bystander reports the incident")
		_face(s,call.caller.position+Vector3.UP)
	var stamp: float=call.remaining
	key(app,KEY_P)
	await frames(3)
	expect(call.remaining==stamp,"pause freezes reporting")
	key(app,KEY_P)
	var incident: Vector3=call.report_point
	s.body.position=beach+Vector3(150.,0.,0.)
	_combat_time(s,37)
	expect(patrol.trip!=null and patrol.trip.scene==incident and incident.distance_to(s.body.position)>100.,"vehicle targets the original reported location after player moves")
	expect(d.level==1 and d.reported_by=="119" and s.city.response.active and not s.city.army.active,"fire service forwards report to police")
	# A previously dispatched police force stays on scene during escalation.
	var patrol_before: Vector3=police.target.position
	s.destroyed=10
	d.escalate()
	expect(d.level==2 and military.target.live and police.target.position==patrol_before,"army joins an existing police pursuit")
	s.reset()
	s.body.position=beach
	s.hint_to=0.
	await frames(4)
	var visitors=c.walkers.filter(func(p):return p.state==c.State.WALK and p.position.distance_to(beach)<35.)
	expect(visitors.size()>=3,"independent witnesses at Gwangalli")
	var first=visitors[0]
	var second=visitors[1]
	s.detonate(first.impact_center(),.25,null,1)
	s.detonate(first.impact_center(),.25,null,1)
	expect(first.hp==20 and call.service=="" and call.recent.size()==1,"two injuries to one person do not count twice")
	s.detonate(second.impact_center(),.25,null,1)
	expect(second.hp==60 and call.service=="112" and call.caller!=first and call.caller!=second and s.score==0,"two distinct injured residents trigger a 112 call without structural damage")
	if is_instance_valid(call.caller):
		var witness=call.caller
		s.body.position=witness.position+Vector3(3.48,.06,1.67)
		_face(s,witness.position+Vector3.UP*1.24)
		await frames(29)
		await capture("dispatch-call")
		s.detonate(witness.impact_center(),.25,null,1)
		expect(witness.reporting=="" and not is_same(call.caller,witness),"incapacitated caller cannot finish a call")
	s.body.position=beach
	await frames(3)
	_combat_time(s,37)
	expect(d.level==1 and d.reported_by=="112" and not s.city.army.active and patrol.target.live and not armor.target.live and not tank.target.live,"112 sends only police with a patrol car and helicopter")
	var cop=d.units[1]
	expect(not cop.target.live and patrol.passengers.size()==2,"two officers travel inside patrol car")
	_approach(s)
	var start: Vector3=patrol.target.position
	_combat_time(s,36)
	_face(s,police.target.position-Vector3.UP*6.)
	await frames(3)
	print("Patrol ",start," -> ",patrol.target.position," stop ",patrol.trip.destination)
	expect(patrol.target.position.distance_to(start)>1. and patrol.target.route!=null,"police drive toward scene on a mapped road")
	expect(police.target.live and police.windup>0.,"helicopter telegraphs aim")
	await capture("dispatch-police")
	var lock: Vector3=police.aim
	s.body.position+=Vector3.UP*13.
	await frames(2)
	expect(police.aim==lock,"attack warning locks a point before evasion")
	_combat_time(s,33)
	expect(d.hp==100,"changing altitude dodges the volley")
	_combat_time(s,90)
	expect(d.hp>0 and d.hp<100 and d.hit_from.begins_with("경찰"),"stationary player takes police fire")
	var officer=cop.target
	expect(cop.target.live and d.units[2].target.live and patrol.released==2,"both police officers get out of car")
	s.body.position=officer.position+Vector3.UP*.17-patrol.target.basis.z*4.35
	_face(s,officer.position+Vector3.UP*.19)
	s.info=true
	await frames(12)
	print("Officer ",officer.position," look ",s.body.position," target ",s.hit.get("target")," impact ",s.hit.point)
	expect(s.hit.get("target")==officer,"police visible to crosshair and inspection")
	await capture("dispatch-ground")
	s.info=false
	s.detonate(officer.position,.2,officer,1)
	expect(cop.hp==cop.max_hp-40,"player beam damages police")
	s.detonate(officer.position,.2,officer,1)
	expect(not officer.live and officer.collision_layer==0 and cop.windup==0.,"disabled officer stops firing")
	s.detonate(police.target.position,.2,police.target,0)
	expect(not police.target.live and not s.city.response.active,"player can shoot down the pursuit helicopter")
	var health: int=d.hp
	s.body.position=Vector3(460.,159.,160.)
	await frames(3)
	_combat_time(s,398)
	expect(d.level==0 and d.hp==health and d.units.all(func(u):return not u.target.live) and d.rounds.is_empty(),"lose contact for 18 seconds to escape without healing")
	s.reset()
	s.body.position=beach
	await frames(4)
	# Use separate residents and pinpoint impacts to exercise actual death
	# counting without any damaged buildings or a finished witness call.
	for i in 20:
		var p=c.walkers.filter(func(w):return w.state==c.State.WALK or w.state==c.State.FLEE)[0]
		s.detonate(p.impact_center(),.1,null,0)
		if i==18:expect(d.level!=2 and c.deaths==19,"nineteen fatalities remain below the joint threshold")
	expect(c.deaths==20 and s.destroyed==0 and d.level==2 and police.target.live and military.target.live,"twenty civilian deaths cause immediate joint response")
	s.reset()
	s.body.position=beach
	s.hint_to=0.
	await frames(4)
	var houses=s.city.houses.filter(func(h):return h.position.distance_to(street)<170. and h.full>5. and h.level_count<=7)
	for i in 10:
		var h=houses[i]
		var point: Vector3=h.position
		point.y=h.base_y+1.
		s.detonate(point,.01,h,2)
		if i==8:expect(d.level!=2 and s.destroyed==9,"nine separate buildings remain below the joint threshold")
	expect(d.level==2 and s.destroyed==10 and c.deaths==0 and patrol.target.live and armor.target.live and tank.target.live,"ten collapsed buildings deploy all three vehicles")
	for v in d.vehicles:
		if v.trip:print("Route ",v.label," ",v.target.position," -> ",v.trip.destination)
	expect(armor.passengers.size()==3 and not d.units[4].target.live,"all soldiers are in the armored carrier")
	_approach(s)
	# Exercise the final encounter at the real 60 Hz physics step too.
	await frames(114)
	_face(s,military.target.position-Vector3.UP*10.)
	await frames(3)
	expect(military.windup>0. and police.windup>0.,"both forces can engage at the same time")
	await capture("dispatch-army")
	await frames(102)
	expect(d.hp<100 and (d.hit_from.begins_with("군") or d.rounds.any(func(b):return b.source.begins_with("군"))),"military shots enter combat")
	_combat_time(s,73)
	expect(armor.released==3 and d.units[4].target.live and d.units[5].target.live and d.units[6].target.live,"three soldiers disembark after arrival")
	var soldier=d.units[4]
	print("Patrol ground ",soldier.target.position," ",s.body.position," officer ",d.units[1].target.position)
	s.body.position=soldier.target.position+(beach-soldier.target.position).normalized().rotated(Vector3.UP,.42)*4.6
	s.body.position.y=.04
	_face(s,soldier.target.position+Vector3.UP*.23)
	await frames(21)
	await capture("dispatch-soldier")
	s.body.position=beach
	_face(s,soldier.target.position+Vector3.UP*.1)
	await frames(2)
	_combat_time(s,560)
	await frames(3)
	expect(d.hp==0 and app.ui.screen=="defeat" and get_tree().paused,"unavoided hits deplete 100 HP and trigger defeat")
	var end_time: float=s.time
	key(app,KEY_E)
	key(app,KEY_P)
	await frames(4)
	expect(s.time==end_time and not s.queued_wave and d.hp==0,"defeat freezes movement and attacks")
	await capture("dispatch-defeat")
	key(app,KEY_R)
	await frames(4)
	expect(app.ui.screen=="game" and d.hp==100 and s.score==0 and s.destroyed==0 and c.deaths==0 and d.level==0 and d.rounds.is_empty() and d.units.all(func(u):return not u.target.live),"retry restores city, crowd, HP and responders")
	d.hp=0
	await frames(2)
	await menu(app,"retry")
	await frames(2)
	expect(d.hp==100 and not get_tree().paused,"retry button works after defeat")
	d.hp=0
	await frames(2)
	await menu(app,"title")
	await menu(app,"play")
	await frames(2)
	expect(d.hp==100 and app.ui.screen=="game","play from defeat title starts with full health")
	await check_convoy(app)

func _observe_car(s, v, offset: Vector3, focus := Vector3.ZERO) -> void:
	s.body.position=v.target.to_global(offset)
	s.body.velocity=Vector3.ZERO
	s.shake=0.
	s.flash=0.
	s.message_to=0.
	_face(s,v.target.to_global(focus))

func _until(s, condition: Callable, limit: int) -> void:
	for i in limit:
		if condition.call() or s.dispatch.hp==0:return
		_combat_time(s,1)

func check_convoy(app) -> void:
	var s=app.sim
	var d=s.dispatch
	var patrol=d.vehicles[0]
	var carrier=d.vehicles[1]
	var tank=d.vehicles[2]
	var beach := Vector3(-1680.,.02,419.)
	s.reset()
	s.body.position=beach
	s.hint_to=0.
	await frames(4)
	s.destroyed=10
	d.escalate()
	expect(d.vehicles.all(func(v):return v.state==v.State.DRIVING and v.target.live and v.trip!=null),"dispatch plans three road approaches")
	_combat_time(s,93)
	_face(s,Vector3(-1840.,38.,182.))
	await frames(3)
	await capture("dispatch-route")
	var left: float=patrol.remaining()
	key(app,KEY_M)
	await frames(4)
	await capture("dispatch-map")
	expect(app.ui.screen=="map" and patrol.remaining()==left,"dispatch overlay freezes routing during fast travel selection")
	key(app,KEY_M)
	d.reset()
	d._deploy(2,"")
	_approach(s)
	var blast=s.dispatch.Round.new()
	blast.damage=tank.damage
	blast.shell=true
	blast.source=tank.label
	blast.position=beach+Vector3(4.,.957,0.)
	d._detonate_shell(blast,beach+Vector3(3.,.957,0.),false)
	expect(d.hp==84,"tank blast at half radius deals half damage")
	expect(s.reaction.active() and s.reaction.momentum.x<0.,"tank blast pushes the hero away from its centre")
	s.reaction.reset(s)
	s.flying=true
	expect(patrol.trip.destination.distance_to(carrier.trip.destination)>11. and tank.trip.destination.distance_to(patrol.trip.destination)>11.,"stops are separated")
	# Keep the scene populated while taking a close look at each arrival.
	for u in d.units:
		if u.air:u.cooldown=60.
	_combat_time(s,32)
	_observe_car(s,patrol,Vector3(8.,.87,-6.6),Vector3(1.25,0,0))
	s.info=true
	await frames(4)
	expect(s.hit.get("target")==patrol.target,"moving police car is targetable by player")
	await capture("convoy-patrol")
	s.info=false
	var time_before: float=patrol.clock
	var pos_before: Vector3=patrol.target.position
	key(app,KEY_P)
	await frames(3)
	expect(patrol.clock==time_before and patrol.target.position==pos_before,"pausing freezes vehicle arrival")
	key(app,KEY_P)
	_until(s,func():return patrol.released==1,90)
	expect(patrol.released==1 and patrol.doors_open>.95 and patrol.squad[0].exiting>0. and not patrol.squad[1].target.live,"doors open before separate police exits")
	_observe_car(s,patrol,Vector3(-4.9,.53,-5.49),Vector3(-.55,.13,0))
	await frames(17)
	await capture("convoy-officers")
	_until(s,func():return carrier.released>=2,78)
	expect(carrier.released==2 and carrier.doors_open>.95 and carrier.squad[1].exiting>0.,"armored rear ramp opens before soldiers exit")
	_observe_car(s,carrier,Vector3(-10.,1.18,-6.75),Vector3(-1.76,.22,0))
	await frames(12)
	await capture("convoy-apc")
	_until(s,func():return carrier.state==carrier.State.PARKED,70)
	expect(patrol.doors_open<.01 and carrier.doors_open<.01 and carrier.released==3 and patrol.released==2,"all five troops dismount and both vehicles close")
	var soldiers: Array=carrier.squad
	s.detonate(carrier.target.position,.22,carrier.target,0)
	expect(carrier.hp==85 and carrier.target.live,"first direct blast leaves armored carrier damaged")
	s.detonate(carrier.target.position,.22,carrier.target,0)
	expect(carrier.hp==0 and not carrier.target.live and soldiers.all(func(u):return u.target.live),"destroying a parked carrier preserves dismounted troops")
	_observe_car(s,carrier,Vector3(-17.,3.17,-4.6))
	await frames(138)
	await capture("convoy-wreck")
	# Destroy both carriers en route. With air support also disabled we
	# can measure tank damage, miss distance and warning time in isolation.
	s.reset()
	s.body.position=beach
	s.hint_to=0.
	await frames(4)
	s.destroyed=10
	d.escalate()
	_approach(s)
	for u in d.units:
		if u.air:
			for j in 2:
				if u.target.live:s.detonate(u.target.position,.25,u.target,0)
	s.detonate(patrol.target.position,.3,patrol.target,4)
	expect(patrol.hp==78,"boost damage applies once to a response vehicle")
	s.detonate(patrol.target.position+Vector3.UP,3.,null,1)
	expect(patrol.hp<78 and patrol.hp>0,"area damage reaches the vehicle hull")
	for v in [patrol,carrier]:
		for j in 2:
			if v.target.live:s.detonate(v.target.position,.1,v.target,0)
	expect(not patrol.target.live and not carrier.target.live and patrol.target.collision_layer==0 and carrier.target.collision_layer==0,"both transports destructible while moving")
	_until(s,func():return tank.state==tank.State.PARKED,155)
	expect(tank.state==tank.State.PARKED and tank.fired==0 and d.hp==100,"tank stops before firing")
	expect(patrol.released==0 and carrier.released==0 and (patrol.squad+carrier.squad).all(func(u):return not u.target.live),"destroyed transports cannot release occupants")
	_observe_car(s,tank,Vector3(7.,1.4,-8.),Vector3(.36,.54,0))
	s.info=true
	await frames(5)
	await capture("convoy-tank")
	s.info=false
	s.body.position=beach
	await frames(3)
	_until(s,func():return tank.windup>0.,58)
	print("Tank ",tank.target.position," barrel ",tank.muzzle()," target ",tank.aim," warning ",tank.windup)
	expect(tank.windup>1.4 and tank.fired==0 and tank.aim.distance_to(beach+Vector3.UP*.957)<.12,"tank warns and aims at the hero")
	var locked: Vector3=tank.aim
	s.body.position+=Vector3.UP*11.
	await frames(2)
	_until(s,func():return tank.fired>0,40)
	expect(tank.aim==locked and d.rounds.any(func(r):return r.shell),"tank launches a non-homing shell")
	_combat_time(s,27)
	expect(d.hp==100 and d.rounds.is_empty(),"leaving the blast zone avoids shell damage")
	s.body.position=beach
	await frames(3)
	_until(s,func():return tank.fired==2,127)
	_combat_time(s,29)
	expect(tank.fired==2 and d.hp==68 and d.hit_from=="전차","direct tank impact subtracts 32 HP")
	expect(s.reaction.active(),"direct tank hit knocks the player down")
	_until(s,func():return tank.windup>0.,88)
	expect(tank.windup>0.,"tank begins a new firing cycle after reload")
	s.detonate(tank.target.position,.15,tank.target,0)
	s.detonate(tank.target.position,.15,tank.target,0)
	expect(tank.target.live and tank.hp==70,"tank armor withstands two close blasts")
	s.detonate(tank.target.position,.15,tank.target,0)
	expect(tank.state==tank.State.WRECKED and tank.hp==0 and tank.windup==0. and not tank.target.live,"tank destruction interrupts its next shot")
	s.reset()
	await frames(3)
	expect(d.vehicles.all(func(v):return not v.target.visible and not v.target.live and v.passengers.is_empty()) and d.rounds.is_empty(),"reset hides wrecks and clears all mounted passengers")

# A repeatable, silent gameplay reel. Each cut begins a fresh dispatch.
func convoy_preview(app) -> void:
	var s=app.sim
	var d=s.dispatch
	var patrol=d.vehicles[0]
	var carrier=d.vehicles[1]
	var tank=d.vehicles[2]
	var clips := out.path_join("convoy-frames")
	DirAccess.make_dir_recursive_absolute(clips)
	app.settings.hour=0
	app.settings.shake=false
	s.apply_settings()
	for i in 756:
		if i in [0,246,432]:
			s.reset()
			s.flying=true
			s.body.position=Vector3(-1680.,.02,419.)
			s.hint_to=0.
			d._deploy(1 if i==0 else 2,"112" if i==0 else "")
			_approach(s)
			if i==246:_combat_time(s,85)
			if i==432:
				_until(s,func():return tank.state==tank.State.PARKED,149)
				s.info=true
				s.power=1
		if i==108:_until(s,func():return patrol.state==patrol.State.UNLOADING,100)
		if i<108:
			_observe_car(s,patrol,Vector3(8.-i*.023,.79,-5.84),Vector3(.55,.07,0))
		elif i<246:
			_observe_car(s,patrol,Vector3(-4.9,.45,-5.49),Vector3(-.55,.09,0))
		elif i<432:
			_observe_car(s,carrier,Vector3(-10.74,1.06,-6.32),Vector3(-2.27,.16,0))
		else:
			# Isolate the tank's warning and projectile from other gunfire.
			for u in d.units:
				if u!=tank:
					u.windup=0.
					u.cooldown=1.
			var shift := smoothstep(523.,559.,float(i))
			s.body.position=tank.target.to_global(Vector3(7.1-7.65*shift,1.31+4.4*shift,-8.64))
			_face(s,tank.target.position+Vector3.UP*.27)
			if i>=590 and i%10==0 and tank.target.live:key(app,KEY_Z)
		await get_tree().physics_frame
		if i%2==0:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_jpg(clips.path_join("%04d.jpg"%(i/2)),.945)
		if i==244:expect(patrol.released==2,"replay police dismount")
		if i==430:expect(carrier.released==3,"replay infantry dismount")
		if i==586:expect(tank.fired==1,"replay tank shell launched")
	expect(tank.hp==0 and tank.state==tank.State.WRECKED,"replay beam destroys tank")
	print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
	get_tree().quit(0 if failed==0 else 1)

func run(app) -> void:
	headed=DisplayServer.get_name()!="headless"
	if headed:
		var resolution := get_window().size
		get_window().unresizable=true
		get_window().size=resolution
	var root := OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://")
	out=root.path_join("../.qa").simplify_path()
	if headed: DirAccess.make_dir_recursive_absolute(out)
	await frames(5)
	await capture("desktop-title")
	expect(app.audio.samples.has_all(["slide","siren","shot","hit","defeat","engine","lock","cannon"]) and app.audio.samples.boom.data.size()>40000,"synthesized audio")
	await menu(app,"settings")
	expect(app.ui.screen=="settings","open options")
	await frames(3)
	await capture("desktop-options")
	await menu(app,"third_person+")
	expect(app.settings.third_person,"select third person in settings")
	await menu(app,"third_person-")
	expect(not app.settings.third_person,"select first person in settings")
	await menu(app,"quality+")
	expect(app.settings.quality==2,"select high graphics")
	await menu(app,"quality-")
	await menu(app,"done")
	await menu(app,"play")
	expect(app.ui.screen=="loading","start from title")
	if app.ui.screen!="loading":
		get_tree().quit(1)
		return
	while app.ui.screen=="loading": await get_tree().process_frame
	var s=app.sim
	await frames(12)
	expect(s.city.houses.size()>18000,"city loaded")
	var zenith=s.city.houses.filter(func(o):return o.geo_id==60215)[0]
	expect(absf(zenith.full-299.9)<.03 and zenith.level_count==80 and zenith.footprint.size()>15,"Zenith GIS profile")
	expect(s.city.blocks.landmarks.get(str(zenith.map_id),"").contains("제니스"),"landmark labels")
	expect(s.city.nearest_road(Vector3(-1759,0,503))=="광안해변로","OSM street lookup")
	expect(s.city.houses.filter(func(o):return o.geo_id==17133)[0].height_source==1,"reject implausible height")
	expect(s.cast(Vector3(1097,400,-427),Vector3(1097,0,-427)).target==zenith,"register outline and Jolt rooftop agree")
	expect(s.city.streets.km>300. and s.city.decks.size()>170,"street network and bridge loaded")
	var skills_only := OS.get_cmdline_user_args().has("--skills")
	if skills_only or OS.get_cmdline_user_args().size()==1:await check_skills(app)
	if skills_only:
		print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
		get_tree().quit(0 if failed==0 else 1)
		return
	# Existing combat and camera scenarios start from a completed profile.
	app.settings.quests=PackedInt32Array([16,16,16,16])
	s.reset()
	s.select(0)
	s.message_to=0.
	await frames(12)
	if OS.get_cmdline_user_args().has("--buildings"):
		await check_buildings(app)
		print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
		get_tree().quit(0 if failed==0 else 1)
		return
	if headed and OS.get_cmdline_user_args().has("--convoy"):
		await convoy_preview(app)
		return
	if OS.get_cmdline_user_args().has("--impacts"):
		await check_flight(app)
		await check_impacts(app)
		await check_recovery(app)
		print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
		get_tree().quit(0 if failed==0 else 1)
		return
	if headed and OS.get_cmdline_user_args().has("--recovery-demo"):
		await recovery_preview(app)
		return
	if OS.get_cmdline_user_args().has("--recovery"):
		await check_recovery(app)
		print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
		get_tree().quit(0 if failed==0 else 1)
		return
	if OS.get_cmdline_user_args().has("--response"):
		await check_response(app)
		print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
		get_tree().quit(0 if failed==0 else 1)
		return
	if headed and OS.get_cmdline_user_args().has("--gallery"):
		await gallery(app)
		return
	if headed and OS.get_cmdline_user_args().has("--views"):
		await view_preview(app)
		return
	if headed and OS.get_cmdline_user_args().has("--crowd"):
		await crowd_preview(app)
		return
	if headed and OS.get_cmdline_user_args().has("--falls"):
		await fall_preview(app)
		return
	expect(not app.settings.third_person and not s.pilot.visible,"default first person")
	key(app,KEY_V)
	await frames(4)
	expect(s.camera.third_person and s.pilot.visible and s.camera.arm>3. and s.body.position.distance_to(s.START)<.01,"toggle third person during flight")
	key(app,KEY_V)
	await frames(2)
	expect(not s.camera.third_person and not s.pilot.visible,"toggle back to first person during flight")
	await check_graphics(app)
	await capture("desktop-view")
	s.yaw=-.03
	s.pitch=-.43
	await frames(3)
	print("First target ",s.hit.point)
	expect(s.hit.get("target")!=null,"aim at beachfront")
	key(app,KEY_I)
	expect(s.info,"map data overlay")
	await capture("desktop-info")
	key(app,KEY_I)
	click(app,Vector2.ZERO)
	await frames(65)
	expect(s.score>0,"projectile impact")
	s.body.position=Vector3(-1522,96,475)
	s.pitch=-.34
	var aim := InputEventMouseMotion.new()
	aim.relative=Vector2(-.425/.00208,0)
	app.handle_event(aim)
	await frames(3)
	print("Meteor location ",s.hit.point)
	key(app,KEY_3)
	key(app,KEY_Z)
	await frames(99)
	await capture("desktop-impact")
	var streaks: int=s.fx.embers.multimesh.visible_instance_count
	expect(streaks>0 and streaks<=s.fx.embers.LIMIT,"ballistic sparks are active within the budget")
	print("Meteor damage ",s.destroyed," level losses ",s.city.blocks.changed.size()," combo ",s.combo," damage sites ",s.city.blocks.damage.sites.size())
	expect(not s.city.blocks.changed.is_empty() and s.percent>0 and s.combo>1,"meteor causes structural failure and combo")
	expect(s.city.response.heat>0 and s.city.traffic.any(func(o): return o.panic>0),"traffic reacts to structural damage")
	expect(s.fx.ruins.slots.size()>=s.destroyed,"persistent debris")
	expect(s.fx.wrecks.size()>0 and s.fx.wrecks.size()<=88,"Jolt rubble budget")
	click(app,Vector2.ZERO,MOUSE_BUTTON_WHEEL_UP)
	click(app,Vector2.ZERO)
	await frames(3)
	expect(s.cooldown[1]>0,"heat beam")
	key(app,KEY_ESCAPE)
	var stamp: float=s.time
	await frames(7)
	expect(s.time==stamp,"pause stops simulation")
	await capture("desktop-pause")
	key(app,KEY_M)
	await frames(4)
	await capture("desktop-map")
	expect(app.ui.screen=="map" and (not headed or app.ui.zones.has("map_point")),"map opened by key")
	if headed and app.ui.zones.has("map_point"):
		var map: Rect2=app.ui.zones.map_point
		click(app,map.position+map.size*(Vector2(-513.61,802.52)/Vector2(5600,4300)+Vector2(.5,.5)))
	else:
		s.travel_pending=Vector2(-513.61,802.52)
		app.resume()
	expect(app.ui.screen=="game" and s.travel_pending.distance_to(Vector2(-513.61,802.52))<.1,"map navigation")
	key(app,KEY_F)
	await frames(116)
	print("Bridge position ",s.body.position)
	expect(absf(s.body.position.y-45)<.4,"walk on bridge")
	click(app,Vector2.ZERO,MOUSE_BUTTON_RIGHT)
	await frames(136)
	expect(s.swimming,"destroyed span drops player into water")
	key(app,KEY_F)
	s.travel_pending=Vector2(460,160)
	await frames(12)
	expect(absf(s.body.position.x-460)<1 and s.flying,"travel in flight")
	s.yaw=-.50
	s.pitch=.097
	key(app,KEY_T)
	expect(s.coast.hour==2,"night key")
	await frames(80)
	await capture("desktop-night")
	key(app,KEY_P)
	await menu(app,"reset")
	await menu(app,"rebuild")
	await frames(4)
	expect(s.percent==0 and s.score==0 and s.destroyed==0,"restore city")
	expect(s.city.response.heat==0 and not s.city.response.active and s.fx.ruins.slots.is_empty(),"reset alert and debris")
	expect(s.fx.embers.multimesh.visible_instance_count==0,"reset burning debris")
	expect(s.city.targets.all(func(o): return o.live and o.visible and o.collision_layer==o.layer),"all targets restored")
	key(app,KEY_T)
	await frames(28)
	await capture("desktop-day")
	key(app,KEY_F)
	await frames(163)
	print("Beach position ",s.body.position)
	expect(s.body.is_on_floor() and not s.swimming,"land on beach")
	await _recover(s)
	await capture("desktop-beach")
	key(app,KEY_SPACE)
	await frames(11)
	expect(s.body.position.y>.6,"jump")
	s.travel_pending=Vector2(-1765.97,532.36)
	await frames(7)
	s.yaw=-.34
	s.pitch=.017
	await frames(15)
	await capture("desktop-street")
	expect(s.body.is_on_floor() and s.body.position.y<3.,"walk on Gwanganhaebyeon-ro")
	key(app,KEY_V)
	await frames(5)
	expect(s.pilot.visible and s.body.is_on_floor() and not s.flying,"toggle third person while walking")
	key(app,KEY_V)
	await frames(2)
	s.travel_pending=Vector2(460,160)
	key(app,KEY_F)
	await frames(9)
	s.yaw=-.53
	s.pitch=.084
	await frames(10)
	await capture("desktop-marine")
	await check_flight(app)
	await check_people(app)
	await check_impacts(app)
	await check_recovery(app)
	await check_buildings(app)
	await check_response(app)
	key(app,KEY_ESCAPE)
	await menu(app,"title")
	var last: int=s.score
	await menu(app,"play")
	expect(app.ui.screen=="game" and app.sim==s and s.score==last,"return to title and continue")
	print("RESULT  %d/%d  failed=%d"%[checks-failed,checks,failed])
	get_tree().quit(0 if failed==0 else 1)
