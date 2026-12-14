class_name SpawnDirector
extends Node3D

# Owns every Enemy instance: per-type pools, formation spawning inside one
# sector relative to the player's view (front-weighted, sides, rare small
# group behind - never a full surround), and the difficulty ramp.
#   0-2 min   walkers only, gentle density
#   2 min+    runners join, charge formations unlock
#   5 min+    crawlers, brutes (with escorts) and stalkers join
#   10 min+   elite chance, caps and density keep rising (bounded)

signal enemy_killed(enemy)

const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy.tscn")
const TYPES: Array = ["walker", "runner", "crawler", "brute", "stalker"]

var elapsed: float = 0.0
var active: bool = false
var target: Node3D = null

var _pools: Dictionary = {}
var _active_enemies: Array = []
var _spawn_timer: float = 1.0
var _initial_spawn_done: bool = false
var _housekeeping_t: float = 0.0


func _ready() -> void:
    for type_name in TYPES:
        _pools[type_name] = []


func start_run(p_target: Node3D) -> void:
    target = p_target
    elapsed = 0.0
    active = true
    _initial_spawn_done = false
    _spawn_timer = 0.9
    _housekeeping_t = 0.0
    # A restarted run on the same director starts from a clean field.
    for enemy in _active_enemies.duplicate():
        if is_instance_valid(enemy):
            _recycle(enemy)
    _active_enemies.clear()


func stop_run() -> void:
    active = false


func alive_count() -> int:
    var count: int = 0
    for enemy in _active_enemies:
        if is_instance_valid(enemy) and bool(enemy.get("active")) and bool(enemy.get("alive")):
            count += 1
    return count


func _process(delta: float) -> void:
    if not active:
        return
    if target == null or not is_instance_valid(target):
        return
    elapsed += delta
    _housekeeping_t -= delta
    if _housekeeping_t <= 0.0:
        _housekeeping_t = 1.0
        _housekeeping()
    _spawn_timer -= delta
    if _spawn_timer > 0.0:
        return
    var cap: int = _current_cap()
    var alive: int = alive_count()
    if alive >= cap:
        _spawn_timer = 0.4
        return
    var batch: int = mini(_batch_size(), cap - alive)
    _spawn_formation(batch)
    _spawn_timer = _spawn_interval() * randf_range(0.85, 1.15)


# ---------------------------------------------------------------------------
# Difficulty curves
# ---------------------------------------------------------------------------

func _current_cap() -> int:
    var cap: float
    if elapsed < 60.0:
        cap = 6.0 + elapsed / 60.0 * 4.0
    elif elapsed < 120.0:
        cap = 10.0 + (elapsed - 60.0) / 60.0 * 4.0
    elif elapsed < 300.0:
        cap = 14.0 + (elapsed - 120.0) / 180.0 * 8.0
    elif elapsed < 600.0:
        cap = 22.0 + (elapsed - 300.0) / 300.0 * 8.0
    else:
        cap = 30.0 + minf((elapsed - 600.0) / 60.0, 8.0)
    if int(GameState.get_setting("quality", 1)) <= 0:
        cap *= 0.72
    return maxi(int(cap), 4)


func _spawn_interval() -> float:
    return clampf(4.6 - elapsed * 0.0045, 1.7, 4.6)


func _batch_size() -> int:
    var batch: int = 2 + int(elapsed / 90.0) + (1 if randf() < 0.4 else 0)
    return clampi(batch, 2, 7)


func _hp_scale() -> float:
    var scale: float = 1.0 + minf(elapsed / 600.0, 1.0) * 0.55
    if elapsed > 600.0:
        scale += minf((elapsed - 600.0) / 600.0, 1.0) * 0.35
    return scale


func _speed_scale() -> float:
    return 1.0 + minf(elapsed / 900.0, 1.0) * 0.18


func _damage_scale() -> float:
    return 1.0 + minf(elapsed / 900.0, 1.0) * 0.35


func _elite_chance(type_name: String) -> float:
    if elapsed < 600.0:
        return 0.0
    var chance: float = minf(0.04 + (elapsed - 600.0) / 600.0 * 0.08, 0.12)
    if type_name == "brute":
        chance *= 0.5
    return chance


