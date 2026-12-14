class_name Enemy
extends CharacterBody3D

# One pooled demon. SpawnDirector owns instances, calls setup() to (re)spawn
# and recycles on returned_to_pool. Behaviour per type:
#   walker  - shambles, occasionally pauses, slow heavy swipe
#   runner  - screech telegraph, then a 1.7x burst when 8-20 m out
#   crawler - zigzags, leaps from ~3 m
#   brute   - knockback resistant, ground slam AoE with camera shake
#   stalker - freezes while observed, faster behind you, lunges
# Attacks are always windup -> strike (range re-checked) -> cooldown.

signal died(enemy)
signal returned_to_pool(enemy)

const STATS: Dictionary = {
    "walker": {"name": "Walker", "hp": 70.0, "speed": 2.2, "damage": 10.0, "score": 100, "height": 1.75, "radius": 0.34, "attack_range": 1.65, "windup": 0.55, "cooldown": 1.15, "turn": 2.6, "accel": 9.0, "stride": 2.3, "knock_resist": 0.75},
    "runner": {"name": "Runner", "hp": 55.0, "speed": 4.6, "damage": 12.0, "score": 250, "height": 1.8, "radius": 0.3, "attack_range": 1.7, "windup": 0.4, "cooldown": 0.85, "turn": 4.2, "accel": 15.0, "stride": 2.7, "knock_resist": 0.85},
    "crawler": {"name": "Crawler", "hp": 45.0, "speed": 3.6, "damage": 9.0, "score": 200, "height": 0.85, "radius": 0.38, "attack_range": 1.55, "windup": 0.38, "cooldown": 1.2, "turn": 4.6, "accel": 14.0, "stride": 3.6, "knock_resist": 0.9},
    "brute": {"name": "Brute", "hp": 650.0, "speed": 1.7, "damage": 26.0, "score": 500, "height": 2.9, "radius": 0.62, "attack_range": 2.7, "windup": 0.7, "cooldown": 1.8, "turn": 2.0, "accel": 6.0, "stride": 1.45, "knock_resist": 0.12},
    "stalker": {"name": "Stalker", "hp": 90.0, "speed": 3.4, "damage": 16.0, "score": 300, "height": 2.3, "radius": 0.3, "attack_range": 3.2, "windup": 0.45, "cooldown": 1.4, "turn": 5.0, "accel": 13.0, "stride": 1.9, "knock_resist": 0.65},
}

var enemy_type: String = "walker"
var display_name: String = "Walker"
var health: float = 70.0
var max_health: float = 70.0
var speed: float = 2.2
var damage: float = 10.0
var score_value: int = 100
var height: float = 1.75
var alive: bool = false
var active: bool = false
var elite: bool = false
var target: Node3D = null

var state: String = "inactive"
var model: EnemyModel = null

var _collision: CollisionShape3D = null
var _hp_label: Label3D = null
var _flash_material: StandardMaterial3D = null
var _warn_material: StandardMaterial3D = null
var _flash_meshes: Array = []
var _flash_originals: Array = []
var _flash_t: float = 0.0
var _warn_active: bool = false

var _phase: float = 0.0
var _seed: float = 0.0
var _speed_variation: float = 1.0
var _planar_vel: Vector3 = Vector3.ZERO
var _vy: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_speed: float = 0.0
var _frozen: bool = false
var _stun_t: float = 0.0
var _alive_time: float = 0.0

var _spawn_t: float = 0.0
var _dead_t: float = 0.0
var _died_emitted: bool = false
var _returned_emitted: bool = false

var _attack_cooldown: float = 0.0
var _windup_t: float = 0.0
var _windup_dur: float = 0.5
var _windup_amount: float = 0.0
var _recover_t: float = 0.0
var _attack_kind: String = "melee"
var _leap_t: float = 0.0
var _leap_hit_done: bool = false
var _leap_cooldown: float = 0.0

