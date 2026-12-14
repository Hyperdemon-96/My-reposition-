extends SceneTree
var frames := 0; var q := 0; var qs = [0,2]
func p(s): print("[TEST] ", s)
func _initialize():
    root.get_node("GameState").set_setting("quality", qs[0]); change_scene_to_file("res://scenes/world.tscn")
func _process(delta) -> bool:
    frames += 1
    if frames == 250:
        p("quality %d ran 250 frames, enemies=%d" % [qs[q], current_scene._director.alive_count()])
        q += 1
        if q >= qs.size():
            root.get_node("GameState").set_setting("quality", 1); quit(0); return false
        root.get_node("GameState").set_setting("quality", qs[q]); change_scene_to_file("res://scenes/world.tscn"); frames = 0
    return false
