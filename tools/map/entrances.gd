extends SceneTree

# Snapshot the same shop bays, poles, benches and parasols as the game.
# Run before sidewalks.py when the street furniture or footprints change.
var doors := []
func _initialize() -> void:
	survey.call_deferred()

func survey() -> void:
	var coast := preload("res://game/coast.gd").new()
	root.add_child(coast)
	coast.setup()
	var city := preload("res://game/city.gd").new()
	root.add_child(city)
	city.shop_door.connect(func(id,at,n):doors.append([id,at.x,at.z,n.x,n.z]))
	city.create(coast)
	var props := []
	for o in city.props:
		var clearance := .42
		if o.size.x>3.:clearance=2.24
		elif o.size.x>2.:clearance=1.46 if o.size.y<1. else .81
		elif o.size.x>.4:clearance=.52
		props.append([o.start.x,o.start.z,clearance])
	var path := ProjectSettings.globalize_path("res://../.qa").simplify_path()
	DirAccess.make_dir_recursive_absolute(path)
	var f := FileAccess.open(path.path_join("street-layout.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"doors":doors,"props":props}))
	f.close()
	print("Doorways ",doors.size()," Obstacles ",props.size())
	quit()
