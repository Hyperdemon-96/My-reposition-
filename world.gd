extends Node3D
## DEAD MILE - world / run controller.
## Owns run state (score, combo, timer, distance), wires player, terrain,
## spawn director and HUD together, and provides pooled-ish one-shot effects
## (tracers, impacts, explosions, floating text) for other systems.

const PLAYER_SCENE_PATH := "res://scenes/player.tscn"
const WORLD_SCENE_PATH := "res://scenes/world.tscn"
const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"

const COMBO_WINDOW_DEFAULT := 4.0
const HQ_START_KM := 14.2
const HQ_MIN_KM := 9.87
const SUPPLY_INTERVAL := 60.0
const DROP_CHANCE := 0.12
const SURVIVAL_POINTS_PER_SEC := 4.0
const DISTANCE_POINTS_PER_METRE := 1.5
# Kilometres of HQ progress per metre of new forward ground covered.
# Deliberately tiny: the HQ is a carrot, never a destination.
const HQ_KM_PER_METRE := 0.000045

var state: String = "playing" # "playing" / "paused" / "dead"
var score: int = 0
var elapsed: float = 0.0
var distance_travelled: float = 0.0
var kills: int = 0
var combo: int = 0
var best_combo: int = 0
var combo_multiplier: int = 1
var combo_timer: float = 0.0
var combo_window: float = COMBO_WINDOW_DEFAULT
var hq_distance_km: float = HQ_START_KM
var player = null

var _terrain = null
var _director = null
var _hud = null
var _env_data: Dictionary = {}

var _last_player_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false
var _furthest_z: float = 0.0
var _score_accrual: float = 0.0
var _supply_timer: float = 0.0
var _milestone_index: int = 0
var _death_started: bool = false
var _death_recorded: bool = false
var _effects: Array = []

var _impact_mesh: SphereMesh = null
var _tracer_mesh: BoxMesh = null
var _explosion_particle_mesh: SphereMesh = null

const TRACER_POOL_SIZE: int = 24
const IMPACT_POOL_SIZE: int = 16
var _tracer_pool: Array = []
var _impact_pool: Array = []
var _fx_pools_ready: bool = false

const MILESTONES: Array = [
    [60.0, "1 MINUTE DOWN. THE MILE NOTICES YOU."],
    [120.0, "2 MINUTES. THEY ARE FASTER NOW."],
    [300.0, "5 MINUTES. THE DARK ONES ARE COMING."],
    [600.0, "10 MINUTES. ELITES PROWL THE HIGHWAY."],
    [900.0, "15 MINUTES. YOU ARE THE LEGEND NOW."],
]


func _ready() -> void:
    Engine.time_scale = 1.0
    randomize()
    if not is_in_group("world"):
        add_to_group("world")
    GameState.ensure_input_actions()
    _ensure_fx_pools()

    var quality: int = int(GameState.get_setting("quality", 1))
    _env_data = EnvironmentBuilder.build(self, quality)
    apply_settings()

    _terrain = EndlessTerrain.new()
    add_child(_terrain)

    var player_scene = load(PLAYER_SCENE_PATH)
    if player_scene != null:
        player = player_scene.instantiate()
    if player != null:
        player.position = Vector3.ZERO
        player.rotation = Vector3.ZERO # yaw 0 faces -Z, down the highway
        add_child(player)
        if not player.is_in_group("player"):
            player.add_to_group("player")
        _last_player_pos = player.global_position
        _has_last_pos = true
        _furthest_z = player.global_position.z
        if player.has_signal("died") and not player.is_connected("died", Callable(self, "_on_player_died")):
            player.connect("died", Callable(self, "_on_player_died"))
        if player.has_signal("damaged") and not player.is_connected("damaged", Callable(self, "_on_player_damaged")):
            player.connect("damaged", Callable(self, "_on_player_damaged"))

    if _terrain != null and player != null:
        _terrain.setup(player)

    _director = SpawnDirector.new()
    add_child(_director)
    if _director.has_signal("enemy_killed") and not _director.is_connected("enemy_killed", Callable(self, "_on_enemy_killed")):
        _director.connect("enemy_killed", Callable(self, "_on_enemy_killed"))
    if player != null:
        _director.start_run(player)
        _director.elapsed = 0.0

    _hud = HUD.new()
    add_child(_hud)
    _hud.setup(self, player)

    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    AudioManager.start_wind()
    AudioManager.set_wind_level(0.45)

    if _hud != null:
        _hud.show_toast("HQ IS 14.2 KM NORTH. KEEP MOVING.", 4.0)
        _hud.show_toast("WASD MOVE - SHIFT SPRINT - SPACE DODGE - LMB FIRE - R RELOAD", 5.0)


