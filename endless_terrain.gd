class_name EndlessTerrain
extends Node3D

## Endless desert highway around the player.
##
## A 7x7 grid of 40 m prop cells (PropFactory) recycles around the target;
## only the entering row/column is built when the player crosses a cell
## boundary, staggered over a few frames. The sand plane, asphalt strip,
## centre dashes and road patches follow the target snapped to their texture
## tile size so the procedural noise never swims. The mountain ring and HQ
## follow at a fixed offset (HQ with slight x parallax) so the destination
## is always visible ahead and never reached.

const CELL_SIZE: float = 40.0
const CELL_RADIUS: int = 3 # quality 1/2; quality 0 uses radius 2 (5x5)
const GROUND_SIZE: float = 640.0
const ROAD_WIDTH: float = 9.0
const DASH_SPACING: float = 6.0
const DASH_COUNT: int = 37
const PATCH_SPACING: float = 11.0
const PATCH_COUNT: int = 25
const HQ_OFFSET: Vector3 = Vector3(20.0, 0.0, -380.0)
const HQ_PARALLAX_X: float = 0.85

var target: Node3D = null

var _cell_radius: int = CELL_RADIUS
var _built: bool = false
var _time: float = 0.0
var _cells: Dictionary = {}
var _pending_cells: Array = []
var _cells_root: Node3D = null
var _current_cell: Vector2i = Vector2i.ZERO
var _has_current_cell: bool = false

var _ground: MeshInstance3D = null
var _ground_body: StaticBody3D = null
var _road: MeshInstance3D = null
var _edge_lines: Array = []
var _shoulders: Array = []
var _dashes: Array = []
var _dash_base_segment: int = 0
var _has_dash_base: bool = false
var _patches: Array = []
var _patch_base_segment: int = 0
var _has_patch_base: bool = false

var _mountains: Node3D = null
var _hq: Node3D = null
var _beacon: MeshInstance3D = null
var _beacon_material: StandardMaterial3D = null
var _dust: CPUParticles3D = null

var _tumbleweed: Node3D = null
var _tumble_active: bool = false
var _tumble_timer: float = 9.0
var _tumble_life: float = 0.0
var _tumble_velocity: Vector3 = Vector3.ZERO


func setup(p_target: Node3D) -> void:
    target = p_target
    if not _built:
        _build()
    apply_quality(clampi(int(GameState.get_setting("quality", 1)), 0, 2))
    if target != null and is_instance_valid(target):
        _current_cell = _cell_for_position(target.global_position)
        _has_current_cell = true
        _refresh_cells(true)
        _update_follow()
        _update_dashes(true)
        _update_patches(true)


func apply_quality(quality: int) -> void:
    # Low quality halves the prop grid (25 cells instead of 49) and thins
    # the dust; the ground, road, mountains and HQ carry the horizon.
    var radius: int = 2 if quality <= 0 else CELL_RADIUS
    if _dust != null and is_instance_valid(_dust):
        _dust.amount = 90 if quality <= 0 else (240 if quality >= 2 else 180)
    if radius == _cell_radius:
        return
    _cell_radius = radius
    if _built and _has_current_cell:
        _refresh_cells(false)


func _process(delta: float) -> void:
    if not _built or target == null or not is_instance_valid(target):
        return
    _time += delta
    _update_follow()
    _update_dashes(false)
    _update_patches(false)
    _update_beacon()
    _update_dust()
    _update_tumbleweed(delta)

    var cell: Vector2i = _cell_for_position(target.global_position)
    if not _has_current_cell or cell != _current_cell:
        _current_cell = cell
        _has_current_cell = true
        _refresh_cells(false)
    if not _pending_cells.is_empty():
        # Build at most two entering cells per frame to spread the cost of
        # crossing a boundary; the nearest cells were sorted first.
        var budget: int = 2
        while budget > 0 and not _pending_cells.is_empty():
            var coord: Vector2i = _pending_cells[0]
            _pending_cells.remove_at(0)
            _build_cell(coord)
            budget -= 1


# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------

func _build() -> void:
    _built = true
    _build_ground()
    _build_road()
    _cells_root = Node3D.new()
    _cells_root.name = "Cells"
    add_child(_cells_root)
    _mountains = PropFactory.build_mountain_ring()
    add_child(_mountains)
    _hq = PropFactory.build_hq()
    add_child(_hq)
    _beacon = _hq.get_node_or_null("HQBeacon") as MeshInstance3D
    if _beacon != null and _beacon.material_override is StandardMaterial3D:
        _beacon_material = _beacon.material_override as StandardMaterial3D
    _build_dust()
    _build_tumbleweed()


