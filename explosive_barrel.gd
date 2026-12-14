class_name ExplosiveBarrel
extends StaticBody3D

## Shootable red fuel barrel.
##
## Sits on the world collision layer (1) in group "explosive_barrels" so
## weapon raycasts can find it through the same take_damage signature the
## enemies use. On death it asks the world node to spawn the explosion
## effect, applies radial falloff damage to enemies and the player, and
## chains neighbouring barrels after a short delay.

const MAX_HEALTH: float = 20.0
const BLAST_RADIUS: float = 6.0
const CHAIN_RADIUS: float = 5.5
const ENEMY_MAX_DAMAGE: float = 160.0
const PLAYER_MAX_DAMAGE: float = 35.0

var health: float = MAX_HEALTH
var exploded: bool = false

var _visual: Node3D = null
var _built: bool = false


func _init() -> void:
    collision_layer = 1
    collision_mask = 0
    if not is_in_group("explosive_barrels"):
        add_to_group("explosive_barrels")


func _ready() -> void:
    if not is_in_group("explosive_barrels"):
        add_to_group("explosive_barrels")
    _ensure_built()


func setup(pos: Vector3, rot_y: float = 0.0) -> void:
    position = pos
    rotation = Vector3(0.0, rot_y, 0.0)
    # Allow a pooled / rebuilt barrel to be reused after an explosion.
    health = MAX_HEALTH
    exploded = false
    collision_layer = 1
    collision_mask = 0
    if not is_in_group("explosive_barrels"):
        add_to_group("explosive_barrels")
    _ensure_built()
    if _visual != null and is_instance_valid(_visual):
        _visual.visible = true
    for child in get_children():
        if child is CollisionShape3D:
            (child as CollisionShape3D).disabled = false


func is_exploded() -> bool:
    return exploded


func take_damage(amount: float, _hit_pos: Vector3, _is_crit: bool, _direction: Vector3) -> void:
    if exploded:
        return
    health -= amount
    if health <= 0.0:
        _explode()


func _explode() -> void:
    if exploded:
        return
    exploded = true
    var origin: Vector3 = global_position + Vector3(0.0, 0.5, 0.0)
    if _visual != null and is_instance_valid(_visual):
        _visual.visible = false
    # Collision changes are deferred: take_damage can arrive from a weapon
    # raycast or another barrel's blast during the physics step.
    set_deferred("collision_layer", 0)
    for child in get_children():
        if child is CollisionShape3D:
            (child as CollisionShape3D).set_deferred("disabled", true)

    if not is_inside_tree():
        return

    var world: Node = get_tree().get_first_node_in_group("world")
    if world != null and is_instance_valid(world) and world.has_method("spawn_explosion"):
        world.call("spawn_explosion", origin)
    AudioManager.play_3d("explosion", origin, 0.0, randf_range(0.92, 1.05))

    _damage_enemies(origin)
    _damage_player(origin)
    _chain_neighbours(origin)

    # Stay alive briefly so the chain timers bound to this barrel still fire.
    var free_timer: SceneTreeTimer = get_tree().create_timer(0.7, false)
    free_timer.timeout.connect(Callable(self, "_free_self"))


func _damage_enemies(origin: Vector3) -> void:
    var enemies: Array = get_tree().get_nodes_in_group("enemies").duplicate()
    for enemy in enemies:
        if enemy == null or not is_instance_valid(enemy):
            continue
        if not (enemy is Node3D):
            continue
        var alive_value: Variant = enemy.get("alive")
        if alive_value != null and not bool(alive_value):
            continue
        if not enemy.has_method("take_damage"):
            continue
        var enemy_pos: Vector3 = (enemy as Node3D).global_position + Vector3(0.0, 0.9, 0.0)
        var distance: float = origin.distance_to(enemy_pos)
        if distance > BLAST_RADIUS:
            continue
        var factor: float = clampf(1.0 - distance / BLAST_RADIUS, 0.0, 1.0)
        var damage: float = ENEMY_MAX_DAMAGE * (0.2 + 0.8 * factor)
        var direction: Vector3 = _blast_direction(origin, enemy_pos)
        enemy.call("take_damage", damage, enemy_pos, distance < 2.0, direction)


func _damage_player(origin: Vector3) -> void:
    var player: Node = get_tree().get_first_node_in_group("player")
    if player == null or not is_instance_valid(player) or not (player is Node3D):
        return
    if not player.has_method("take_damage"):
        return
    var player_pos: Vector3 = (player as Node3D).global_position + Vector3(0.0, 0.9, 0.0)
    var distance: float = origin.distance_to(player_pos)
    if distance > BLAST_RADIUS:
        return
    var factor: float = clampf(1.0 - distance / BLAST_RADIUS, 0.0, 1.0)
    var damage: float = PLAYER_MAX_DAMAGE * (0.2 + 0.8 * factor)
    var direction: Vector3 = _blast_direction(origin, player_pos)
    var knockback: Vector3 = direction * (2.0 + 6.0 * factor) + Vector3.UP * (1.0 + 2.5 * factor)
    player.call("take_damage", damage, origin, knockback)


