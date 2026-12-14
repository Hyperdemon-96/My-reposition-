extends SceneTree
var frames := 0
var world; var pl; var e
func p(s): print("[TEST] ", s)
func _initialize(): change_scene_to_file("res://scenes/world.tscn")
func _process(delta) -> bool:
    frames += 1
    if frames == 20:
        world = current_scene; pl = world.player
        world._director.stop_run()
        var fwd = pl.get_camera_forward(); 
        var o = pl._camera.global_position
        p("cam pos %s fwd %s weapon %s" % [str(o), str(fwd), str(pl.current_weapon)])
        # enemy straight along the camera ray at ground-level hit height
        var flat = Vector3(fwd.x,0,fwd.z).normalized()
        e = world._director._spawn_one("brute", pl.global_position + flat*10.0)
        p("enemy hp %s" % str(e.health))
        p("mag before %s" % str(pl.weapons[pl.current_weapon].get("mag")))
        var ev = InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true
        Input.parse_input_event(ev)
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if frames == 40 + 0:
        pl.set("camera_pitch", 0.0)
    if frames == 200:
        var ev = InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = false
        Input.parse_input_event(ev)
        p("mag after %s ; enemy hp %s alive=%s kills=%d" % [str(pl.weapons[pl.current_weapon].get("mag")), str(e.health), str(e.alive), world.kills])
        quit(0)
    return false
