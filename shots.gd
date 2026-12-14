extends SceneTree
var frames := 0
var phase := 0
func p(s): print("[TEST] ", s)
func shot(name):
    var img = root.get_viewport().get_texture().get_image()
    img.save_png("/tmp/claude-0/shot_%s.png" % name); p("saved " + name)
func _initialize(): change_scene_to_file("res://scenes/main_menu.tscn")
func _process(delta) -> bool:
    frames += 1
    if frames == 60: shot("menu")
    if frames == 61:
        var b = _btn(current_scene, "New Game"); b.pressed.emit()
    if frames == 120: shot("play1")
    if frames == 201:
        var k = InputEventKey.new(); k.physical_keycode = KEY_W; k.keycode = KEY_W; k.pressed = true; Input.parse_input_event(k)
    if frames == 240: shot("play2")
    if frames == 300:
        current_scene.player.take_damage(9999.0, Vector3(0,0,-5)) 
    if frames == 360: shot("dead")
    if frames == 365: quit(0)
    return false
func _btn(n, t):
    if n is Button and n.text == t: return n
    for c in n.get_children():
        var r = _btn(c, t)
        if r: return r
    return null