func _type_weights() -> Dictionary:
    var weights: Dictionary = {"walker": 100.0, "runner": 0.0, "crawler": 0.0, "brute": 0.0, "stalker": 0.0}
    if elapsed >= 120.0:
        weights["runner"] = lerpf(18.0, 45.0, clampf((elapsed - 120.0) / 240.0, 0.0, 1.0))
        weights["walker"] = 88.0
    if elapsed >= 300.0:
        var ramp: float = clampf((elapsed - 300.0) / 240.0, 0.0, 1.0)
        weights["crawler"] = lerpf(14.0, 30.0, ramp)
        weights["stalker"] = lerpf(8.0, 18.0, ramp)
        weights["brute"] = lerpf(4.0, 7.0, ramp)
        weights["walker"] = 72.0
    return weights


func _roll_type(weights: Dictionary) -> String:
    var total: float = 0.0
    for type_name in TYPES:
        total += float(weights.get(type_name, 0.0))
    if total <= 0.0:
        return "walker"
    var roll: float = randf() * total
    for type_name in TYPES:
        roll -= float(weights.get(type_name, 0.0))
        if roll <= 0.0:
            return str(type_name)
    return "walker"


func _count_active_type(type_name: String) -> int:
    var count: int = 0
    for enemy in _active_enemies:
        if is_instance_valid(enemy) and bool(enemy.get("active")) and bool(enemy.get("alive")):
            if str(enemy.get("enemy_type")) == type_name:
                count += 1
    return count


# ---------------------------------------------------------------------------
# Formation spawning
# ---------------------------------------------------------------------------

func _player_forward() -> Vector3:
    var forward: Vector3 = Vector3(0.0, 0.0, -1.0)
    if target != null and is_instance_valid(target):
        if target.has_method("get_camera_forward"):
            forward = target.call("get_camera_forward")
        else:
            forward = -target.global_transform.basis.z
    forward.y = 0.0
    if forward.length_squared() < 0.001:
        return Vector3(0.0, 0.0, -1.0)
    return forward.normalized()


func _sector_angle() -> float:
    # Offset from the player's view direction. Front-weighted; the rare
    # behind sector is handled by shrinking the batch in _spawn_formation.
    var roll: float = randf()
    if roll < 0.55:
        return deg_to_rad(randf_range(-50.0, 50.0))
    if roll < 0.85:
        var side: float = 1.0 if randf() < 0.5 else -1.0
        return side * deg_to_rad(randf_range(55.0, 115.0))
    var behind_side: float = 1.0 if randf() < 0.5 else -1.0
    return behind_side * deg_to_rad(randf_range(130.0, 172.0))


