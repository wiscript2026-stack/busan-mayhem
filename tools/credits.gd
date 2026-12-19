extends SceneTree

# Run with the same engine used to export the game, so notices match the build.
func _init() -> void:
	var dest := OS.get_cmdline_user_args()[0]
	var file := FileAccess.open(dest,FileAccess.WRITE)
	if not file:
		push_error("Cannot write "+dest)
		quit(1)
		return
	file.store_line("BUSAN MAYHEM  |  부산 대파괴")
	file.store_line("THIRD-PARTY NOTICES\n")
	file.store_line(FileAccess.get_file_as_string("res://art/GIS-NOTICES.txt"))
	file.store_line("Godot Engine "+Engine.get_version_info().string+"\n")
	file.store_line(Engine.get_license_text())
	file.store_line("\nBarlow Condensed\n")
	file.store_line(FileAccess.get_file_as_string("res://art/ofl-barlow.txt"))
	file.store_line("\nNoto Sans KR\n")
	file.store_line(FileAccess.get_file_as_string("res://art/ofl-kr.txt"))
	file.store_line("\nPoly Haven  |  CC0  |  https://polyhaven.com/license")
	for asset in ["kloofendal_48d_partly_cloudy_puresky","qwantani_sunset_puresky","asphalt_02","sand_01","concrete_wall_007"]:
		file.store_line("https://polyhaven.com/a/"+asset)
	file.store_line("\nGodot third-party components\n")
	for component in Engine.get_copyright_info():
		file.store_line(component.name)
		for part in component.parts:
			for owner in part.copyright:
				file.store_line("  "+owner)
			file.store_line("  "+part.license)
		file.store_line("")
	var terms := Engine.get_license_info()
	for name in terms:
		file.store_line("\n"+name+"\n")
		file.store_line(terms[name])
	file.close()
	quit()