func _process(delta: float) -> void:
    _update_effects(delta)
    if state != "playing":
        return

    elapsed += delta
    if _director != null and is_instance_valid(_director):
        _director.elapsed = elapsed

    _update_distance_and_hq()
    _update_score_accrual(delta)
    _update_combo(delta)
    _update_supply(delta)
    _update_milestones()


func apply_settings() -> void:
    var quality: int = clampi(int(GameState.get_setting("quality", 1)), 0, 2)
    var shadows: bool = bool(GameState.get_setting("shadows", true))
    EnvironmentBuilder.apply_quality(_env_data, quality, shadows)
    var viewport: Viewport = get_viewport()
    if viewport != null:
        viewport.msaa_3d = Viewport.MSAA_DISABLED if quality == 0 else Viewport.MSAA_2X
    if _terrain != null and is_instance_valid(_terrain) and _terrain.has_method("apply_quality"):
        _terrain.apply_quality(quality)


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("pause"):
        if state == "playing":
            pause_game()
            get_viewport().set_input_as_handled()
        elif state == "paused":
            resume_game()
            get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- run flow

func pause_game() -> void:
    if state != "playing":
        return
    state = "paused"
    Engine.time_scale = 0.0
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    if player != null and is_instance_valid(player):
        player.set_input_enabled(false)
    if _hud != null and is_instance_valid(_hud):
        _hud.show_pause(true)


func resume_game() -> void:
    if state != "paused":
        return
    state = "playing"
    Engine.time_scale = 1.0
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if player != null and is_instance_valid(player):
        player.set_input_enabled(true)
        # Fire lockout so the click that pressed Resume cannot discharge a
        # round. The contract has no dedicated method, so use one if the
        # player build provides it, else a same-named property if present.
        if player.has_method("set_fire_lockout"):
            player.call("set_fire_lockout", 0.25)
        elif "fire_lockout" in player:
            player.set("fire_lockout", 0.25)
    if _hud != null and is_instance_valid(_hud):
        _hud.show_pause(false)


func restart_run() -> void:
    Engine.time_scale = 1.0
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    var err: int = get_tree().reload_current_scene()
    if err != OK:
        get_tree().change_scene_to_file(WORLD_SCENE_PATH)


func go_to_main_menu() -> void:
    Engine.time_scale = 1.0
    AudioManager.stop_wind()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


# ---------------------------------------------------------------- scoring

func add_score(points: int, pos: Vector3, label_text: String = "") -> void:
    if points == 0:
        return
    score += points
    var text: String = "+%d" % points
    if label_text != "":
        text = "%s +%d" % [label_text, points]
    spawn_floating_text(pos + Vector3(0.0, 0.4, 0.0), text, Color(1.0, 0.78, 0.3))


func notify_hit(is_crit: bool) -> void:
    if _hud != null and is_instance_valid(_hud):
        _hud.show_hitmarker(is_crit)
    if is_crit:
        AudioManager.play("headshot")
    else:
        AudioManager.play("hitmarker")


func _on_enemy_killed(enemy) -> void:
    if enemy == null or not is_instance_valid(enemy):
        return
    # Capture everything now: the director may recycle the body into its
    # pool immediately after this signal returns.
    var pos: Vector3 = enemy.global_position
    var enemy_height: float = 1.8
    var height_value = enemy.get("height")
    if height_value != null:
        enemy_height = float(height_value)
    var enemy_type: String = str(enemy.get("enemy_type"))
    var base_points: int = int(enemy.get("score_value"))

    kills += 1
    combo += 1
    combo_timer = combo_window
    if combo > best_combo:
        best_combo = combo
    var old_multiplier: int = combo_multiplier
    combo_multiplier = mini(1 + int(combo / 8), 8)
    var points: int = base_points * combo_multiplier
    score += points

    spawn_floating_text(
        pos + Vector3(0.0, enemy_height + 0.25, 0.0),
        "+%d" % points,
        Color(1.0, 0.78, 0.3)
    )
    if combo_multiplier > old_multiplier:
        AudioManager.play("combo_up")
        spawn_floating_text(
            pos + Vector3(0.0, enemy_height + 0.75, 0.0),
            "x%d COMBO" % combo_multiplier,
            Color(1.0, 0.45, 0.2)
        )
        if _hud != null and is_instance_valid(_hud):
            _hud.show_toast("COMBO x%d" % combo_multiplier, 1.6)

    if _hud != null and is_instance_valid(_hud):
        _hud.show_hitmarker(true) # red kill-confirm flash

    var guaranteed: bool = enemy_type == "brute"
    if guaranteed or randf() < DROP_CHANCE:
        spawn_pickup(_choose_drop_kind(), pos)


