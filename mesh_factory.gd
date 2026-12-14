class_name MeshFactory
extends RefCounted

## Procedural low-poly mesh/material factory.
## Meshes, materials and collision shapes are cached and shared so that
## recycling large numbers of props does not allocate new resources.
## Cached resources must be treated as read-only; callers that need to
## mutate a material should request one with unique = true.

static var _material_cache: Dictionary = {}
static var _box_mesh_cache: Dictionary = {}
static var _sphere_mesh_cache: Dictionary = {}
static var _capsule_mesh_cache: Dictionary = {}
static var _cylinder_mesh_cache: Dictionary = {}
static var _box_shape_cache: Dictionary = {}
static var _capsule_shape_cache: Dictionary = {}
static var _cylinder_shape_cache: Dictionary = {}


static func material(color: Color, roughness: float = 0.85, metallic: float = 0.0, emission: float = 0.0, unique: bool = false) -> StandardMaterial3D:
    var clamped_roughness: float = clampf(roughness, 0.0, 1.0)
    var clamped_metallic: float = clampf(metallic, 0.0, 1.0)
    var clamped_emission: float = maxf(emission, 0.0)
    if not unique:
        var key: String = "%s|%.3f|%.3f|%.3f" % [color.to_html(), clamped_roughness, clamped_metallic, clamped_emission]
        if _material_cache.has(key):
            return _material_cache[key] as StandardMaterial3D
        var cached: StandardMaterial3D = _make_material(color, clamped_roughness, clamped_metallic, clamped_emission)
        _material_cache[key] = cached
        return cached
    return _make_material(color, clamped_roughness, clamped_metallic, clamped_emission)


static func _make_material(color: Color, roughness: float, metallic: float, emission: float) -> StandardMaterial3D:
    var mat: StandardMaterial3D = StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = roughness
    mat.metallic = metallic
    mat.metallic_specular = 0.35
    if color.a < 0.999:
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    if emission > 0.0:
        mat.emission_enabled = true
        mat.emission = Color(color.r, color.g, color.b, 1.0)
        mat.emission_energy_multiplier = emission
    return mat


static func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, emission: float = 0.0, shadow: bool = true) -> MeshInstance3D:
    var safe_size: Vector3 = _safe_size(size)
    var key: String = _vec3_key(safe_size)
    var mesh: BoxMesh
    if _box_mesh_cache.has(key):
        mesh = _box_mesh_cache[key] as BoxMesh
    else:
        mesh = BoxMesh.new()
        mesh.size = safe_size
        _box_mesh_cache[key] = mesh
    var instance: MeshInstance3D = MeshInstance3D.new()
    instance.mesh = mesh
    instance.position = pos
    instance.rotation = rot
    _finish_instance(instance, color, emission, shadow)
    _add_to_parent(parent, instance)
    return instance


static func sphere(parent: Node3D, pos: Vector3, radius: float, scale_vec: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, emission: float = 0.0, shadow: bool = true) -> MeshInstance3D:
    var safe_radius: float = maxf(radius, 0.001)
    var key: String = "%.3f" % safe_radius
    var mesh: SphereMesh
    if _sphere_mesh_cache.has(key):
        mesh = _sphere_mesh_cache[key] as SphereMesh
    else:
        mesh = SphereMesh.new()
        mesh.radius = safe_radius
        mesh.height = safe_radius * 2.0
        mesh.radial_segments = 12
        mesh.rings = 6
        _sphere_mesh_cache[key] = mesh
    var instance: MeshInstance3D = MeshInstance3D.new()
    instance.mesh = mesh
    instance.position = pos
    instance.rotation = rot
    instance.scale = Vector3(maxf(absf(scale_vec.x), 0.001), maxf(absf(scale_vec.y), 0.001), maxf(absf(scale_vec.z), 0.001))
    _finish_instance(instance, color, emission, shadow)
    _add_to_parent(parent, instance)
    return instance


static func capsule(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot: Vector3 = Vector3.ZERO, emission: float = 0.0, shadow: bool = true) -> MeshInstance3D:
    var safe_radius: float = maxf(radius, 0.001)
    var safe_height: float = maxf(height, safe_radius * 2.0 + 0.001)
    var key: String = "%.3f|%.3f" % [safe_radius, safe_height]
    var mesh: CapsuleMesh
    if _capsule_mesh_cache.has(key):
        mesh = _capsule_mesh_cache[key] as CapsuleMesh
    else:
        mesh = CapsuleMesh.new()
        mesh.radius = safe_radius
        mesh.height = safe_height
        mesh.radial_segments = 10
        mesh.rings = 4
        _capsule_mesh_cache[key] = mesh
    var instance: MeshInstance3D = MeshInstance3D.new()
    instance.mesh = mesh
    instance.position = pos
    instance.rotation = rot
    _finish_instance(instance, color, emission, shadow)
    _add_to_parent(parent, instance)
    return instance


