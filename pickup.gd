class_name Pickup
extends Area3D

## Floating health / ammo pickup dropped by enemies and supply events.
##
## The Area3D sits on layer 8 and only monitors the player layer (4). It
## stays in the world when the player cannot use it (full health or full
## reserve ammo) and despawns after a blinking warning at end of lifetime.
## Visuals are emissive only; no point lights are spawned per pickup.

const LIFETIME: float = 45.0
const BLINK_TIME: float = 5.0
const BASE_Y: float = 0.7

var kind: String = "health"

var _visual: Node3D = null
var _built_kind: String = ""
var _age: float = 0.0
var _phase: float = 0.0
var _collected: bool = false


func _init() -> void:
    collision_layer = 8
    collision_mask = 4
    monitoring = true
    monitorable = false
    _phase = randf() * TAU


func _ready() -> void:
    _ensure_collision()
    _ensure_connection()
    if _visual == null:
        _build_visual()


func setup(p_kind: String, pos: Vector3) -> void:
    kind = p_kind if p_kind == "ammo" else "health"
    name = "Pickup_" + kind
    position = Vector3(pos.x, BASE_Y, pos.z)
    rotation = Vector3.ZERO
    _age = 0.0
    _collected = false
    visible = true
    monitoring = true
    _ensure_collision()
    _ensure_connection()
    if _visual == null or _built_kind != kind:
        _build_visual()


func _process(delta: float) -> void:
    if _collected:
        return
    _age += delta
    if _age >= LIFETIME:
        queue_free()
        return
    if _visual != null and is_instance_valid(_visual):
        _visual.position.y = sin((_age + _phase) * 2.4) * 0.12
        _visual.rotation.y += delta * 1.8
    if _age > LIFETIME - BLINK_TIME:
        # Blink faster as despawn approaches.
        var period: float = 0.28 if _age < LIFETIME - 2.0 else 0.14
        visible = fmod(_age, period) < period * 0.62
    elif not visible:
        visible = true


func _on_body_entered(body: Node3D) -> void:
    if _collected or body == null or not is_instance_valid(body):
        return
    if not body.is_in_group("player"):
        return
    if body.has_method("can_use_pickup"):
        if not bool(body.call("can_use_pickup", kind)):
            return
    if not body.has_method("apply_pickup"):
        return
    if not bool(body.call("apply_pickup", kind)):
        return
    _collected = true
    # Physics callbacks must not toggle monitoring directly.
    set_deferred("monitoring", false)
    AudioManager.play("pickup", -2.0, randf_range(0.95, 1.08))
    queue_free()


func _ensure_connection() -> void:
    var callable: Callable = Callable(self, "_on_body_entered")
    if not body_entered.is_connected(callable):
        body_entered.connect(callable)


func _ensure_collision() -> void:
    # Reuse a scene-provided CollisionShape3D if one exists; never duplicate.
    for child in get_children():
        if child is CollisionShape3D:
            var existing: CollisionShape3D = child as CollisionShape3D
            if existing.shape is SphereShape3D:
                var sphere: SphereShape3D = (existing.shape as SphereShape3D).duplicate() as SphereShape3D
                sphere.radius = 1.1
                existing.shape = sphere
            else:
                var replacement: SphereShape3D = SphereShape3D.new()
                replacement.radius = 1.1
                existing.shape = replacement
            existing.position = Vector3.ZERO
            existing.disabled = false
            return
    var collision: CollisionShape3D = CollisionShape3D.new()
    var shape: SphereShape3D = SphereShape3D.new()
    shape.radius = 1.1
    collision.shape = shape
    add_child(collision)


func _build_visual() -> void:
    if _visual != null and is_instance_valid(_visual):
        remove_child(_visual)
        _visual.free()
    _visual = Node3D.new()
    _visual.name = "Visual"
    add_child(_visual)
    _built_kind = kind
    if kind == "ammo":
        _build_ammo_visual()
    else:
        _build_health_visual()