func _choose_drop_kind() -> String:
    if player == null or not is_instance_valid(player):
        return "health" if randf() < 0.5 else "ammo"
    var health_frac: float = 1.0
    var max_health: float = float(player.get("max_health"))
    if max_health > 0.0:
        health_frac = float(player.get("health")) / max_health
    var need_health: bool = health_frac < 0.6
    var need_ammo: bool = false
    var weapons = player.get("weapons")
    if weapons is Array:
        for entry in weapons:
            if entry is Dictionary:
                var total: int = int(entry.get("mag", 0)) + int(entry.get("reserve", 0))
                var mag_size: int = int(entry.get("mag_size", 1))
                if total < mag_size * 2:
                    need_ammo = true
                    break
    if player.has_method("can_use_pickup"):
        if need_health and not bool(player.can_use_pickup("health")):
            need_health = false
        if need_ammo and not bool(player.can_use_pickup("ammo")):
            need_ammo = false
    if need_health and not need_ammo:
        return "health"
    if need_ammo and not need_health:
        return "ammo"
    if need_health and need_ammo:
        return "health" if health_frac < 0.35 else "ammo"
    return "health" if randf() < 0.5 else "ammo"


# ---------------------------------------------------------------- per-frame

func _update_distance_and_hq() -> void:
    if player == null or not is_instance_valid(player):
        return
    var pos: Vector3 = player.global_position
    if _has_last_pos:
        var step: Vector3 = pos - _last_player_pos
        step.y = 0.0
        var moved: float = step.length()
        # Ignore teleports / respawn snaps; real sprinting is well under this.
        if moved < 4.0:
            distance_travelled += moved
            _score_accrual += moved * DISTANCE_POINTS_PER_METRE
    _last_player_pos = pos
    _has_last_pos = true

    if pos.z < _furthest_z:
        var forward_gain: float = _furthest_z - pos.z
        _furthest_z = pos.z
        hq_distance_km = maxf(HQ_MIN_KM, hq_distance_km - forward_gain * HQ_KM_PER_METRE)


func _update_score_accrual(delta: float) -> void:
    _score_accrual += SURVIVAL_POINTS_PER_SEC * delta
    if _score_accrual >= 1.0:
        var whole: int = int(_score_accrual)
        _score_accrual -= float(whole)
        score += whole


func _update_combo(delta: float) -> void:
    if combo <= 0:
        return
    combo_timer -= delta
    if combo_timer <= 0.0:
        combo = 0
        combo_timer = 0.0
        combo_multiplier = 1


func _update_supply(delta: float) -> void:
    _supply_timer += delta
    if _supply_timer < SUPPLY_INTERVAL:
        return
    _supply_timer = 0.0
    if player == null or not is_instance_valid(player):
        return
    var forward: Vector3 = Vector3(0.0, 0.0, -1.0)
    if player.has_method("get_camera_forward"):
        forward = player.get_camera_forward()
        forward.y = 0.0
        if forward.length() < 0.1:
            forward = Vector3(0.0, 0.0, -1.0)
        else:
            forward = forward.normalized()
    var drop_pos: Vector3 = player.global_position + forward * 16.0
    spawn_pickup(_choose_drop_kind(), drop_pos)
    AudioManager.play("supply")
    if _hud != null and is_instance_valid(_hud):
        _hud.show_toast("SUPPLY DROP AHEAD", 3.0)


