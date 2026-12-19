extends Node3D

const Sim = preload("res://game/simulation.gd")
const Audio = preload("res://game/sound.gd")
const Overlay = preload("res://ui/overlay.gd")
const SAVE := "user://settings.cfg"

var sim: Sim
var ui := Overlay.new()
var audio := Audio.new()
var settings := {"volume":55,"sensitivity":1.0,"quality":1,"hour":1,"minimap":true,"shake":true,"fullscreen":false,"third_person":false,"best":0,
	"quests":PackedInt32Array()}
var testing := false
var last_click := ""
var load_frames := 0

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	testing=OS.get_cmdline_user_args().has("--self-test")
	DisplayServer.window_set_title("BUSAN MAYHEM  |  부산 대파괴")
	if DisplayServer.get_name()!="headless": get_window().min_size=Vector2i(900,506)
	if not testing: _load_preferences()
	_window_mode()
	add_child(audio)
	audio.setup(testing or DisplayServer.get_name()=="headless")
	audio.loudness=settings.volume*.01
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	ui.setup(self)
	get_viewport().disable_3d=true
	ui.show_page("title")
	print("Busan Mayhem • ",RenderingServer.get_current_rendering_method()," • ",RenderingServer.get_video_adapter_name()," • ",ProjectSettings.get_setting("physics/3d/physics_engine"))
	if testing:
		var checks=preload("res://game/verification.gd").new()
		add_child(checks)
		checks.run(self)

func _load_preferences() -> void:
	var prefs := ConfigFile.new()
	if prefs.load(SAVE)!=OK: return
	for key in settings:
		var v=prefs.get_value("play",key,settings[key])
		if typeof(v)==typeof(settings[key]): settings[key]=v
	if settings.quests.is_empty():
		var legacy := {"walked":0.,"flown":0.,"contacts":PackedStringArray()}
		for key in legacy:
			var old=prefs.get_value("play",key,legacy[key])
			if typeof(old)==typeof(legacy[key]):legacy[key]=old
		Sim.Skills.new().setup(legacy)
		settings.quests=legacy.quests
	settings.quality=clampi(settings.quality,0,2)
	settings.hour=clampi(settings.hour,0,2)
	settings.sensitivity=clampf(settings.sensitivity,.2,2.)
	settings.volume=clampi(settings.volume,0,100)

func save() -> void:
	if testing: return
	if sim: settings.best=maxi(settings.best,sim.score)
	var prefs := ConfigFile.new()
	for key in settings: prefs.set_value("play",key,settings[key])
	prefs.save(SAVE)

func _window_mode() -> void:
	if testing: return
	get_window().mode=Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED

func _process(_delta: float) -> void:
	if ui.screen=="loading":
		load_frames+=1
		if load_frames==3:
			sim=Sim.new()
			add_child(sim)
			sim.setup(audio,settings,testing)
			sim.skills.checkpoint.connect(save)
			ui.sim=sim
			get_viewport().disable_3d=false
			get_tree().paused=true
		if load_frames>=7: resume()

func _physics_process(dt: float) -> void:
	if sim and ui.screen=="game" and not get_tree().paused:
		sim.tick(dt)
		if sim.dispatch.hp==0:
			pause("defeat")
			audio.play_fx("defeat",.92)

func begin() -> void:
	if sim:
		resume()
	else:
		ui.show_page("loading")
		load_frames=0

func resume() -> void:
	if not sim: return
	if sim.dispatch.hp==0:sim.reset()
	ui.show_page("game")
	get_viewport().disable_3d=false
	sim.clear_input()
	sim.hold_fire=true
	get_tree().paused=false
	if not testing: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	audio.play_fx("start",.43)

func pause(page := "pause") -> void:
	if not sim or ui.screen!="game": return
	get_tree().paused=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	sim.clear_input()
	audio.air(0)
	audio.helicopter(0)
	save()
	ui.show_page("defeat" if page=="defeat" else "pause")
	if page in ["map","skills"]:ui.show_page(page)

func back() -> void:
	if ui.screen=="game" and sim.talk.active:sim.talk.close(sim)
	elif ui.screen=="forget":ui.show_page("skills")
	elif ui.screen=="pause": resume()
	elif ui.screen in ["settings","controls","map","reset","skills"]:
		ui.show_page(ui.background)
	elif ui.screen=="game": pause()

func _adjust(key: String, direction: int) -> void:
	match key:
		"quality","hour":
			settings[key]=posmod(settings[key]+direction,3)
			if sim: sim.apply_settings()
		"sensitivity":
			settings.sensitivity=clampf(snappedf(settings.sensitivity+direction*.1,.1),.2,2.)
		"volume":
			settings.volume=clampi(settings.volume+direction*5,0,100)
			audio.loudness=settings.volume*.01
		"fullscreen","shake","minimap","third_person":
			settings[key]=not settings[key]
			if key=="fullscreen": _window_mode()
	save()