var _pause_t: float = 0.0
var _pause_cooldown: float = 3.0
var _burst_telegraph_t: float = 0.0
var _burst_t: float = 0.0
var _burst_cooldown: float = 2.0
var _growl_t: float = 3.0

var _separation: Vector3 = Vector3.ZERO
var _separation_t: float = 0.0
var _avoidance: Vector3 = Vector3.ZERO
var _avoidance_t: float = 0.0
var _avoid_side: float = 1.0


func _ready() -> void:
    add_to_group("enemies")
    collision_layer = 2
    collision_mask = 1 | 2 | 4
    floor_snap_length = 0.45
    floor_max_angle = deg_to_rad(50.0)
    safe_margin = 0.04
    _ensure_nodes()
    if not active:
        visible = false
        set_physics_process(false)
        set_process(false)


func _ensure_nodes() -> void:
    if _collision == null or not is_instance_valid(_collision):
        _collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
        if _collision == null:
            for child in get_children():
                if child is CollisionShape3D:
                    _collision = child
                    break
        if _collision == null:
            _collision = CollisionShape3D.new()
            _collision.name = "CollisionShape3D"
            add_child(_collision)
    if model == null or not is_instance_valid(model):
        model = get_node_or_null("Model") as EnemyModel
        if model == null:
            model = EnemyModel.new()
            model.name = "Model"
            add_child(model)
    if _hp_label == null or not is_instance_valid(_hp_label):
        _hp_label = get_node_or_null("HPLabel") as Label3D
        if _hp_label == null:
            _hp_label = Label3D.new()
            _hp_label.name = "HPLabel"
            _hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
            _hp_label.no_depth_test = false
            _hp_label.font_size = 72
            _hp_label.pixel_size = 0.0042
            _hp_label.outline_size = 14
            _hp_label.modulate = Color(1.0, 0.72, 0.35)
            _hp_label.outline_modulate = Color(0.08, 0.03, 0.02, 0.95)
            add_child(_hp_label)
        _hp_label.visible = false
    if _flash_material == null:
        _flash_material = StandardMaterial3D.new()
        _flash_material.albedo_color = Color(1.0, 0.28, 0.18)
        _flash_material.emission_enabled = true
        _flash_material.emission = Color(1.0, 0.16, 0.08)
        _flash_material.emission_energy_multiplier = 1.6
        _flash_material.roughness = 0.6
    if _warn_material == null:
        _warn_material = StandardMaterial3D.new()
        _warn_material.albedo_color = Color(1.0, 0.55, 0.12)
        _warn_material.emission_enabled = true
        _warn_material.emission = Color(1.0, 0.4, 0.05)
        _warn_material.emission_energy_multiplier = 1.1
        _warn_material.roughness = 0.55