func _update_milestones() -> void:
    while _milestone_index < MILESTONES.size():
        var entry: Array = MILESTONES[_milestone_index]
        if elapsed < float(entry[0]):
            break
        _milestone_index += 1
        AudioManager.play("combo_up", -4.0)
        if _hud != null and is_instance_valid(_hud):
            _hud.show_toast(str(entry[1]), 4.0)


# ---------------------------------------------------------------- player events

func _on_player_damaged(_amount: float, from_pos: Vector3) -> void:
    if _hud != null and is_instance_valid(_hud):
        _hud.flash_damage()
        if _hud.has_method("show_damage_indicator"):
            _hud.call("show_damage_indicator", from_pos)


func _on_player_died() -> void:
    if _death_started:
        return
    _death_started = true
    state = "dead"
    combo = 0
    combo_multiplier = 1
    combo_timer = 0.0
    Engine.time_scale = 0.35
    if player != null and is_instance_valid(player):
        player.set_input_enabled(false)
    AudioManager.set_wind_level(0.2)

    var timer := Timer.new()
    timer.wait_time = 1.6
    timer.one_shot = true
    timer.ignore_time_scale = true
    timer.process_mode = Node.PROCESS_MODE_ALWAYS
    timer.timeout.connect(Callable(self, "_on_death_timer_timeout"))
    add_child(timer)
    timer.start()


func _on_death_timer_timeout() -> void:
    if _death_recorded:
        return
    _death_recorded = true
    var stats: Dictionary = {
        "score": score,
        "time": elapsed,
        "distance": distance_travelled,
        "kills": kills,
        "best_combo": best_combo,
    }
    var result: Dictionary = GameState.record_run(
        score, elapsed, distance_travelled, kills, best_combo
    )
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    if _hud != null and is_instance_valid(_hud):
        _hud.show_game_over(stats, result)
    # Freeze the world behind the panel; restart/menu reset time_scale.
    Engine.time_scale = 0.0


# ---------------------------------------------------------------- effects

func _ensure_fx_pools() -> void:
    if _fx_pools_ready:
        return
    _fx_pools_ready = true
    if _tracer_mesh == null:
        _tracer_mesh = BoxMesh.new()
        _tracer_mesh.size = Vector3(0.025, 0.025, 1.0)
    for i in range(TRACER_POOL_SIZE):
        var tracer := MeshInstance3D.new()
        tracer.mesh = _tracer_mesh
        tracer.set_surface_override_material(
            0, MeshFactory.material(Color(1.0, 0.82, 0.38), 0.85, 0.0, 2.6)
        )
        tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        tracer.visible = false
        add_child(tracer)
        _tracer_pool.append(tracer)
    for i in range(IMPACT_POOL_SIZE):
        var particles := CPUParticles3D.new()
        particles.one_shot = true
        particles.explosiveness = 0.92
        particles.randomness = 0.6
        particles.spread = 48.0
        particles.damping_min = 1.0
        particles.damping_max = 2.5
        particles.scale_amount_min = 0.7
        particles.scale_amount_max = 1.4
        particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
        particles.emission_sphere_radius = 0.05
        particles.mesh = _get_impact_mesh()
        particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        particles.local_coords = false
        particles.visible = false
        particles.emitting = false
        add_child(particles)
        _impact_pool.append(particles)


func _claim_pooled(pool: Array, kind: String):
    for node in pool:
        if node != null and is_instance_valid(node) and not node.visible:
            _forget_effect_entries(node as Node)
            return node
    # Recycle the oldest active effect of this kind. Remove its previous
    # lifetime record before the caller registers the new lifetime.
    var oldest: Node = null
    var oldest_ttl: float = 9999.0
    for entry in _effects:
        if str(entry.get("kind", "")) == kind:
            var n: Node = entry.get("node", null) as Node
            var ttl: float = float(entry.get("ttl", 0.0))
            if n != null and is_instance_valid(n) and ttl < oldest_ttl:
                oldest_ttl = ttl
                oldest = n
    if oldest != null:
        _forget_effect_entries(oldest)
    return oldest


func spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
    var length: float = from_pos.distance_to(to_pos)
    if length < 0.15:
        return
    _ensure_fx_pools()
    var mid: Vector3 = (from_pos + to_pos) * 0.5
    var tracer: MeshInstance3D = _claim_pooled(_tracer_pool, "tracer") as MeshInstance3D
    if tracer == null:
        return
    tracer.visible = true
    tracer.position = mid
    var direction: Vector3 = (to_pos - from_pos).normalized()
    var up: Vector3 = Vector3.UP
    if absf(direction.y) > 0.95:
        up = Vector3.RIGHT
    if tracer.is_inside_tree() and mid.distance_to(to_pos) > 0.01:
        tracer.look_at(to_pos, up)
    # Scale after look_at so the length stretch is never normalised away.
    tracer.scale = Vector3(1.0, 1.0, length)
    _push_effect({
        "node": tracer, "kind": "tracer", "ttl": 0.06, "life": 0.06,
        "length": length, "pooled": true,
    })


func spawn_impact(pos: Vector3, normal: Vector3, kind: String) -> void:
    _ensure_fx_pools()
    var color: Color = Color(0.45, 0.05, 0.05) # blood, dark red
    var velocity: float = 2.4
    var gravity: Vector3 = Vector3(0.0, -7.0, 0.0)
    var amount: int = 14
    if kind == "dust":
        color = Color(0.76, 0.62, 0.42)
        velocity = 1.6
        gravity = Vector3(0.0, -2.5, 0.0)
        amount = 10
    elif kind == "spark":
        color = Color(1.0, 0.8, 0.25)
        velocity = 4.2
        gravity = Vector3(0.0, -9.0, 0.0)
        amount = 12

    var particles: CPUParticles3D = _claim_pooled(_impact_pool, "particles") as CPUParticles3D
    if particles == null:
        return
    particles.position = pos
    particles.amount = amount
    particles.lifetime = 0.45
    particles.one_shot = true
    var dir: Vector3 = normal
    if dir.length() < 0.1:
        dir = Vector3.UP
    particles.direction = dir.normalized()
    particles.gravity = gravity
    particles.initial_velocity_min = velocity * 0.45
    particles.initial_velocity_max = velocity
    particles.color = color
    particles.visible = true
    particles.restart()
    particles.emitting = true
    _push_effect({"node": particles, "kind": "particles", "ttl": 0.75, "life": 0.75, "pooled": true})


func spawn_explosion(pos: Vector3) -> void:
    var root := Node3D.new()
    root.position = pos
    add_child(root)

    var sphere = MeshFactory.sphere(
        root, Vector3.ZERO, 1.0, Vector3(0.5, 0.5, 0.5),
        Color(1.0, 0.55, 0.18), Vector3.ZERO, 3.2, false
    )
    var sphere_mat: StandardMaterial3D = null
    if sphere != null:
        sphere_mat = MeshFactory.material(
            Color(1.0, 0.55, 0.18, 0.9), 0.4, 0.0, 3.2, true
        )
        sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        sphere.set_surface_override_material(0, sphere_mat)

    var particles := CPUParticles3D.new()
    particles.amount = 46
    particles.lifetime = 0.8
    particles.one_shot = true
    particles.explosiveness = 0.95
    particles.randomness = 0.7
    particles.direction = Vector3.UP
    particles.spread = 180.0
    particles.gravity = Vector3(0.0, -4.5, 0.0)
    particles.initial_velocity_min = 4.0
    particles.initial_velocity_max = 11.0
    particles.damping_min = 1.5
    particles.damping_max = 3.0
    particles.scale_amount_min = 0.8
    particles.scale_amount_max = 1.8
    particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
    particles.emission_sphere_radius = 0.4
    particles.mesh = _get_explosion_particle_mesh()
    particles.color = Color(1.0, 0.6, 0.2)
    particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(particles)
    particles.emitting = true

    var light := OmniLight3D.new()
    light.light_color = Color(1.0, 0.58, 0.22)
    light.light_energy = 4.5
    light.omni_range = 13.0
    light.shadow_enabled = false
    root.add_child(light)

    _push_effect({
        "node": root, "kind": "explosion", "ttl": 0.9, "life": 0.9,
        "sphere": sphere, "sphere_mat": sphere_mat, "light": light,
    })

    if player != null and is_instance_valid(player) and player.has_method("add_camera_shake"):
        var dist: float = player.global_position.distance_to(pos)
        if dist < 26.0:
            player.add_camera_shake(clampf(1.0 - dist / 26.0, 0.0, 1.0) * 0.55)