func action(id: String, at := Vector2.ZERO) -> void:
	if id.is_empty(): return
	audio.play_fx("ui")
	match id:
		"play": begin()
		"resume","retry": resume()
		"done","back","cancel": back()
		"reset","settings","controls","map","skills","forget": ui.show_page(id)
		"clear_skills":
			if sim.talk.active:sim.talk.close(sim)
			sim.skills.clear()
			sim.select(Sim.Skills.FIST)
			sim.clear_input()
			ui.show_page("skills")
		"map_point":
			var rect: Rect2=ui.zones.map_point
			var point := (at-rect.position)/rect.size
			sim.travel_pending=(point-Vector2(.5,.5))*Vector2(5600,4300)
			resume()
		"rebuild":
			sim.reset()
			resume()
		"title":
			save()
			get_viewport().disable_3d=true
			ui.show_page("title")
		"quit":
			save()
			get_tree().quit()
		_:
			if id.ends_with("+") or id.ends_with("-"):
				_adjust(id.left(-1),1 if id.ends_with("+") else -1)

func _input(event: InputEvent) -> void:
	if not testing: handle_event(event)

func handle_event(event: InputEvent) -> void:
	if ui.screen=="loading": return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int=event.physical_keycode if event.physical_keycode else event.keycode
		if code==KEY_F11: _adjust("fullscreen",1)
		elif code==KEY_ESCAPE: back()
		elif ui.screen=="defeat" and (code==KEY_R or (code in [KEY_ENTER,KEY_KP_ENTER] and ui.focus=="")):
			action("retry")
		elif ui.screen=="game":
			if sim.talk.active:
				match code:
					KEY_1,KEY_2:sim.talk.choose(sim,code-KEY_1)
					KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT:sim.talk.selected=1-sim.talk.selected
					KEY_G,KEY_ENTER,KEY_KP_ENTER:sim.talk.advance(sim)
					KEY_P:pause()
				return
			match code:
				KEY_G:
					if not sim.objectives.collect(sim):sim.talk.begin(sim)
				KEY_K:pause("skills")
				KEY_Q:sim.select(Sim.Skills.FIST)
				KEY_F: sim.change_flight()
				KEY_V:
					_adjust("third_person",1)
					sim.notify(sim.perspective()+" 시점",.82)
				KEY_1,KEY_2,KEY_3: sim.select(code-KEY_1)
				KEY_P: pause()
				KEY_M: pause("map")
				KEY_Z: sim.fire=true
				KEY_SPACE: sim.jump=true
				KEY_E: sim.request_wave()
				KEY_I: sim.info=not sim.info
				KEY_F8: ui.hide_hud=not ui.hide_hud
				KEY_H: sim.hint_to=sim.time+8.
				KEY_T:
					_adjust("hour",1)
					sim.notify(["낮","노을","밤"][settings.hour])
		else:
			match code:
				KEY_P:
					if ui.screen=="pause": resume()
				KEY_M:
					if ui.screen=="map": resume()
					elif ui.screen=="pause": ui.show_page("map")
				KEY_K:
					if ui.screen=="skills":resume()
					elif ui.screen=="pause":ui.show_page("skills")
				KEY_TAB,KEY_DOWN,KEY_RIGHT: ui.move_focus(1)
				KEY_UP,KEY_LEFT: ui.move_focus(-1)
				KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
					if ui.focus!="": action(ui.focus)
					elif ui.screen=="title": begin()
					elif ui.screen=="pause": resume()
					else: back()
	if event is InputEventMouseMotion:
		if ui.screen=="game":
			if not sim.talk.active:sim.look(event.relative.x,event.relative.y)
		else:
			ui.cursor=ui.local_mouse(event.position)
			ui.focus=""
	elif event is InputEventMouseButton:
		if ui.screen=="game":
			if sim.talk.active:return
			if event.pressed:
				match event.button_index:
					MOUSE_BUTTON_LEFT: sim.fire=true
					MOUSE_BUTTON_RIGHT: sim.request_wave()
					MOUSE_BUTTON_WHEEL_UP: sim.cycle(-1)
					MOUSE_BUTTON_WHEEL_DOWN: sim.cycle(1)
		elif event.button_index==MOUSE_BUTTON_LEFT:
			var p := ui.local_mouse(event.position)
			var id := ui.where(p)
			if event.pressed: last_click=id
			elif last_click==id:
				last_click=""
				action(id,p)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and not testing and is_node_ready():
		pause()
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready(): save()