static func cylinder(parent: Node3D, pos: Vector3, r_top: float, r_bottom: float, height: float, color: Color, rot: Vector3 = Vector3.ZERO, emission: float = 0.0, segments: int = 10, shadow: bool = true) -> MeshInstance3D:
    var safe_top: float = maxf(r_top, 0.0)
    var safe_bottom: float = maxf(r_bottom, 0.0)
    if safe_top <= 0.0 and safe_bottom <= 0.0:
        safe_top = 0.001
        safe_bottom = 0.001
    var safe_height: float = maxf(height, 0.001)
    var safe_segments: int = clampi(segments, 3, 32)
    var key: String = "%.3f|%.3f|%.3f|%d" % [safe_top, safe_bottom, safe_height, safe_segments]
    var mesh: CylinderMesh
    if _cylinder_mesh_cache.has(key):
        mesh = _cylinder_mesh_cache[key] as CylinderMesh
    else:
        mesh = CylinderMesh.new()
        mesh.top_radius = safe_top
        mesh.bottom_radius = safe_bottom
        mesh.height = safe_height
        mesh.radial_segments = safe_segments
        mesh.rings = 1
        _cylinder_mesh_cache[key] = mesh
    var instance: MeshInstance3D = MeshInstance3D.new()
    instance.mesh = mesh
    instance.position = pos
    instance.rotation = rot
    _finish_instance(instance, color, emission, shadow)
    _add_to_parent(parent, instance)
    return instance


## Returns a pivot Node3D at pos with a capsule child hanging down to
## y = -length, so rotating the pivot swings the limb from its joint.
static func limb(parent: Node3D, pos: Vector3, color: Color, radius: float, length: float) -> Node3D:
    var pivot: Node3D = Node3D.new()
    pivot.position = pos
    _add_to_parent(parent, pivot)
    var safe_length: float = maxf(length, 0.01)
    capsule(pivot, Vector3(0.0, -safe_length * 0.5, 0.0), radius, safe_length, color)
    return pivot


static func add_collision_box(body: CollisionObject3D, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> CollisionShape3D:
    var safe_size: Vector3 = _safe_size(size)
    var key: String = _vec3_key(safe_size)
    var shape: BoxShape3D
    if _box_shape_cache.has(key):
        shape = _box_shape_cache[key] as BoxShape3D
    else:
        shape = BoxShape3D.new()
        shape.size = safe_size
        _box_shape_cache[key] = shape
    return _add_collision_shape(body, shape, pos, rot)


static func add_collision_capsule(body: CollisionObject3D, pos: Vector3, radius: float, height: float) -> CollisionShape3D:
    var safe_radius: float = maxf(radius, 0.001)
    var safe_height: float = maxf(height, safe_radius * 2.0 + 0.001)
    var key: String = "%.3f|%.3f" % [safe_radius, safe_height]
    var shape: CapsuleShape3D
    if _capsule_shape_cache.has(key):
        shape = _capsule_shape_cache[key] as CapsuleShape3D
    else:
        shape = CapsuleShape3D.new()
        shape.radius = safe_radius
        shape.height = safe_height
        _capsule_shape_cache[key] = shape
    return _add_collision_shape(body, shape, pos, Vector3.ZERO)


static func add_collision_cylinder(body: CollisionObject3D, pos: Vector3, radius: float, height: float, rot: Vector3 = Vector3.ZERO) -> CollisionShape3D:
    var safe_radius: float = maxf(radius, 0.001)
    var safe_height: float = maxf(height, 0.001)
    var key: String = "%.3f|%.3f" % [safe_radius, safe_height]
    var shape: CylinderShape3D
    if _cylinder_shape_cache.has(key):
        shape = _cylinder_shape_cache[key] as CylinderShape3D
    else:
        shape = CylinderShape3D.new()
        shape.radius = safe_radius
        shape.height = safe_height
        _cylinder_shape_cache[key] = shape
    return _add_collision_shape(body, shape, pos, rot)


## A world prop: StaticBody3D on layer 1 with mask 0, box mesh and
## (optionally) a matching box collider. Rotation is applied to the body
## so mesh and collider stay aligned.
static func static_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, collide: bool = true, emission: float = 0.0) -> StaticBody3D:
    var body: StaticBody3D = StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    body.position = pos
    body.rotation = rot
    _add_to_parent(parent, body)
    box(body, Vector3.ZERO, size, color, Vector3.ZERO, emission, true)
    if collide:
        add_collision_box(body, Vector3.ZERO, size, Vector3.ZERO)
    return body


static func _add_collision_shape(body: CollisionObject3D, shape: Shape3D, pos: Vector3, rot: Vector3) -> CollisionShape3D:
    var collision: CollisionShape3D = CollisionShape3D.new()
    collision.shape = shape
    collision.position = pos
    collision.rotation = rot
    if body != null and is_instance_valid(body):
        body.add_child(collision)
    return collision


static func _finish_instance(instance: MeshInstance3D, color: Color, emission: float, shadow: bool) -> void:
    instance.material_override = material(color, 0.85, 0.0, emission, false)
    if shadow:
        instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    else:
        instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _add_to_parent(parent: Node3D, child: Node3D) -> void:
    if parent != null and is_instance_valid(parent):
        parent.add_child(child)


static func _safe_size(size: Vector3) -> Vector3:
    return Vector3(maxf(absf(size.x), 0.001), maxf(absf(size.y), 0.001), maxf(absf(size.z), 0.001))


static func _vec3_key(value: Vector3) -> String:
    return "%.3f|%.3f|%.3f" % [value.x, value.y, value.z]