func setup(p_type: String, pos: Vector3, p_target: Node3D, hp_scale: float, speed_scale: float, damage_scale: float, p_elite: bool) -> void:
    _ensure_nodes()
    if not STATS.has(p_type):
        p_type = "walker"
    var s: Dictionary = STATS[p_type]
    enemy_type = p_type
    display_name = str(s["name"])
    elite = p_elite
    target = p_target
    max_health = float(s["hp"]) * maxf(hp_scale, 0.1)
    health = max_health
    speed = float(s["speed"]) * maxf(speed_scale, 0.1)
    damage = float(s["damage"]) * maxf(damage_scale, 0.1)
    height = float(s["height"])
    score_value = int(s["score"])
    if elite:
        score_value = int(round(float(score_value) * 1.5))

    alive = true
    active = true
    state = "spawn"
    _spawn_t = 0.0
    _dead_t = 0.0
    _died_emitted = false
    _returned_emitted = false
    _phase = randf() * TAU
    _seed = randf() * 100.0
    _speed_variation = randf_range(0.9, 1.1)
    _planar_vel = Vector3.ZERO
    _vy = 0.0
    _knockback_vel = Vector3.ZERO
    velocity = Vector3.ZERO
    _current_speed = 0.0
    _frozen = false
    _stun_t = 0.0
    _alive_time = 0.0
    _attack_cooldown = randf_range(0.2, 0.6)
    _windup_t = 0.0
    _windup_amount = 0.0
    _recover_t = 0.0
    _attack_kind = "melee"
    _leap_t = 0.0
    _leap_hit_done = false
    _leap_cooldown = randf_range(0.5, 1.5)
    _pause_t = 0.0
    _pause_cooldown = randf_range(2.5, 5.5)
    _burst_telegraph_t = 0.0
    _burst_t = 0.0
    _burst_cooldown = randf_range(1.0, 2.5)
    _growl_t = randf_range(2.0, 7.0)
    _separation = Vector3.ZERO
    _separation_t = randf() * 0.15
    _avoidance = Vector3.ZERO
    _avoidance_t = randf() * 0.2
    _avoid_side = 1.0 if randf() < 0.5 else -1.0
    _flash_t = 0.0

    # Elite reads through sheer size (which also scales the emissive eyes).
    var body_scale: float = 1.15 if elite else 1.0
    scale = Vector3.ONE * body_scale

    if model.enemy_type != enemy_type or model.get_child_count() == 0:
        model.build(enemy_type)
        _collect_flash_meshes()
    elif _flash_meshes.is_empty():
        _collect_flash_meshes()
    _restore_flash()
    model.position = Vector3(0.0, -height, 0.0)
    model.rotation = Vector3.ZERO

    # Capsule sized to the type; duplicate the scene's shared shape first.
    var radius: float = float(s["radius"])
    if _collision.shape is CapsuleShape3D:
        var shape: CapsuleShape3D = (_collision.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
        shape.radius = radius
        shape.height = maxf(height, radius * 2.0 + 0.01)
        _collision.shape = shape
    else:
        var new_shape := CapsuleShape3D.new()
        new_shape.radius = radius
        new_shape.height = maxf(height, radius * 2.0 + 0.01)
        _collision.shape = new_shape
    _collision.position = Vector3(0.0, height * 0.5, 0.0)
    _collision.rotation = Vector3.ZERO
    _collision.disabled = true

    collision_layer = 2
    # No enemy-enemy or player push during rise; restore when fully spawned.
    collision_mask = 0
    if not is_in_group("enemies"):
        add_to_group("enemies")

    if is_inside_tree():
        global_position = pos
    else:
        position = pos
    _face_toward(_target_pos(), 1.0)

    _hp_label.visible = enemy_type == "brute"
    _hp_label.position = Vector3(0.0, height + 0.5, 0.0)
    _update_hp_label()

    visible = true
    set_process(true)
    set_physics_process(true)


func deactivate_for_pool() -> void:
    active = false
    alive = false
    state = "inactive"
    target = null
    velocity = Vector3.ZERO
    _planar_vel = Vector3.ZERO
    _knockback_vel = Vector3.ZERO
    _frozen = false
    _windup_amount = 0.0
    _restore_flash()
    if _hp_label != null and is_instance_valid(_hp_label):
        _hp_label.visible = false
    if _collision != null and is_instance_valid(_collision):
        _collision.set_deferred("disabled", true)
    set_deferred("collision_layer", 0)
    set_deferred("collision_mask", 0)
    visible = false
    set_physics_process(false)
    set_process(false)


# ---------------------------------------------------------------------------
# Damage / death
# ---------------------------------------------------------------------------

func take_damage(amount: float, hit_pos: Vector3, is_crit: bool, direction: Vector3, play_hit_sound: bool = true) -> void:
    if not active or not alive:
        return
    health -= maxf(amount, 0.0)
    _start_flash()
    _update_hp_label()
    if health <= 0.0:
        _die()
        return
    var s: Dictionary = STATS[enemy_type]
    var push_dir: Vector3 = direction
    push_dir.y = 0.0
    if push_dir.length_squared() < 0.001:
        push_dir = global_position - hit_pos
        push_dir.y = 0.0
    if push_dir.length_squared() > 0.001:
        push_dir = push_dir.normalized()
        var strength: float = (2.6 if is_crit else 1.7) * float(s["knock_resist"])
        _knockback_vel += push_dir * strength
        if _knockback_vel.length() > 6.0:
            _knockback_vel = _knockback_vel.normalized() * 6.0
    if is_crit:
        _stun_t = maxf(_stun_t, 0.12 if enemy_type == "brute" else 0.35)
        if enemy_type != "brute" and state == "windup":
            state = "chase"
            _windup_amount = 0.0
            _attack_cooldown = maxf(_attack_cooldown, 0.45)
    if play_hit_sound:
        AudioManager.play_3d("enemy_hit", global_position + Vector3.UP * height * 0.6, -15.0, randf_range(0.9, 1.12))


func _die() -> void:
    alive = false
    state = "dead"
    _dead_t = 0.0
    _frozen = false
    _windup_amount = 0.0
    _planar_vel = Vector3.ZERO
    velocity = Vector3.ZERO
    if _hp_label != null and is_instance_valid(_hp_label):
        _hp_label.visible = false
    if _collision != null and is_instance_valid(_collision):
        _collision.set_deferred("disabled", true)
    set_deferred("collision_layer", 0)
    set_deferred("collision_mask", 0)
    AudioManager.play_3d("enemy_die", global_position + Vector3.UP * height * 0.5, -7.0, randf_range(0.85, 1.05))
    if not _died_emitted:
        _died_emitted = true
        died.emit(self)


func _collect_flash_meshes() -> void:
    _flash_meshes.clear()
    _flash_originals.clear()
    if model == null:
        return
    var stack: Array = [model]
    while not stack.is_empty():
        var node: Node = stack.pop_back()
        if node is MeshInstance3D:
            _flash_meshes.append(node)
            _flash_originals.append((node as MeshInstance3D).material_override)
        for child in node.get_children():
            stack.append(child)


func _start_flash() -> void:
    if _flash_meshes.is_empty():
        _collect_flash_meshes()
    _flash_t = 0.09
    for mesh in _flash_meshes:
        if is_instance_valid(mesh):
            (mesh as MeshInstance3D).material_override = _flash_material


func _restore_flash() -> void:
    _flash_t = 0.0
    _warn_active = false
    for i in range(_flash_meshes.size()):
        var mesh: Variant = _flash_meshes[i]
        if is_instance_valid(mesh):
            (mesh as MeshInstance3D).material_override = _flash_originals[i]


func _apply_windup_warn(active: bool) -> void:
    if active == _warn_active:
        return
    if _flash_meshes.is_empty():
        _collect_flash_meshes()
    _warn_active = active
    if active:
        for mesh in _flash_meshes:
            if is_instance_valid(mesh):
                (mesh as MeshInstance3D).material_override = _warn_material
    else:
        for i in range(_flash_meshes.size()):
            var mesh: Variant = _flash_meshes[i]
            if is_instance_valid(mesh):
                (mesh as MeshInstance3D).material_override = _flash_originals[i]


func _update_hp_label() -> void:
    if _hp_label != null and is_instance_valid(_hp_label) and enemy_type == "brute":
        _hp_label.text = str(maxi(int(ceil(health)), 0))


# ---------------------------------------------------------------------------
# Per-frame visual update
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
    if not active:
        return
    if _flash_t > 0.0:
        _flash_t -= delta
        if _flash_t <= 0.0:
            _restore_flash()
    else:
        # Orange windup / runner telegraph tell (skipped while damage flash is active).
        var want_warn: bool = (state == "windup") or (_burst_telegraph_t > 0.0)
        if want_warn != _warn_active:
            _apply_windup_warn(want_warn)
    if model == null or not is_instance_valid(model):
        return
    var dead_amount: float = 0.0
    if state == "dead":
        _dead_t += delta
        dead_amount = clampf(_dead_t / 2.5, 0.0, 1.0)
        if _dead_t >= 2.5 and not _returned_emitted:
            _returned_emitted = true
            returned_to_pool.emit(self)
            # The director normally deactivates in its handler; this call is
            # idempotent and covers a missing/disconnected director.
            deactivate_for_pool()
            return
    var speed_factor: float = 0.0
    if speed > 0.01:
        speed_factor = clampf(_current_speed / speed, 0.0, 1.7)
    if _frozen:
        speed_factor = 0.0
    model.update_animation(delta, _phase, speed_factor, state, _windup_amount, dead_amount, _frozen)


# ---------------------------------------------------------------------------
# Movement and behaviour
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
    if not active:
        return
    if state == "dead":
        return
    if state == "spawn":
        _spawn_t += delta
        var k: float = clampf(_spawn_t / 0.8, 0.0, 1.0)
        var eased: float = 1.0 - pow(1.0 - k, 3.0)
        if model != null and is_instance_valid(model):
            model.position.y = -height * (1.0 - eased)
        if _collision != null and is_instance_valid(_collision):
            # Keep collision origin synced with rising model so hitbox matches visuals.
            _collision.position.y = height * 0.5 - height * (1.0 - eased)
        if k >= 1.0:
            state = "chase"
            if model != null and is_instance_valid(model):
                model.position.y = 0.0
            if _collision != null and is_instance_valid(_collision):
                _collision.position.y = height * 0.5
                _collision.set_deferred("disabled", false)
            set_deferred("collision_mask", 1 | 2 | 4)
        return

    _alive_time += delta
    var s: Dictionary = STATS[enemy_type]
    _attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
    _leap_cooldown = maxf(_leap_cooldown - delta, 0.0)
    _burst_cooldown = maxf(_burst_cooldown - delta, 0.0)
    _stun_t = maxf(_stun_t - delta, 0.0)

    var target_valid: bool = target != null and is_instance_valid(target)
    var target_alive: bool = target_valid
    if target_valid:
        var alive_value: Variant = target.get("alive")
        if alive_value != null:
            target_alive = bool(alive_value)
    var to_target: Vector3 = Vector3.ZERO
    var dist: float = 999.0
    var dir: Vector3 = -global_transform.basis.z
    dir.y = 0.0
    if target_valid:
        to_target = target.global_position - global_position
        to_target.y = 0.0
        dist = to_target.length()
        if dist > 0.001:
            dir = to_target / dist

    _update_stalker_freeze(dist)
    _update_growl(delta, dist)

    var desired: Vector3 = Vector3.ZERO
    var move_speed: float = speed * _speed_variation

    if _leap_t > 0.0:
        # Airborne leap/lunge: momentum carries, gravity pulls, contact hits.
        _leap_t -= delta
        desired = _planar_vel
        if target_alive and not _leap_hit_done and dist <= 1.45:
            _leap_hit_done = true
            _strike_player(dir, 1.0, 3.2)
        if _leap_t <= 0.0 and state == "leap":
            state = "recover"
            _recover_t = 0.35
    elif state == "windup":
        _windup_t += delta
        _windup_amount = clampf(_windup_t / maxf(_windup_dur, 0.01), 0.0, 1.0)
        if target_valid:
            _face_toward(target.global_position, float(s["turn"]) * 0.7 * delta)
        if _windup_t >= _windup_dur:
            _execute_strike(dir, dist, target_alive)
    elif state == "recover":
        _recover_t -= delta
        _windup_amount = clampf(_recover_t / 0.35, 0.0, 1.0) * 0.6
        if target_alive:
            desired = dir * move_speed * 0.25
        if _recover_t <= 0.0:
            state = "chase"
            _windup_amount = 0.0
    else:
        state = "chase"
        _windup_amount = maxf(_windup_amount - delta * 5.0, 0.0)
        if target_alive and not _frozen and _stun_t <= 0.0:
            move_speed = _behaviour_speed(delta, dist, move_speed)
            var steer_dir: Vector3 = dir
            if enemy_type == "crawler" and dist > 4.0:
                var perp := Vector3(-dir.z, 0.0, dir.x)
                steer_dir = (dir + perp * sin(_alive_time * 5.2 + _seed) * 0.55).normalized()
            desired = steer_dir * move_speed
            if dist <= float(s["attack_range"]) + 0.15:
                desired = Vector3.ZERO
            _maybe_start_attack(dist)
        elif _frozen:
            desired = Vector3.ZERO

    # Separation and obstacle steering (refreshed on staggered timers).
    _separation_t -= delta
    if _separation_t <= 0.0:
        _separation_t = 0.15
        _refresh_separation()
    _avoidance_t -= delta
    if _avoidance_t <= 0.0:
        _avoidance_t = 0.2
        _refresh_avoidance(dir)
    if state == "chase" and not _frozen and _stun_t <= 0.0:
        desired += _separation * move_speed * 0.85
        desired += _avoidance * move_speed * 0.8
        var max_desired: float = move_speed * 1.25
        if desired.length() > max_desired:
            desired = desired.normalized() * max_desired

    # Planar velocity smoothing; knockback rides on top and decays fast.
    var accel: float = float(s["accel"])
    if _leap_t > 0.0:
        accel = 1.5
    _planar_vel.x = move_toward(_planar_vel.x, desired.x, accel * delta)
    _planar_vel.z = move_toward(_planar_vel.z, desired.z, accel * delta)
    _planar_vel.y = 0.0
    _knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 14.0 * delta)

    if is_on_floor() and _vy <= 0.0:
        _vy = -2.0
    else:
        _vy -= 22.0 * delta
        _vy = maxf(_vy, -28.0)
    velocity = _planar_vel + _knockback_vel
    velocity.y = _vy
    move_and_slide()
    if is_on_floor() and _vy < 0.0:
        _vy = -2.0

    _current_speed = Vector2(_planar_vel.x, _planar_vel.z).length()
    if not _frozen:
        _phase += delta * _current_speed * float(s["stride"])

    # Face travel direction, or the target when close / winding up.
    if state != "windup":
        if _current_speed > 0.45:
            var travel := global_position + _planar_vel
            _face_toward(travel, float(s["turn"]) * delta)
        elif target_valid and dist < 6.0:
            _face_toward(target.global_position, float(s["turn"]) * delta)