func _chain_neighbours(origin: Vector3) -> void:
    var barrels: Array = get_tree().get_nodes_in_group("explosive_barrels").duplicate()
    for barrel in barrels:
        if barrel == null or barrel == self or not is_instance_valid(barrel):
            continue
        if not (barrel is Node3D) or not barrel.has_method("take_damage"):
            continue
        if barrel.has_method("is_exploded") and bool(barrel.call("is_exploded")):
            continue
        var barrel_pos: Vector3 = (barrel as Node3D).global_position + Vector3(0.0, 0.5, 0.0)
        if origin.distance_to(barrel_pos) > CHAIN_RADIUS:
            continue
        var delay: float = 0.1 + randf_range(0.0, 0.08)
        var timer: SceneTreeTimer = get_tree().create_timer(delay, false)
        timer.timeout.connect(Callable(self, "_chain_barrel").bind(barrel, origin))


func _chain_barrel(barrel: Variant, origin: Vector3) -> void:
    if barrel == null or not is_instance_valid(barrel):
        return
    if barrel.has_method("is_exploded") and bool(barrel.call("is_exploded")):
        return
    var barrel_pos: Vector3 = (barrel as Node3D).global_position + Vector3(0.0, 0.5, 0.0)
    var direction: Vector3 = _blast_direction(origin, barrel_pos)
    barrel.call("take_damage", 999.0, barrel_pos, false, direction)


func _free_self() -> void:
    if is_instance_valid(self) and not is_queued_for_deletion():
        queue_free()


func _blast_direction(origin: Vector3, target_pos: Vector3) -> Vector3:
    var flat: Vector3 = target_pos - origin
    flat.y = 0.0
    if flat.length_squared() < 0.0001:
        return Vector3(0.0, 0.0, -1.0)
    return flat.normalized()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    _ensure_collision()
    _visual = Node3D.new()
    _visual.name = "Visual"
    add_child(_visual)

    var red: Color = Color(0.68, 0.16, 0.11)
    var red_dark: Color = Color(0.48, 0.11, 0.09)
    _mesh(MeshFactory.cylinder(_visual, Vector3(0.0, 0.45, 0.0), 0.32, 0.32, 0.9, red,
        Vector3.ZERO, 0.0, 14, true))
    # Rolled rims top and bottom, white band around the middle.
    _mesh(MeshFactory.cylinder(_visual, Vector3(0.0, 0.88, 0.0), 0.345, 0.345, 0.08, red_dark,
        Vector3.ZERO, 0.0, 14, false))
    _mesh(MeshFactory.cylinder(_visual, Vector3(0.0, 0.05, 0.0), 0.345, 0.345, 0.09, red_dark,
        Vector3.ZERO, 0.0, 14, false))
    _mesh(MeshFactory.cylinder(_visual, Vector3(0.0, 0.60, 0.0), 0.335, 0.335, 0.17,
        Color(0.90, 0.88, 0.82), Vector3.ZERO, 0.0, 14, false))
    _mesh(MeshFactory.cylinder(_visual, Vector3(0.0, 0.31, 0.0), 0.33, 0.33, 0.06, red_dark,
        Vector3.ZERO, 0.0, 14, false))
    # Yellow hazard plates front and back with a black diamond.
    for side in [1.0, -1.0]:
        var fz: float = side * 0.325
        var plate_rot: Vector3 = Vector3.ZERO if side > 0.0 else Vector3(0.0, PI, 0.0)
        _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.42, fz), Vector3(0.30, 0.26, 0.03),
            Color(0.92, 0.72, 0.14), plate_rot, 0.25, false))
        _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.42, fz + side * 0.02), Vector3(0.13, 0.13, 0.02),
            Color(0.08, 0.08, 0.08), Vector3(0.0, 0.0, PI * 0.25), 0.0, false))
    # Filler cap on the lid.
    _mesh(MeshFactory.cylinder(_visual, Vector3(0.16, 0.95, 0.10), 0.07, 0.07, 0.07,
        Color(0.35, 0.34, 0.33), Vector3.ZERO, 0.0, 8, false))


func _ensure_collision() -> void:
    # Reuse a scene-provided CollisionShape3D if one exists; never duplicate,
    # and duplicate shared shape resources before resizing them.
    for child in get_children():
        if child is CollisionShape3D:
            var existing: CollisionShape3D = child as CollisionShape3D
            if existing.shape is CylinderShape3D:
                var cylinder: CylinderShape3D = (existing.shape as CylinderShape3D).duplicate() as CylinderShape3D
                cylinder.radius = 0.34
                cylinder.height = 0.92
                existing.shape = cylinder
            else:
                var replacement: CylinderShape3D = CylinderShape3D.new()
                replacement.radius = 0.34
                replacement.height = 0.92
                existing.shape = replacement
            existing.position = Vector3(0.0, 0.46, 0.0)
            existing.rotation = Vector3.ZERO
            return
    MeshFactory.add_collision_cylinder(self, Vector3(0.0, 0.46, 0.0), 0.34, 0.92)


func _mesh(instance: MeshInstance3D) -> MeshInstance3D:
    if instance != null:
        instance.visibility_range_end = 190.0
        instance.visibility_range_end_margin = 10.0
    return instance
