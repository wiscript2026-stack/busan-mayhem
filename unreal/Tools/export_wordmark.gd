extends SceneTree

# Render only the reusable Latin title layer directly from the original overlay.
class TitleState extends RefCounted:
    var settings := {"quests":[-1,-1,-1,-1],"best":0}

class Branding extends "res://ui/overlay.gd":
    func _draw() -> void:
        ratio=2.
        offset=Vector2.ZERO
        _headline()

func _initialize() -> void:
    export_art.call_deferred()

func export_art() -> void:
    var state := TitleState.new()
    var target := SubViewport.new()
    target.size=Vector2i(1600,780)
    target.transparent_bg=true
    target.disable_3d=true
    target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(target)
    var ui := Branding.new()
    target.add_child(ui)
    ui.setup(state)
    for frame in 4: await process_frame
    await RenderingServer.frame_post_draw
    quit(target.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]))