func _behaviour_speed(delta: float, dist: float, move_speed: float) -> float:
    match enemy_type:
        "walker":
            # Occasional vacant pause, never while in striking distance.
            if _pause_t > 0.0:
                _pause_t -= delta
                return 0.0
            _pause_cooldown -= delta
            if _pause_cooldown <= 0.0 and dist > 3.0:
                _pause_t = randf_range(0.6, 1.1)
                _pause_cooldown = randf_range(3.5, 6.5)
                return 0.0
        "runner":
            if _burst_telegraph_t > 0.0:
                _burst_telegraph_t -= delta
                _windup_amount = 0.45
                if _burst_telegraph_t <= 0.0:
                    _burst_t = 1.2
                    _windup_amount = 0.0
                return move_speed * 0.35
            if _burst_t > 0.0:
                _burst_t -= delta
                if _burst_t <= 0.0:
                    _burst_cooldown = randf_range(3.5, 5.5)
                return move_speed * 1.7
            if _burst_cooldown <= 0.0 and dist >= 8.0 and dist <= 20.0:
                _burst_telegraph_t = 0.35
                AudioManager.play_3d("screech", global_position + Vector3.UP, -9.0, randf_range(0.95, 1.1))
                return move_speed * 0.35
        "stalker":
            # Much faster where the player cannot see it.
            var cam_forward: Vector3 = _player_camera_forward()
            if cam_forward.length_squared() > 0.001 and target != null and is_instance_valid(target):
                var to_self: Vector3 = global_position - target.global_position
                to_self.y = 0.0
                if to_self.length_squared() > 0.001:
                    var facing: float = cam_forward.dot(to_self.normalized())
                    if facing < -0.15:
                        return move_speed * 1.5
                    if facing < 0.45:
                        return move_speed * 1.18
    return move_speed


