extends SceneTree
var frames := 0
var phase := 0
var world = null
var pl = null
var results := {}
func p(s): print("[TEST] ", s)
func key(code, pressed):
    var e = InputEventKey.new(); e.physical_keycode = code; e.keycode = code; e.pressed = pressed
    Input.parse_input_event(e)
func mouse(btn, pressed):
    var e = InputEventMouseButton.new(); e.button_index = btn; e.pressed = pressed
    e.position = Vector2(640,360); e.global_position = e.position
    Input.parse_input_event(e)

func _initialize():
    change_scene_to_file("res://scenes/world.tscn")

func _process(delta) -> bool:
    frames += 1
    if phase == 0 and frames == 20:
        world = current_scene; pl = world.player
        p("world ok, weapons: %s" % str(pl.get("weapons") != null))
        key(KEY_W, true)
        phase = 1; frames = 0
    elif phase == 1 and frames == 240:
        key(KEY_W, false)
        p("moved to %s (should be z<0) dist=%.1f" % [str(pl.global_position), world.distance_travelled])
        results["move"] = pl.global_position.z < -1.0
        # sprint+dodge
        key(KEY_SHIFT, true); key(KEY_W, true)
        phase = 2; frames = 0
    elif phase == 2 and frames == 120:
        key(KEY_SHIFT, false); key(KEY_W, false)
        p("after sprint pos=%s" % str(pl.global_position))
        key(KEY_SPACE, true); phase = 3; frames = 0
    elif phase == 3 and frames == 3:
        key(KEY_SPACE, false)
        phase = 4; frames = 0
    elif phase == 4 and frames == 60:
        # place an enemy straight ahead of camera, test fire
        var dirv = pl.get_camera_forward(); dirv.y = 0; dirv = dirv.normalized()
        var d = world._director
        var e = d._spawn_one("walker", pl.global_position + dirv * 12.0)
        p("spawned enemy: %s alive=%s" % [str(e != null), str(e.get("alive") if e else null)])
        results["spawn"] = e != null
        world.set_meta("e", e)
        p("weapon ammo before: %s" % str(pl.get("ammo") if pl.get("ammo") != null else "n/a"))
        mouse(MOUSE_BUTTON_LEFT, true)
        phase = 5; frames = 0
    elif phase == 5 and frames == 180:
        mouse(MOUSE_BUTTON_LEFT, false)
        var e = world.get_meta("e")
        p("enemy valid=%s hp=%s kills=%d score=%d" % [str(is_instance_valid(e)), str(e.get("hp") if is_instance_valid(e) else "-"), world.kills, world.score])
        # direct damage pipeline test for each type
        var d = world._director
        for t in ["walker","runner","crawler","brute","stalker"]:
            var en = d._spawn_one(t, pl.global_position + Vector3(0,0,-20))
            if en == null: p("FAIL spawn " + t); continue
            en.take_damage(99999.0, en.global_position + Vector3(0,1,0), false, Vector3(0,0,-1))
        phase = 6; frames = 0
    elif phase == 6 and frames == 60:
        p("after forced kills: kills=%d score=%d combo=%d mult=%d" % [world.kills, world.score, world.combo, world.combo_multiplier])
        results["kills"] = world.kills >= 5
        # pickups
        world.spawn_pickup("health", pl.global_position + Vector3(0,0,-2))
        world.spawn_pickup("ammo", pl.global_position + Vector3(0,0,-2))
        world.spawn_explosion(pl.global_position + Vector3(0,0,-10))
        world.spawn_floating_text(pl.global_position, "TEST", Color.RED)
        phase = 7; frames = 0
    elif phase == 7 and frames == 60:
        # let enemies attack the player for a while (natural death)
        pl.set("health", 20.0)
        phase = 8; frames = 0
    elif phase == 8:
        if world.state == "dead" or frames > 3000:
            p("natural death: state=%s after %d frames, hp=%s" % [world.state, frames, str(pl.get("health"))])
            phase = 9; frames = 0
    elif phase == 9 and frames == 400:
        var hud = world._hud
        p("game over visible: %s" % str(hud.get("_game_over_root") if hud.get("_game_over_root") != null else "n/a"))
        p("RESULTS %s" % str(results))
        quit(0)
    return false
