extends SceneTree
var frames := 0
var world
func p(s): print("[TEST] ", s)
func _initialize(): change_scene_to_file("res://scenes/world.tscn")
func _process(delta) -> bool:
    frames += 1
    if frames == 20: world = current_scene; world._director.stop_run()
    var pos = Vector3(0,0,-10)
    if frames == 30: p("tracer"); world.spawn_tracer(Vector3.ZERO, pos)
    if frames == 40: p("impact"); world.spawn_impact(pos, Vector3.UP, "ground")
    if frames == 50: p("impact enemy"); world.spawn_impact(pos, Vector3.UP, "enemy")
    if frames == 60: p("explosion"); world.spawn_explosion(pos)
    if frames == 80: p("text"); world.spawn_floating_text(pos, "X", Color.RED)
    if frames == 100: p("pickup h"); world.spawn_pickup("health", pos)
    if frames == 120: p("pickup a"); world.spawn_pickup("ammo", pos)
    if frames == 160: p("barrels etc done"); quit(0)
    return false