func _update_stalker_freeze(dist: float) -> void:
    if enemy_type != "stalker" or state == "windup" or state == "leap":
        _frozen = false
        return
    if target == null or not is_instance_valid(target) or dist > 30.0 or dist <= 2.2:
        _frozen = false
        return
    var cam_forward: Vector3 = _player_camera_forward()
    if cam_forward.length_squared() < 0.001:
        _frozen = false
        return
    var to_self: Vector3 = global_position - target.global_position
    to_self.y = 0.0
    if to_self.length_squared() < 0.001:
        _frozen = false
        return
    _frozen = cam_forward.dot(to_self.normalized()) > 0.86


func _maybe_start_attack(dist: float) -> void:
    if _attack_cooldown > 0.0 or _frozen or _stun_t > 0.0:
        return
    if _burst_telegraph_t > 0.0:
        return
    var s: Dictionary = STATS[enemy_type]
    var kind: String = "melee"
    var in_range: bool = false
    if enemy_type == "crawler" and dist >= 1.6 and dist <= 3.4 and _leap_cooldown <= 0.0:
        kind = "leap"
        in_range = true
    elif enemy_type == "stalker" and dist <= float(s["attack_range"]):
        kind = "lunge"
        in_range = true
    elif enemy_type == "brute" and dist <= float(s["attack_range"]):
        kind = "slam"
        in_range = true
    elif dist <= float(s["attack_range"]):
        in_range = true
    if not in_range:
        return
    _attack_kind = kind
    _windup_dur = float(s["windup"])
    _windup_t = 0.0
    _windup_amount = 0.0
    _burst_t = 0.0
    state = "windup"
    if enemy_type == "brute":
        AudioManager.play_3d("brute_roar", global_position + Vector3.UP * 2.0, -10.0, randf_range(0.9, 1.0))
    elif enemy_type == "stalker":
        AudioManager.play_3d("screech", global_position + Vector3.UP * 1.8, -14.0, randf_range(0.8, 0.92))