func spawn_floating_text(pos: Vector3, text: String, color: Color) -> void:
    if text == "":
        return
    var floating_count: int = 0
    for entry in _effects:
        if str(entry.get("kind", "")) == "floating":
            floating_count += 1
    if floating_count >= 24:
        return
    var label := Label3D.new()
    label.text = text
    label.font_size = 72
    label.pixel_size = 0.0045
    label.modulate = color
    label.outline_size = 10
    label.outline_modulate = Color(0.05, 0.03, 0.02, 0.95)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.no_depth_test = true
    label.shaded = false
    label.position = pos
    add_child(label)
    _push_effect({
        "node": label, "kind": "floating", "ttl": 1.05, "life": 1.05,
        "color": color,
    })


func spawn_pickup(kind: String, pos: Vector3) -> void:
    var pickup = Pickup.new()
    add_child(pickup)
    var spawn_pos: Vector3 = Vector3(pos.x, 0.65, pos.z)
    pickup.setup(kind, spawn_pos)


func _forget_effect_entries(node: Node) -> void:
    # A pooled node must have exactly one active lifetime record. Without
    # this cleanup, an older record can expire and hide a newly reused effect.
    var i: int = _effects.size() - 1
    while i >= 0:
        var entry: Dictionary = _effects[i]
        if entry.get("node") == node:
            _effects.remove_at(i)
        i -= 1


func _push_effect(entry: Dictionary) -> void:
    _effects.append(entry)


func _update_effects(delta: float) -> void:
    if delta <= 0.0 or _effects.is_empty():
        return
    var i: int = _effects.size() - 1
    while i >= 0:
        var entry: Dictionary = _effects[i]
        var node = entry.get("node")
        var ttl: float = float(entry.get("ttl", 0.0)) - delta
        entry["ttl"] = ttl
        var life: float = maxf(float(entry.get("life", 1.0)), 0.001)
        var ratio: float = clampf(ttl / life, 0.0, 1.0)
        var kind: String = str(entry.get("kind", ""))

        if node == null or not is_instance_valid(node) or ttl <= 0.0:
            if node != null and is_instance_valid(node):
                if bool(entry.get("pooled", false)):
                    node.visible = false
                    if node is CPUParticles3D:
                        (node as CPUParticles3D).emitting = false
                else:
                    node.queue_free()
            _effects.remove_at(i)
            i -= 1
            continue

        if kind == "tracer":
            var thin: float = maxf(ratio, 0.05)
            node.scale = Vector3(thin, thin, float(entry.get("length", 1.0)))
        elif kind == "floating":
            node.position += Vector3(0.0, 1.15 * delta, 0.0)
            var base_color: Color = entry.get("color", Color.WHITE)
            var alpha: float = 1.0
            if ratio < 0.4:
                alpha = ratio / 0.4
            base_color.a = alpha
            node.modulate = base_color
            var outline: Color = node.outline_modulate
            outline.a = 0.95 * alpha
            node.outline_modulate = outline
        elif kind == "explosion":
            var grown: float = lerpf(6.0, 0.5, ratio * ratio)
            var sphere = entry.get("sphere")
            if sphere != null and is_instance_valid(sphere):
                sphere.scale = Vector3(grown, grown, grown)
            var sphere_mat = entry.get("sphere_mat")
            if sphere_mat != null:
                var c: Color = sphere_mat.albedo_color
                c.a = 0.9 * ratio
                sphere_mat.albedo_color = c
            var light = entry.get("light")
            if light != null and is_instance_valid(light):
                light.light_energy = 4.5 * ratio * ratio
        _effects[i] = entry
        i -= 1


func _get_impact_mesh() -> SphereMesh:
    if _impact_mesh == null:
        _impact_mesh = SphereMesh.new()
        _impact_mesh.radius = 0.035
        _impact_mesh.height = 0.07
        _impact_mesh.radial_segments = 6
        _impact_mesh.rings = 4
    return _impact_mesh


func _get_explosion_particle_mesh() -> SphereMesh:
    if _explosion_particle_mesh == null:
        _explosion_particle_mesh = SphereMesh.new()
        _explosion_particle_mesh.radius = 0.07
        _explosion_particle_mesh.height = 0.14
        _explosion_particle_mesh.radial_segments = 6
        _explosion_particle_mesh.rings = 4
    return _explosion_particle_mesh
