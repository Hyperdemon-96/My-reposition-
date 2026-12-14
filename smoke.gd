extends SceneTree
# Headless smoke test: menu -> world -> simulated play -> kills -> death -> restart
var frames := 0
var phase := 0
var world = null
var log_lines := []
func p(s): print("[TEST] ", s)

func _initialize():
    # load every script
    var dirs = ["res://scripts", "res://autoload"]
    var bad = 0
    for d in dirs:
        bad += _load_dir(d)
    p("script load failures: %d" % bad)
    for s in ["main_menu","world","player","enemy","pickup"]:
        var ps = load("res://scenes/%s.tscn" % s)
        p("scene %s loaded: %s" % [s, ps != null])
    change_scene_to_file("res://scenes/main_menu.tscn")

func _load_dir(d) -> int:
    var bad = 0
    for f in DirAccess.get_files_at(d):
        if f.ends_with(".gd"):
            var s = load(d + "/" + f)
            if s == null or not s.can_instantiate() and not (s as GDScript).is_abstract():
                p("FAIL load " + d + "/" + f); bad += 1
    for sub in DirAccess.get_directories_at(d):
        bad += _load_dir(d + "/" + sub)
    return bad

func _process(delta) -> bool:
    frames += 1
    if frames == 30 and phase == 0:
        p("menu scene: %s" % current_scene.name)
        # find and press start
        var btns = _find_buttons(current_scene)
        p("menu buttons: %s" % str(btns.map(func(b): return b.text)))
        for b in btns:
            if "NEW GAME" in b.text.to_upper():
                b.pressed.emit(); break
        phase = 1
    elif phase == 1 and frames > 40:
        world = current_scene
        p("scene now: %s" % world.name)
        if world.name != "World": 
            p("start button did not lead to world"); quit(1); return false
        phase = 2
        frames = 0
    elif phase == 2:
        var pl = world.player
        if frames == 1:
            p("player at %s hp=%s" % [str(pl.global_position), str(pl.get("health"))])
            Input.action_press("move_forward")
            Input.action_press("shoot")
        if frames == 200:
            p("t=%.1f score=%d dist=%.1f pos=%s" % [world.elapsed, world.score, world.distance_travelled, str(pl.global_position)])
            var en = get_nodes_in_group("enemies")
            p("enemies alive: %d" % en.size())
        if frames == 600:
            Input.action_release("shoot"); Input.action_release("move_forward")
            p("t=%.1f score=%d kills=%d pos=%s hp=%s" % [world.elapsed, world.score, world.kills, str(pl.global_position), str(pl.get("health"))])
            # test weapon switching / reload / dodge
            for a in ["weapon_2","weapon_3","weapon_4","reload","dodge","next_weapon","prev_weapon"]:
                Input.action_press(a); 
            phase = 3; frames = 0
    elif phase == 3:
        if frames == 5:
            for a in ["weapon_2","weapon_3","weapon_4","reload","dodge","next_weapon","prev_weapon"]:
                Input.action_release(a)
        if frames == 60:
            world.pause_game(); p("paused state=%s" % world.state)
        if frames == 70:
            world.resume_game(); p("resumed state=%s" % world.state)
        if frames == 80:
            var pl = world.player
            if pl.has_method("take_damage"):
                pl.take_damage(9999.0, pl.global_position + Vector3(0,0,-3))
            else:
                p("player has no take_damage")
            phase = 4; frames = 0
    elif phase == 4:
        if frames == 5: p("state after lethal damage: %s" % world.state)
        if frames > 400 and world.state == "dead":
            p("dead still after wait; time_scale=%s" % Engine.time_scale)
        if frames == 800:
            p("high score record: %s" % str(root.get_node("GameState").records))
            world.restart_run(); phase = 5; frames = 0
    elif phase == 5 and frames == 60:
        world = current_scene
        p("after restart scene=%s state=%s score=%d elapsed=%.2f" % [world.name, world.state, world.score, world.elapsed])
        phase = 6
        quit(0)
    return false

func _find_buttons(n, out=[]):
    if n is Button: out.append(n)
    for c in n.get_children(): _find_buttons(c, out)
    return out