func _execute_strike(dir: Vector3, dist: float, target_alive: bool) -> void:
    var s: Dictionary = STATS[enemy_type]
    _attack_cooldown = float(s["cooldown"]) + randf_range(0.0, 0.25)
    state = "recover"
    _recover_t = 0.4
    if not target_alive:
        return
    match _attack_kind:
        "slam":
            AudioManager.play_3d("explosion", global_position + Vector3.UP * 0.4, -13.0, 0.55)
            AudioManager.play_3d("brute_roar", global_position + Vector3.UP * 2.0, -12.0, 0.85)
            if dist <= 3.4:
                var falloff: float = 1.0 if dist <= 2.2 else 0.7
                _strike_player(dir, falloff, 6.5)
            if target != null and is_instance_valid(target) and target.has_method("add_camera_shake") and dist < 7.0:
                target.call("add_camera_shake", 0.55 * clampf(1.0 - dist / 7.0, 0.0, 1.0))
            _recover_t = 0.85
        "leap":
            _leap_cooldown = randf_range(2.2, 3.2)
            _leap_t = 0.5
            _leap_hit_done = false
            state = "leap"
            _planar_vel = dir * 7.5
            _vy = 3.4
            AudioManager.play_3d("screech", global_position + Vector3.UP * 0.5, -13.0, randf_range(1.1, 1.25))
        "lunge":
            _leap_t = 0.38
            _leap_hit_done = false
            state = "leap"
            _planar_vel = dir * 8.5
            _vy = 1.6
        _:
            if dist <= float(s["attack_range"]) + 0.7:
                _strike_player(dir, 1.0, 3.4 if enemy_type == "walker" else 2.6)