func _build_ground() -> void:
    var ground_mesh: PlaneMesh = PlaneMesh.new()
    ground_mesh.size = Vector2(GROUND_SIZE, GROUND_SIZE)
    var sand: StandardMaterial3D = StandardMaterial3D.new()
    sand.albedo_color = Color(1.0, 1.0, 1.0)
    sand.albedo_texture = _make_noise_texture(
        1337, 0.035,
        Color(0.60, 0.45, 0.29), Color(0.76, 0.60, 0.40), Color(0.89, 0.74, 0.53))
    sand.texture_repeat = true
    sand.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    # 40 repeats over 640 m = one 16 m tile; the ground snaps in 16 m steps.
    sand.uv1_scale = Vector3(40.0, 40.0, 1.0)
    sand.roughness = 1.0
    sand.metallic = 0.0
    sand.metallic_specular = 0.22
    _ground = MeshInstance3D.new()
    _ground.name = "Ground"
    _ground.mesh = ground_mesh
    _ground.material_override = sand
    _ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _ground.position = Vector3(0.0, -0.02, 0.0)
    add_child(_ground)

    # Matching ground collider on the world layer. Its top face is y = 0 and
    # only its horizontal position snaps, so standing on it never pops.
    _ground_body = StaticBody3D.new()
    _ground_body.name = "GroundBody"
    _ground_body.collision_layer = 1
    _ground_body.collision_mask = 0
    var collision: CollisionShape3D = CollisionShape3D.new()
    var shape: BoxShape3D = BoxShape3D.new()
    shape.size = Vector3(GROUND_SIZE, 1.0, GROUND_SIZE)
    collision.shape = shape
    collision.position = Vector3(0.0, -0.5, 0.0)
    _ground_body.add_child(collision)
    add_child(_ground_body)


func _build_road() -> void:
    var asphalt: StandardMaterial3D = StandardMaterial3D.new()
    asphalt.albedo_color = Color(1.0, 1.0, 1.0)
    asphalt.albedo_texture = _make_noise_texture(
        4242, 0.09,
        Color(0.115, 0.115, 0.12), Color(0.17, 0.17, 0.175), Color(0.24, 0.235, 0.23))
    asphalt.texture_repeat = true
    asphalt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    # One depth tile is 640 / 80 = 8 m; the road snaps in 8 m steps.
    asphalt.uv1_scale = Vector3(1.5, 80.0, 1.0)
    asphalt.roughness = 0.96
    asphalt.metallic_specular = 0.25

    var road_mesh: PlaneMesh = PlaneMesh.new()
    road_mesh.size = Vector2(ROAD_WIDTH, GROUND_SIZE)
    _road = _flat_instance("Highway", road_mesh, asphalt, Vector3(0.0, 0.02, 0.0))
    add_child(_road)

    var shoulder_mesh: PlaneMesh = PlaneMesh.new()
    shoulder_mesh.size = Vector2(1.5, GROUND_SIZE)
    var shoulder_mat: StandardMaterial3D = MeshFactory.material(Color(0.52, 0.42, 0.29), 1.0)
    for side in [-1.0, 1.0]:
        var sx: float = side * (ROAD_WIDTH * 0.5 + 0.75)
        var shoulder: MeshInstance3D = _flat_instance("Shoulder", shoulder_mesh, shoulder_mat, Vector3(sx, 0.012, 0.0))
        add_child(shoulder)
        _shoulders.append(shoulder)

    var edge_mesh: PlaneMesh = PlaneMesh.new()
    edge_mesh.size = Vector2(0.18, GROUND_SIZE)
    var edge_mat: StandardMaterial3D = MeshFactory.material(Color(0.78, 0.74, 0.62), 0.9)
    for side in [-1.0, 1.0]:
        var ex: float = side * (ROAD_WIDTH * 0.5 - 0.35)
        var edge: MeshInstance3D = _flat_instance("EdgeLine", edge_mesh, edge_mat, Vector3(ex, 0.035, 0.0))
        add_child(edge)
        _edge_lines.append(edge)

    # Pooled centre dashes.
    var dash_mesh: PlaneMesh = PlaneMesh.new()
    dash_mesh.size = Vector2(0.22, 3.0)
    var dash_mat: StandardMaterial3D = MeshFactory.material(Color(0.85, 0.70, 0.36), 0.9)
    var dash_root: Node3D = Node3D.new()
    dash_root.name = "Dashes"
    add_child(dash_root)
    for i in range(DASH_COUNT):
        var dash: MeshInstance3D = _flat_instance("Dash", dash_mesh, dash_mat, Vector3(0.0, 0.045, 0.0))
        dash_root.add_child(dash)
        _dashes.append(dash)

    # Pooled dark repair patches / cracks, repositioned deterministically
    # from their road segment so they stay fixed in the world while pooled.
    var patch_mesh: PlaneMesh = PlaneMesh.new()
    patch_mesh.size = Vector2.ONE
    var patch_mat: StandardMaterial3D = StandardMaterial3D.new()
    patch_mat.albedo_color = Color(0.05, 0.05, 0.05, 0.38)
    patch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    patch_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
    patch_mat.roughness = 1.0
    patch_mat.render_priority = 1
    var patch_root: Node3D = Node3D.new()
    patch_root.name = "RoadPatches"
    add_child(patch_root)
    for i in range(PATCH_COUNT):
        var patch: MeshInstance3D = _flat_instance("Patch", patch_mesh, patch_mat, Vector3(0.0, 0.03, 0.0))
        patch_root.add_child(patch)
        _patches.append(patch)