func _spawn_formation(batch: int) -> void:
    if batch <= 0 or target == null or not is_instance_valid(target):
        return
    var forward: Vector3 = _player_forward()
    var player_pos: Vector3 = target.global_position
    player_pos.y = 0.0

    if not _initial_spawn_done:
        _initial_spawn_done = true
        var angle: float = deg_to_rad(randf_range(-18.0, 18.0))
        var dir: Vector3 = forward.rotated(Vector3.UP, angle)
        var perp := Vector3(-dir.z, 0.0, dir.x)
        for i in range(3):
            var lateral: float = (float(i) - 1.0) * 2.6
            var pos: Vector3 = player_pos + dir * randf_range(30.0, 36.0) + perp * lateral
            _spawn_one("walker", _clamp_spawn_pos(pos, player_pos))
        return

    var base_angle: float = _sector_angle()
    var behind: bool = absf(base_angle) > deg_to_rad(125.0)
    if behind:
        batch = mini(batch, 3)
    var base_dir: Vector3 = forward.rotated(Vector3.UP, base_angle)
    var base_perp := Vector3(-base_dir.z, 0.0, base_dir.x)
    var centre_dist: float = randf_range(34.0, 52.0)

    # Pick a pattern the current timeline allows.
    var pattern: String = "line"
    var roll: float = randf()
    var brute_ready: bool = elapsed >= 300.0 and _count_active_type("brute") < (3 if elapsed >= 600.0 else 2)
    if brute_ready and batch >= 3 and not behind and roll < 0.16:
        pattern = "brute_escort"
    elif elapsed >= 120.0 and batch >= 3 and not behind and roll < 0.38:
        pattern = "runner_charge"
    elif batch >= 4 and not behind and roll < 0.55:
        pattern = "pincer"
    elif roll < 0.75:
        pattern = "arc"
    elif roll < 0.9:
        pattern = "cluster"

    var weights: Dictionary = _type_weights()
    var slots: Array = []
    match pattern:
        "brute_escort":
            slots.append({"type": "brute", "pos": player_pos + base_dir * centre_dist})
            for i in range(batch - 1):
                var side: float = -1.0 if i % 2 == 0 else 1.0
                var rank: float = float(i / 2) + 1.0
                var escort_type: String = "runner" if elapsed >= 120.0 and randf() < 0.4 else "walker"
                var pos: Vector3 = player_pos + base_dir * (centre_dist + randf_range(-2.0, 3.0)) + base_perp * side * (2.6 * rank)
                slots.append({"type": escort_type, "pos": pos})
        "runner_charge":
            var runners: int = maxi(int(ceil(float(batch) * 0.45)), 1)
            for i in range(batch):
                var lateral: float = (float(i) - float(batch - 1) * 0.5) * 2.3
                if i < runners:
                    var pos_r: Vector3 = player_pos + base_dir * centre_dist + base_perp * lateral
                    slots.append({"type": "runner", "pos": pos_r})
                else:
                    # Walker screen trailing the charge.
                    var pos_w: Vector3 = player_pos + base_dir * (centre_dist + 4.5) + base_perp * lateral * 1.15
                    slots.append({"type": "walker", "pos": pos_w})
        "pincer":
            # Two arms inside one <160 degree sector - pressure, not surround.
            var spread: float = deg_to_rad(randf_range(55.0, 75.0))
            for i in range(batch):
                var arm_side: float = -1.0 if i % 2 == 0 else 1.0
                var arm_dir: Vector3 = forward.rotated(Vector3.UP, base_angle + arm_side * spread)
                var arm_perp := Vector3(-arm_dir.z, 0.0, arm_dir.x)
                var rank: float = float(i / 2)
                var pos: Vector3 = player_pos + arm_dir * (centre_dist + rank * 1.6) + arm_perp * randf_range(-1.6, 1.6)
                slots.append({"type": _roll_type(weights), "pos": pos})
        "arc":
            for i in range(batch):
                var t: float = 0.0
                if batch > 1:
                    t = float(i) / float(batch - 1) - 0.5
                var dir: Vector3 = forward.rotated(Vector3.UP, base_angle + t * 0.7)
                var pos: Vector3 = player_pos + dir * (centre_dist + randf_range(-2.0, 2.0))
                slots.append({"type": _roll_type(weights), "pos": pos})
        "cluster":
            var centre: Vector3 = player_pos + base_dir * centre_dist
            for i in range(batch):
                var offset := Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0))
                slots.append({"type": _roll_type(weights), "pos": centre + offset})
        _:
            for i in range(batch):
                var lateral2: float = (float(i) - float(batch - 1) * 0.5) * 2.2
                var pos2: Vector3 = player_pos + base_dir * (centre_dist + randf_range(-1.5, 1.5)) + base_perp * lateral2
                slots.append({"type": _roll_type(weights), "pos": pos2})

    var brute_cap: int = 3 if elapsed >= 600.0 else 2
    var stalkers: int = _count_active_type("stalker")
    var cued_runner: bool = false
    for slot in slots:
        var type_name: String = str(slot["type"])
        if type_name == "brute" and _count_active_type("brute") >= brute_cap:
            type_name = "walker"
        if type_name == "stalker" and stalkers >= 4:
            type_name = "crawler" if elapsed >= 300.0 else "walker"
        if type_name == "stalker":
            stalkers += 1
        var pos: Vector3 = _clamp_spawn_pos(slot["pos"], player_pos)
        var enemy: Node = _spawn_one(type_name, pos)
        if enemy == null:
            continue
        # Quiet positional cues: one screech per runner group, roar per brute.
        if type_name == "brute":
            AudioManager.play_3d("brute_roar", pos + Vector3.UP * 2.0, -16.0, randf_range(0.85, 0.95))
        elif type_name == "runner" and not cued_runner:
            cued_runner = true
            AudioManager.play_3d("screech", pos + Vector3.UP, -17.0, randf_range(0.95, 1.05))