func _strike_player(dir: Vector3, damage_scale: float, knockback_strength: float) -> void:
    if target == null or not is_instance_valid(target):
        return
    if not target.has_method("take_damage"):
        return
    var knockback: Vector3 = dir * knockback_strength + Vector3.UP * 1.2
    target.call("take_damage", damage * damage_scale, global_position, knockback)


func _update_growl(delta: float, dist: float) -> void:
    _growl_t -= delta
    if _growl_t > 0.0:
        return
    _growl_t = randf_range(4.0, 10.0)
    if dist > 26.0 or _frozen:
        return
    # Probability cap so a full horde never becomes a wall of growls.
    if randf() > 0.45:
        return
    var sound: String = "growl"
    if enemy_type == "runner" or enemy_type == "stalker":
        sound = "screech"
    elif enemy_type == "brute":
        sound = "brute_roar"
    var volume: float = clampf(-6.0 - dist * 0.45, -19.0, -6.0)
    AudioManager.play_3d(sound, global_position + Vector3.UP * height * 0.7, volume, randf_range(0.85, 1.15))


func _refresh_separation() -> void:
    _separation = Vector3.ZERO
    if not is_inside_tree():
        return
    var my_radius: float = float(STATS[enemy_type]["radius"])
    for other in get_tree().get_nodes_in_group("enemies"):
        if other == self or not is_instance_valid(other):
            continue
        if not bool(other.get("active")) or not bool(other.get("alive")):
            continue
        var offset: Vector3 = global_position - (other as Node3D).global_position
        offset.y = 0.0
        var combined: float = my_radius + 0.55
        var d2: float = offset.length_squared()
        if d2 > combined * combined or d2 < 0.0001:
            continue
        var d: float = sqrt(d2)
        _separation += (offset / d) * (1.0 - d / combined)
    if _separation.length() > 1.0:
        _separation = _separation.normalized()


