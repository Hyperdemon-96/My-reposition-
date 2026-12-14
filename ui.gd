extends SceneTree
var frames := 0
func p(s): print("[TEST] ", s)
func _initialize(): change_scene_to_file("res://scenes/main_menu.tscn")
func _btn(n, t):
    if n is Button and n.text == t: return n
    for c in n.get_children():
        var r = _btn(c, t)
        if r: return r
    return null
func _process(delta) -> bool:
    frames += 1
    var cs = current_scene
    if frames == 10:
        for t in ["Settings","Back","Statistics","Back"]:
            var b = _btn(cs, t); p("menu btn %s found=%s" % [t, str(b != null)])
            if b: b.pressed.emit()
        # settings controls
        var sl = []
        _sliders(cs, sl); p("sliders=%d" % sl.size())
        for s in sl: s.value = s.max_value
        for s in sl: s.value = s.min_value
        _btn(cs, "New Game").pressed.emit()
    if frames == 40:
        p("in world: %s" % current_scene.name)
        current_scene.pause_game(); 
    if frames == 45:
        p("pause state %s" % current_scene.state)
        var b = _btn(current_scene, "Resume"); p("resume btn %s" % str(b != null)); if b: b.pressed.emit()
    if frames == 50: p("state %s" % current_scene.state); current_scene.player.take_damage(9999.0, Vector3.ZERO)
    if frames == 60: p("dead state %s ts=%s" % [current_scene.state, str(Engine.time_scale)])
    if frames > 60 and frames < 2000 and current_scene.state == "dead" and Engine.time_scale == 0.0 and frames % 30 == 0 and not has_meta("r"):
        set_meta("r", true)
        var b = _btn(current_scene, "Restart Run"); p("restart btn %s" % str(b != null)); b.pressed.emit()
        set_meta("f", frames)
    if has_meta("r") and frames == get_meta("f") + 40:
        p("after restart: %s state=%s ts=%s score=%d" % [current_scene.name, current_scene.state, str(Engine.time_scale), current_scene.score])
        current_scene.player.take_damage(9999.0, Vector3.ZERO)
        set_meta("f2", frames)
    if has_meta("f2") and frames == get_meta("f2") + 600 :
        var b = _btn(current_scene, "Main Menu"); p("menu btn %s" % str(b != null)); if b: b.pressed.emit()
    if has_meta("f2") and frames == get_meta("f2") + 650:
        p("back at: %s" % current_scene.name); quit(0)
    if frames > 5000: p("TIMEOUT state=%s" % str(current_scene.name)); quit(1)
    return false
func _sliders(n, out):
    if n is Slider: out.append(n)
    for c in n.get_children(): _sliders(c, out)