func _flat_instance(instance_name: String, mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
    var instance: MeshInstance3D = MeshInstance3D.new()
    instance.name = instance_name
    instance.mesh = mesh
    instance.material_override = material
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.position = pos
    return instance


func _make_noise_texture(seed_value: int, frequency: float, low: Color, mid: Color, high: Color) -> NoiseTexture2D:
    var noise: FastNoiseLite = FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    noise.seed = seed_value
    noise.frequency = frequency
    noise.fractal_type = FastNoiseLite.FRACTAL_FBM
    noise.fractal_octaves = 4
    noise.fractal_lacunarity = 2.0
    noise.fractal_gain = 0.5
    var gradient: Gradient = Gradient.new()
    gradient.set_color(0, low)
    gradient.set_color(1, high)
    gradient.add_point(0.55, mid)
    var texture: NoiseTexture2D = NoiseTexture2D.new()
    texture.width = 512
    texture.height = 512
    texture.seamless = true
    texture.seamless_blend_skirt = 0.15
    texture.generate_mipmaps = true
    texture.color_ramp = gradient
    texture.noise = noise
    return texture


func _build_dust() -> void:
    _dust = CPUParticles3D.new()
    _dust.name = "BlowingDust"
    _dust.amount = 180
    _dust.lifetime = 6.0
    _dust.preprocess = 6.0
    _dust.local_coords = false
    _dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    _dust.emission_box_extents = Vector3(38.0, 5.0, 38.0)
    _dust.direction = Vector3(1.0, 0.10, 0.38).normalized()
    _dust.spread = 16.0
    _dust.gravity = Vector3(0.0, -0.12, 0.0)
    _dust.initial_velocity_min = 2.2
    _dust.initial_velocity_max = 5.2
    _dust.linear_accel_min = 0.1
    _dust.linear_accel_max = 0.5
    _dust.damping_min = 0.05
    _dust.damping_max = 0.2
    _dust.scale_amount_min = 0.7
    _dust.scale_amount_max = 2.0
    _dust.color = Color(1.0, 1.0, 1.0, 1.0)
    _dust.custom_aabb = AABB(Vector3(-70.0, -12.0, -70.0), Vector3(140.0, 36.0, 140.0))

    var quad: QuadMesh = QuadMesh.new()
    quad.size = Vector2(0.42, 0.42)
    var dust_mat: StandardMaterial3D = StandardMaterial3D.new()
    dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    dust_mat.albedo_color = Color(0.86, 0.72, 0.50, 0.15)
    dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    dust_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
    dust_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    quad.material = dust_mat
    _dust.mesh = quad
    _dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_dust)