func _refresh_avoidance(dir: Vector3) -> void:
    _avoidance = Vector3.ZERO
    if state != "chase" or not is_inside_tree():
        return
    var reach: float = 3.0 if enemy_type == "brute" else 2.2
    var from: Vector3 = global_position + Vector3.UP * maxf(height * 0.55, 0.4)
    var to: Vector3 = from + dir * reach
    var query := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
    var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return
    var normal: Vector3 = hit.get("normal", Vector3.ZERO)
    normal.y = 0.0
    var perp := Vector3(-dir.z, 0.0, dir.x)
    # Steer toward whichever side the surface normal already pushes us.
    var side: float = _avoid_side
    if absf(normal.dot(perp)) > 0.15:
        side = signf(normal.dot(perp))
    _avoidance = (perp * side + normal * 0.55)
    if _avoidance.length_squared() > 0.001:
        _avoidance = _avoidance.normalized()


func _player_camera_forward() -> Vector3:
    if target == null or not is_instance_valid(target):
        return Vector3.ZERO
    var forward: Vector3 = Vector3.ZERO
    if target.has_method("get_camera_forward"):
        forward = target.call("get_camera_forward")
    else:
        forward = -target.global_transform.basis.z
    forward.y = 0.0
    if forward.length_squared() < 0.001:
        return Vector3.ZERO
    return forward.normalized()


func _target_pos() -> Vector3:
    if target != null and is_instance_valid(target):
        return target.global_position
    return global_position - global_transform.basis.z


func _face_toward(world_pos: Vector3, max_step: float) -> void:
    var offset: Vector3 = world_pos - global_position
    offset.y = 0.0
    if offset.length_squared() < 0.001:
        return
    # Model forward is -Z.
    var desired_yaw: float = atan2(-offset.x, -offset.z)
    if max_step >= 1.0:
        rotation.y = desired_yaw
    else:
        rotation.y += clampf(angle_difference(rotation.y, desired_yaw), -max_step, max_step)