func _clamp_spawn_pos(pos: Vector3, player_pos: Vector3) -> Vector3:
    pos.y = 0.0
    var offset: Vector3 = pos - player_pos
    offset.y = 0.0
    var dist: float = offset.length()
    if dist < 26.0:
        if dist < 0.001:
            offset = Vector3(0.0, 0.0, -1.0)
            dist = 1.0
        pos = player_pos + offset / dist * 28.0
    elif dist > 60.0:
        pos = player_pos + offset / dist * 58.0
    pos.y = 0.0
    return pos


func _spawn_one(type_name: String, pos: Vector3) -> Node:
    var enemy: Node = _take_from_pool(type_name)
    if enemy == null:
        enemy = ENEMY_SCENE.instantiate()
        if enemy == null:
            return null
        var host: Node = get_parent()
        if host == null:
            host = self
        host.add_child(enemy)
    if not enemy.is_connected("died", Callable(self, "_on_enemy_died")):
        enemy.connect("died", Callable(self, "_on_enemy_died"))
    if not enemy.is_connected("returned_to_pool", Callable(self, "_on_enemy_returned")):
        enemy.connect("returned_to_pool", Callable(self, "_on_enemy_returned"))
    var is_elite: bool = randf() < _elite_chance(type_name)
    enemy.call("setup", type_name, pos, target, _hp_scale(), _speed_scale(), _damage_scale(), is_elite)
    if not _active_enemies.has(enemy):
        _active_enemies.append(enemy)
    return enemy


func _take_from_pool(type_name: String) -> Node:
    if not _pools.has(type_name):
        _pools[type_name] = []
    var pool: Array = _pools[type_name]
    while not pool.is_empty():
        var enemy: Variant = pool.pop_back()
        if is_instance_valid(enemy):
            return enemy
    return null


func _recycle(enemy: Node) -> void:
    _active_enemies.erase(enemy)
    if not is_instance_valid(enemy):
        return
    enemy.call("deactivate_for_pool")
    var type_name: String = str(enemy.get("enemy_type"))
    if not _pools.has(type_name):
        _pools[type_name] = []
    var pool: Array = _pools[type_name]
    if not pool.has(enemy):
        pool.append(enemy)


func _on_enemy_died(enemy: Node) -> void:
    enemy_killed.emit(enemy)


func _on_enemy_returned(enemy: Node) -> void:
    _recycle(enemy)


func _housekeeping() -> void:
    # Drop freed references and pull hopelessly outrun demons back into the
    # fight (health preserved) so the cap never fills with ghosts behind.
    var player_pos: Vector3 = target.global_position
    for enemy in _active_enemies.duplicate():
        if not is_instance_valid(enemy):
            _active_enemies.erase(enemy)
            continue
        if not bool(enemy.get("active")) or not bool(enemy.get("alive")):
            continue
        if str(enemy.get("state")) == "spawn":
            continue
        var node3d: Node3D = enemy as Node3D
        var offset: Vector3 = node3d.global_position - player_pos
        offset.y = 0.0
        if offset.length() > 90.0:
            var forward: Vector3 = _player_forward()
            var angle: float = deg_to_rad(randf_range(-70.0, 70.0))
            if randf() < 0.25:
                angle = deg_to_rad(randf_range(70.0, 120.0)) * (1.0 if randf() < 0.5 else -1.0)
            var dir: Vector3 = forward.rotated(Vector3.UP, angle)
            var pos: Vector3 = player_pos + dir * randf_range(40.0, 50.0)
            pos.y = 0.0
            node3d.global_position = pos
            enemy.set("velocity", Vector3.ZERO)
            enemy.set("_planar_vel", Vector3.ZERO)
            enemy.set("_knockback_vel", Vector3.ZERO)
            enemy.set("_windup_amount", 0.0)
            enemy.set("state", "chase")