func _build_tumbleweed() -> void:
    _tumbleweed = Node3D.new()
    _tumbleweed.name = "Tumbleweed"
    var col: Color = Color(0.55, 0.44, 0.26)
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 777
    for i in range(10):
        var rot: Vector3 = Vector3(
            rng.randf_range(0.0, PI), rng.randf_range(0.0, PI), rng.randf_range(0.0, PI))
        MeshFactory.cylinder(_tumbleweed, Vector3.ZERO, 0.018, 0.018, 0.95, col,
            rot, 0.0, 5, false)
    for i in range(5):
        var offset: Vector3 = Vector3(
            rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
        MeshFactory.sphere(_tumbleweed, offset, 0.22, Vector3(1.0, 0.8, 1.0),
            col.darkened(0.12), Vector3.ZERO, 0.0, false)
    _tumbleweed.visible = false
    add_child(_tumbleweed)


# ---------------------------------------------------------------------------
# Following / recycling
# ---------------------------------------------------------------------------

func _cell_for_position(pos: Vector3) -> Vector2i:
    return Vector2i(
        int(floor((pos.x + CELL_SIZE * 0.5) / CELL_SIZE)),
        int(floor((pos.z + CELL_SIZE * 0.5) / CELL_SIZE)))


func _refresh_cells(immediate: bool) -> void:
    var desired: Dictionary = {}
    for dx in range(-_cell_radius, _cell_radius + 1):
        for dz in range(-_cell_radius, _cell_radius + 1):
            desired[_current_cell + Vector2i(dx, dz)] = true
    for coord in _cells.keys():
        if not desired.has(coord):
            var node: Node = _cells[coord] as Node
            _cells.erase(coord)
            if node != null and is_instance_valid(node):
                node.queue_free()
    _pending_cells.clear()
    for coord in desired.keys():
        if not _cells.has(coord):
            _pending_cells.append(coord)
    if immediate:
        for coord in _pending_cells:
            var cell_coord: Vector2i = coord
            _build_cell(cell_coord)
        _pending_cells.clear()
    else:
        _pending_cells.sort_custom(Callable(self, "_pending_closer"))


func _pending_closer(a: Variant, b: Variant) -> bool:
    var ca: Vector2i = a
    var cb: Vector2i = b
    var da: int = (ca.x - _current_cell.x) * (ca.x - _current_cell.x) \
        + (ca.y - _current_cell.y) * (ca.y - _current_cell.y)
    var db: int = (cb.x - _current_cell.x) * (cb.x - _current_cell.x) \
        + (cb.y - _current_cell.y) * (cb.y - _current_cell.y)
    return da < db


func _build_cell(coord: Vector2i) -> void:
    if _cells.has(coord) or _cells_root == null:
        return
    var cell: Node3D = PropFactory.build_cell(coord)
    _cells_root.add_child(cell)
    _cells[coord] = cell


func _snap(value: float, step: float) -> float:
    return floor(value / step) * step


func _update_follow() -> void:
    if target == null or not is_instance_valid(target):
        return
    var pos: Vector3 = target.global_position
    var ground_x: float = _snap(pos.x, 16.0)
    var ground_z: float = _snap(pos.z, 16.0)
    if _ground != null:
        _ground.position = Vector3(ground_x, -0.02, ground_z)
    if _ground_body != null:
        _ground_body.position = Vector3(ground_x, 0.0, ground_z)
    var road_z: float = _snap(pos.z, 8.0)
    if _road != null:
        _road.position = Vector3(0.0, 0.02, road_z)
    for edge in _edge_lines:
        var edge_instance: MeshInstance3D = edge as MeshInstance3D
        if edge_instance != null:
            edge_instance.position.z = road_z
    for shoulder in _shoulders:
        var shoulder_instance: MeshInstance3D = shoulder as MeshInstance3D
        if shoulder_instance != null:
            shoulder_instance.position.z = road_z
    if _mountains != null:
        _mountains.position = Vector3(pos.x, 0.0, pos.z)
    if _hq != null:
        # Slight x parallax: HQ drifts a little against lateral movement,
        # but the -380 m z offset keeps it permanently out of reach.
        _hq.position = Vector3(pos.x * HQ_PARALLAX_X + HQ_OFFSET.x, 0.0, pos.z + HQ_OFFSET.z)
    if _dust != null:
        _dust.position = Vector3(pos.x, 2.6, pos.z)


func _update_dashes(force: bool) -> void:
    if target == null or not is_instance_valid(target):
        return
    var centre_segment: int = int(floor(target.global_position.z / DASH_SPACING))
    var base_segment: int = centre_segment - DASH_COUNT / 2
    if not force and _has_dash_base and base_segment == _dash_base_segment:
        return
    _has_dash_base = true
    _dash_base_segment = base_segment
    for i in range(_dashes.size()):
        var dash: MeshInstance3D = _dashes[i] as MeshInstance3D
        if dash == null:
            continue
        var segment: int = base_segment + i
        dash.position = Vector3(0.0, 0.045, float(segment) * DASH_SPACING)


func _update_patches(force: bool) -> void:
    if target == null or not is_instance_valid(target):
        return
    var centre_segment: int = int(floor(target.global_position.z / PATCH_SPACING))
    var base_segment: int = centre_segment - PATCH_COUNT / 2
    if not force and _has_patch_base and base_segment == _patch_base_segment:
        return
    _has_patch_base = true
    _patch_base_segment = base_segment
    for i in range(_patches.size()):
        var patch: MeshInstance3D = _patches[i] as MeshInstance3D
        if patch == null:
            continue
        var segment: int = base_segment + i
        var px: float = lerpf(-3.4, 3.4, _hash01(segment, 11))
        var pz: float = float(segment) * PATCH_SPACING + lerpf(-3.0, 3.0, _hash01(segment, 23))
        patch.position = Vector3(px, 0.03, pz)
        patch.rotation.y = lerpf(-0.35, 0.35, _hash01(segment, 37))
        patch.scale = Vector3(
            lerpf(0.7, 2.3, _hash01(segment, 41)), 1.0,
            lerpf(1.2, 4.2, _hash01(segment, 53)))


func _hash01(segment: int, salt: int) -> float:
    var value: float = sin(float(segment) * 12.9898 + float(salt) * 78.233) * 43758.5453
    return value - floor(value)


func _update_beacon() -> void:
    if _beacon_material == null:
        return
    var pulse: float = 0.5 + 0.5 * sin(_time * 2.6)
    _beacon_material.emission_energy_multiplier = lerpf(0.7, 3.4, pulse * pulse)
    if _beacon != null and is_instance_valid(_beacon):
        var s: float = 1.0 + 0.16 * pulse
        _beacon.scale = Vector3(s, s, s)


func _update_dust() -> void:
    if _dust == null:
        return
    # Slow gusts: sometimes the air is almost clear, sometimes a sheet of
    # dust crosses the road.
    var gust: float = 0.62 + 0.38 * sin(_time * 0.23) * sin(_time * 0.071 + 1.7)
    # CPUParticles3D has no amount_ratio (GPUParticles3D only); fade the sheet
    # of dust through the particle colour modulation instead.
    _dust.color = Color(1.0, 1.0, 1.0, clampf(gust, 0.25, 1.0))


func _update_tumbleweed(delta: float) -> void:
    if _tumbleweed == null or target == null or not is_instance_valid(target):
        return
    if not _tumble_active:
        _tumble_timer -= delta
        if _tumble_timer > 0.0:
            return
        var side: float = 1.0 if randf() < 0.5 else -1.0
        var start: Vector3 = target.global_position + Vector3(
            -side * 27.0, 0.48, -randf_range(13.0, 29.0))
        start.y = 0.48
        _tumbleweed.position = start
        _tumbleweed.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
        _tumble_velocity = Vector3(side * randf_range(4.6, 7.0), 0.0, randf_range(0.4, 1.6))
        _tumble_life = 13.0
        _tumble_active = true
        _tumbleweed.visible = true
        return

    _tumble_life -= delta
    var pos: Vector3 = _tumbleweed.position + _tumble_velocity * delta
    pos.y = 0.48 + absf(sin(_time * 5.1)) * 0.13
    _tumbleweed.position = pos
    var speed: float = _tumble_velocity.length()
    if speed > 0.01:
        var axis: Vector3 = Vector3.UP.cross(_tumble_velocity / speed)
        if axis.length_squared() > 0.0001:
            var angle: float = speed * delta / 0.48
            _tumbleweed.basis = Basis(axis.normalized(), angle) * _tumbleweed.basis
    var flat_distance: float = Vector2(
        pos.x - target.global_position.x, pos.z - target.global_position.z).length()
    if _tumble_life <= 0.0 or flat_distance > 80.0:
        _tumble_active = false
        _tumbleweed.visible = false
        _tumble_timer = randf_range(18.0, 30.0)