func _build_health_visual() -> void:
    var white: Color = Color(0.93, 0.92, 0.88)
    var red: Color = Color(0.82, 0.14, 0.12)
    _mesh(MeshFactory.box(_visual, Vector3.ZERO, Vector3(0.64, 0.44, 0.64), white, Vector3.ZERO, 0.22, true))
    _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.24, 0.0), Vector3(0.68, 0.08, 0.68),
        white.darkened(0.10), Vector3.ZERO, 0.15, false))
    # Red cross on the lid.
    _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.30, 0.0), Vector3(0.42, 0.05, 0.15), red, Vector3.ZERO, 0.55, false))
    _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.30, 0.0), Vector3(0.15, 0.05, 0.42), red, Vector3.ZERO, 0.55, false))
    # Red crosses on two opposite faces so it reads while spinning.
    for side in [1.0, -1.0]:
        var fz: float = side * 0.335
        _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.0, fz), Vector3(0.40, 0.14, 0.04), red, Vector3.ZERO, 0.55, false))
        _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.0, fz), Vector3(0.14, 0.34, 0.04), red, Vector3.ZERO, 0.55, false))
    # Carry handle.
    _mesh(MeshFactory.box(_visual, Vector3(-0.16, 0.36, 0.0), Vector3(0.06, 0.16, 0.08),
        Color(0.35, 0.35, 0.34), Vector3.ZERO, 0.0, false))
    _mesh(MeshFactory.box(_visual, Vector3(0.16, 0.36, 0.0), Vector3(0.06, 0.16, 0.08),
        Color(0.35, 0.35, 0.34), Vector3.ZERO, 0.0, false))
    _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.45, 0.0), Vector3(0.38, 0.06, 0.08),
        Color(0.35, 0.35, 0.34), Vector3.ZERO, 0.0, false))
    _add_ground_marker(red)


func _build_ammo_visual() -> void:
    var olive: Color = Color(0.30, 0.35, 0.20)
    var yellow: Color = Color(0.92, 0.72, 0.16)
    _mesh(MeshFactory.box(_visual, Vector3.ZERO, Vector3(0.74, 0.46, 0.52), olive, Vector3.ZERO, 0.12, true))
    _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.26, 0.0), Vector3(0.78, 0.09, 0.56),
        olive.darkened(0.16), Vector3.ZERO, 0.0, false))
    # Yellow identification stripe around the crate.
    _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.02, 0.275), Vector3(0.76, 0.15, 0.04), yellow, Vector3.ZERO, 0.6, false))
    _mesh(MeshFactory.box(_visual, Vector3(0.0, 0.02, -0.275), Vector3(0.76, 0.15, 0.04), yellow, Vector3.ZERO, 0.6, false))
    _mesh(MeshFactory.box(_visual, Vector3(0.385, 0.02, 0.0), Vector3(0.04, 0.15, 0.54), yellow, Vector3.ZERO, 0.6, false))
    _mesh(MeshFactory.box(_visual, Vector3(-0.385, 0.02, 0.0), Vector3(0.04, 0.15, 0.54), yellow, Vector3.ZERO, 0.6, false))
    # Latches and a row of brass rounds standing on the lid.
    for side in [-1.0, 1.0]:
        var lx: float = side * 0.24
        _mesh(MeshFactory.box(_visual, Vector3(lx, 0.20, 0.28), Vector3(0.10, 0.16, 0.04),
            Color(0.45, 0.45, 0.43), Vector3.ZERO, 0.0, false))
    for i in range(3):
        var bx: float = -0.2 + float(i) * 0.2
        _mesh(MeshFactory.cylinder(_visual, Vector3(bx, 0.40, 0.0), 0.035, 0.045, 0.22,
            Color(0.78, 0.58, 0.22), Vector3.ZERO, 0.25, 8, false))
        _mesh(MeshFactory.cylinder(_visual, Vector3(bx, 0.55, 0.0), 0.005, 0.035, 0.09,
            Color(0.62, 0.42, 0.20), Vector3.ZERO, 0.15, 8, false))
    _add_ground_marker(yellow)


func _add_ground_marker(color: Color) -> void:
    # Flat emissive disc under the pickup so it is easy to spot in the dust
    # without spending a light on every drop. The visual bobs, so the disc
    # stays just above the ground at the bottom of the bob.
    var disc: MeshInstance3D = MeshFactory.cylinder(
        _visual, Vector3(0.0, -0.56, 0.0), 0.55, 0.55, 0.03,
        color.darkened(0.35), Vector3.ZERO, 0.8, 20, false)
    _mesh(disc)


func _mesh(instance: MeshInstance3D) -> MeshInstance3D:
    if instance != null:
        instance.visibility_range_end = 130.0
        instance.visibility_range_end_margin = 8.0
    return instance
