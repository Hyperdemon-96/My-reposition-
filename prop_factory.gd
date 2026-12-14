class_name PropFactory
extends RefCounted

## Deterministic procedural props for the endless desert highway.
##
## The world is divided into 40 m cells. A cell node sits at coord * 40 and
## every prop inside it uses local coordinates in the range -20..20. The
## highway runs along world x = 0 towards -Z, so cells with coord.x == 0 keep
## the road and its shoulders clear. All geometry goes through MeshFactory so
## meshes and materials stay cached and shared between recycled cells.

const CELL_SIZE: float = 40.0
const VIEW_RANGE: float = 200.0
const BarrelScript: GDScript = preload("res://scripts/world/explosive_barrel.gd")

const COL_CONCRETE: Color = Color(0.58, 0.55, 0.48)
const COL_CONCRETE_DARK: Color = Color(0.42, 0.40, 0.36)
const COL_WOOD: Color = Color(0.36, 0.25, 0.16)
const COL_WOOD_DARK: Color = Color(0.24, 0.17, 0.11)
const COL_OLIVE: Color = Color(0.32, 0.36, 0.22)
const COL_OLIVE_DARK: Color = Color(0.22, 0.26, 0.16)
const COL_CANVAS: Color = Color(0.45, 0.46, 0.34)
const COL_SAND_BAG: Color = Color(0.62, 0.54, 0.38)
const COL_METAL_DARK: Color = Color(0.16, 0.16, 0.17)
const COL_GLASS: Color = Color(0.10, 0.16, 0.19)
const COL_TYRE: Color = Color(0.07, 0.07, 0.07)
const COL_AMBER: Color = Color(0.85, 0.58, 0.16)
const COL_SIGN_GREEN: Color = Color(0.13, 0.30, 0.22)
const COL_SIGN_TEXT: Color = Color(0.92, 0.90, 0.80)
const COL_FADED_RED: Color = Color(0.55, 0.20, 0.15)
const COL_FADED_TEAL: Color = Color(0.22, 0.45, 0.44)
const COL_CACTUS: Color = Color(0.25, 0.42, 0.26)
const COL_DRY_BUSH: Color = Color(0.45, 0.38, 0.20)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

static func build_cell(coord: Vector2i) -> Node3D:
    var cell: Node3D = Node3D.new()
    cell.name = "Cell_%d_%d" % [coord.x, coord.y]
    cell.position = Vector3(float(coord.x) * CELL_SIZE, 0.0, float(coord.y) * CELL_SIZE)
    var rng: RandomNumberGenerator = _make_rng(coord, 17)
    var biome: int = _biome_for(coord)

    if coord == Vector2i.ZERO:
        _build_origin_cell(cell, rng)
        return cell

    if coord.x == 0:
        _build_highway_cell(cell, coord, rng, biome)
    elif coord.x == 1 and _posmod(coord.y, 11) == 6:
        _build_gas_station(cell, rng)
        _scatter(cell, rng, biome, 4, false, _gas_station_exclusions())
    elif coord.x == -1 and _posmod(coord.y, 13) == 7:
        _build_motel(cell, rng)
        _scatter(cell, rng, biome, 4, false, _motel_exclusions())
    else:
        var count: int = rng.randi_range(9, 13)
        _scatter(cell, rng, biome, count, absi(coord.x) == 1, [])

    return cell


static func build_hq() -> Node3D:
    var hq: Node3D = Node3D.new()
    hq.name = "HQ"
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 90210
    var tower_col: Color = Color(0.16, 0.18, 0.21)
    var tower_col_b: Color = Color(0.20, 0.21, 0.23)
    var trim_col: Color = Color(0.10, 0.11, 0.13)

    # Main tower and stepped crown.
    MeshFactory.box(hq, Vector3(0.0, 36.0, 0.0), Vector3(38.0, 72.0, 30.0), tower_col, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(0.0, 74.5, 0.0), Vector3(26.0, 5.0, 22.0), tower_col_b, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(0.0, 78.5, -2.0), Vector3(15.0, 3.0, 13.0), trim_col, Vector3.ZERO, 0.0, false)
    # Flanking towers.
    MeshFactory.box(hq, Vector3(-34.0, 26.0, 4.0), Vector3(22.0, 52.0, 24.0), tower_col_b, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(-34.0, 53.5, 4.0), Vector3(17.0, 3.0, 19.0), trim_col, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(33.0, 30.0, -4.0), Vector3(25.0, 60.0, 26.0), tower_col, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(33.0, 61.5, -4.0), Vector3(19.0, 3.0, 20.0), trim_col, Vector3.ZERO, 0.0, false)
    # Low annexes tying the towers together.
    MeshFactory.box(hq, Vector3(-19.0, 9.0, 10.0), Vector3(20.0, 18.0, 18.0), tower_col_b, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(20.0, 7.0, 12.0), Vector3(18.0, 14.0, 16.0), tower_col_b, Vector3.ZERO, 0.0, false)

    _hq_windows(hq, rng, Vector3(0.0, 0.0, 15.15), 7, 10, 5.0, 6.4, 9.0)
    _hq_windows(hq, rng, Vector3(-34.0, 0.0, 16.15), 4, 7, 4.6, 6.2, 8.0)
    _hq_windows(hq, rng, Vector3(33.0, 0.0, 9.15), 5, 8, 4.6, 6.4, 9.0)

    # Perimeter wall, gate and corner watch towers facing the highway (+Z).
    MeshFactory.box(hq, Vector3(0.0, 7.0, 36.0), Vector3(118.0, 14.0, 5.0), Color(0.23, 0.23, 0.22), Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(0.0, 14.6, 36.0), Vector3(118.0, 1.2, 6.0), trim_col, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(0.0, 6.0, 38.8), Vector3(16.0, 12.0, 0.8), Color(0.06, 0.07, 0.08), Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(0.0, 13.2, 38.9), Vector3(17.0, 1.0, 0.7), COL_AMBER, Vector3.ZERO, 0.35, false)
    for side in [-1.0, 1.0]:
        var tx: float = side * 56.0
        MeshFactory.cylinder(hq, Vector3(tx, 12.0, 36.0), 6.5, 7.5, 24.0, tower_col_b, Vector3.ZERO, 0.0, 10, false)
        MeshFactory.cylinder(hq, Vector3(tx, 25.0, 36.0), 8.0, 8.0, 2.0, trim_col, Vector3.ZERO, 0.0, 10, false)
        MeshFactory.box(hq, Vector3(tx, 27.0, 38.0), Vector3(2.4, 1.6, 1.2), Color(1.0, 0.85, 0.55), Vector3.ZERO, 1.6, false)
        MeshFactory.box(hq, Vector3(side * 30.0, 16.5, 38.8), Vector3(3.2, 1.0, 0.5), Color(1.0, 0.80, 0.48), Vector3.ZERO, 1.2, false)

    # Communications mast, cross arms, dish and the pulsing beacon.
    MeshFactory.cylinder(hq, Vector3(0.0, 94.0, -2.0), 0.35, 0.9, 30.0, trim_col, Vector3.ZERO, 0.0, 8, false)
    MeshFactory.box(hq, Vector3(0.0, 98.0, -2.0), Vector3(13.0, 0.5, 0.5), trim_col, Vector3.ZERO, 0.0, false)
    MeshFactory.box(hq, Vector3(0.0, 104.0, -2.0), Vector3(8.0, 0.5, 0.5), trim_col, Vector3.ZERO, 0.0, false)
    MeshFactory.cylinder(hq, Vector3(-34.0, 60.0, 4.0), 0.25, 0.6, 13.0, trim_col, Vector3.ZERO, 0.0, 8, false)
    var dish: MeshInstance3D = MeshFactory.sphere(
        hq, Vector3(33.0, 67.0, -4.0), 5.5, Vector3(1.0, 1.0, 0.32),
        Color(0.55, 0.56, 0.55), Vector3(-0.7, 0.4, 0.0), 0.0, false)
    dish.name = "HQDish"

    var beacon: MeshInstance3D = MeshFactory.sphere(
        hq, Vector3(0.0, 110.0, -2.0), 1.7, Vector3.ONE,
        Color(1.0, 0.16, 0.10), Vector3.ZERO, 2.4, false)
    beacon.name = "HQBeacon"
    # Unique material: EndlessTerrain pulses its emission every frame and must
    # not disturb every other red emissive prop sharing the cached material.
    var beacon_mat: StandardMaterial3D = MeshFactory.material(Color(1.0, 0.16, 0.10), 0.4, 0.0, 2.4, true)
    beacon_mat.emission_enabled = true
    beacon_mat.emission = Color(1.0, 0.16, 0.10)
    beacon_mat.emission_energy_multiplier = 2.4
    beacon.material_override = beacon_mat
    return hq


static func build_mountain_ring() -> Node3D:
    var ring: Node3D = Node3D.new()
    ring.name = "MountainRing"
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 4711
    var count: int = 14
    for i in range(count):
        var angle: float = TAU * float(i) / float(count) + rng.randf_range(-0.08, 0.08)
        var radius: float = rng.randf_range(295.0, 345.0)
        var height: float = rng.randf_range(52.0, 112.0)
        var base_radius: float = rng.randf_range(68.0, 118.0)
        var pos: Vector3 = Vector3(sin(angle) * radius, height * 0.5 - 4.0, cos(angle) * radius)
        var tone: float = rng.randf()
        var col: Color = Color(0.42, 0.33, 0.30).lerp(Color(0.55, 0.43, 0.36), tone)
        if i % 3 == 0:
            col = col.lerp(Color(0.48, 0.40, 0.44), 0.45)
        var peak: MeshInstance3D = MeshFactory.cylinder(
            ring, pos, rng.randf_range(2.0, 9.0), base_radius, height, col,
            Vector3(0.0, angle + rng.randf_range(-0.4, 0.4), 0.0), 0.0, 7, false)
        # Flatten each cone tangentially so the ring reads as ridges, not cones.
        peak.scale = Vector3(1.0, 1.0, rng.randf_range(0.48, 0.68))
        # A smaller shoulder peak breaks up the silhouette.
        var shoulder_angle: float = angle + rng.randf_range(0.10, 0.20)
        var shoulder_h: float = height * rng.randf_range(0.45, 0.7)
        var shoulder_pos: Vector3 = Vector3(
            sin(shoulder_angle) * (radius + rng.randf_range(-18.0, 18.0)),
            shoulder_h * 0.5 - 4.0,
            cos(shoulder_angle) * (radius + rng.randf_range(-18.0, 18.0)))
        var shoulder: MeshInstance3D = MeshFactory.cylinder(
            ring, shoulder_pos, 3.0, base_radius * 0.55, shoulder_h,
            col.darkened(0.08), Vector3(0.0, shoulder_angle, 0.0), 0.0, 7, false)
        shoulder.scale = Vector3(1.0, 1.0, 0.55)
    return ring


# ---------------------------------------------------------------------------
# Cell layouts
# ---------------------------------------------------------------------------

static func _build_origin_cell(cell: Node3D, rng: RandomNumberGenerator) -> void:
    # Sparse and safe: nothing hostile, explosive or blocking near spawn.
    _add_power_pole(cell, rng)
    _add_sign(cell, Vector3(6.9, 0.0, -14.0), 0.0, "DEAD MILE", COL_SIGN_GREEN, COL_SIGN_TEXT)
    _add_rock(cell, Vector3(-11.0, 0.0, -9.0), rng, false)
    _add_rock(cell, Vector3(13.0, 0.0, 7.0), rng, false)
    _add_cactus(cell, Vector3(-14.0, 0.0, 5.0), rng)
    _add_bush(cell, Vector3(10.5, 0.0, -16.0), rng)
    _add_crates(cell, Vector3(-9.5, 0.0, 13.0), rng, 2)
    _add_debris(cell, Vector3(12.0, 0.0, 15.0), rng)


static func _build_highway_cell(cell: Node3D, coord: Vector2i, rng: RandomNumberGenerator, biome: int) -> void:
    _add_power_pole(cell, rng)
    var placed: Array = [Vector3(8.0, 0.0, 0.0)]
    var is_checkpoint: bool = _posmod(coord.y, 9) == 4 and coord.y != 0
    if is_checkpoint:
        _build_checkpoint(cell, rng)
        placed.append(Vector3(0.0, 0.0, 0.0))
        placed.append(Vector3(9.0, 0.0, -6.0))
        placed.append(Vector3(-8.5, 0.0, -10.0))
        _scatter(cell, rng, biome, 4, true, placed)
        return

    if rng.randf() < 0.62:
        var side: float = 1.0 if rng.randf() < 0.5 else -1.0
        var sign_pos: Vector3 = Vector3(side * 6.9, 0.0, rng.randf_range(-16.0, 16.0))
        _add_sign(cell, sign_pos, 0.0, _sign_text(coord, rng), COL_SIGN_GREEN, COL_SIGN_TEXT)
        placed.append(sign_pos)

    # Occasional wreck actually on the asphalt; the road is 9 m wide so a
    # single car never fully blocks it.
    if rng.randf() < 0.16:
        var wreck_pos: Vector3 = Vector3(rng.randf_range(-2.4, 2.4), 0.0, rng.randf_range(-14.0, 14.0))
        var facing: float = 0.0 if rng.randf() < 0.5 else PI
        _add_wreck(cell, wreck_pos, facing + rng.randf_range(-0.35, 0.35), rng)
        placed.append(wreck_pos)

    _scatter(cell, rng, biome, rng.randi_range(6, 9), true, placed)


static func _sign_text(coord: Vector2i, rng: RandomNumberGenerator) -> String:
    var roll: float = rng.randf()
    if roll < 0.24:
        return "MILE %d" % absi(coord.y)
    if roll < 0.44:
        return "HQ ^"
    if roll < 0.62:
        return "EVAC ROUTE"
    if roll < 0.80:
        return "NO EXIT"
    return "DEAD MILE"


static func _build_checkpoint(cell: Node3D, rng: RandomNumberGenerator) -> void:
    # Staggered barriers force a slalom but always leave a gap.
    _add_barrier(cell, Vector3(-3.1, 0.0, 1.5), 0.06)
    _add_barrier(cell, Vector3(3.1, 0.0, -4.5), -0.05)
    _add_cone(cell, Vector3(1.8, 0.0, 4.5))
    _add_cone(cell, Vector3(-1.6, 0.0, -1.5))
    _add_cone(cell, Vector3(0.6, 0.0, -8.0))
    # Sandbag nests either side of the road.
    _add_sandbag_line(cell, Vector3(-6.6, 0.0, 3.0), PI * 0.5, 4.4, rng)
    _add_sandbag_line(cell, Vector3(6.6, 0.0, -9.0), PI * 0.5, 4.4, rng)
    _add_sandbag_line(cell, Vector3(-7.4, 0.0, -3.0), 0.15, 3.6, rng)
    # Watch post overlooking the road from the east shoulder.
    _add_watch_post(cell, Vector3(10.5, 0.0, -6.0), PI * 0.5)
    # Abandoned military truck on the west shoulder.
    _add_truck(cell, Vector3(-9.0, 0.0, -11.0), rng.randf_range(-0.10, 0.10), rng)
    _add_crates(cell, Vector3(-7.6, 0.0, 8.0), rng, 3)
    _add_crates(cell, Vector3(8.2, 0.0, 10.5), rng, 2)
    _add_barrel(cell, Vector3(7.4, 0.0, 6.4), rng.randf_range(0.0, TAU))
    _add_barrel(cell, Vector3(8.15, 0.0, 7.1), rng.randf_range(0.0, TAU))
    _add_barrel(cell, Vector3(-6.9, 0.0, -7.6), rng.randf_range(0.0, TAU))
    _add_sign(cell, Vector3(6.9, 0.0, 13.0), 0.0, "EVAC ROUTE", COL_SIGN_GREEN, COL_SIGN_TEXT)
    _add_tent(cell, Vector3(-12.5, 0.0, 4.0), 0.7, rng)
    _add_debris(cell, Vector3(-5.8, 0.0, -13.0), rng)


static func _gas_station_exclusions() -> Array:
    return [
        Vector3(-6.0, 0.0, -8.0), Vector3(-13.0, 0.0, 5.0),
        Vector3(-16.0, 0.0, 13.0), Vector3(-11.0, 0.0, -2.0),
    ]


static func _build_gas_station(cell: Node3D, rng: RandomNumberGenerator) -> void:
    # Shop ruin, front (+Z) facing the canopy and the approaching player.
    var shop: Node3D = _group(cell, Vector3(-6.0, 0.0, -8.0), 0.0, "GasShop")
    _static_box(shop, Vector3(0.0, 0.05, 0.0), Vector3(11.4, 0.1, 8.4), COL_CONCRETE_DARK, Vector3.ZERO, false)
    _static_box(shop, Vector3(0.0, 1.8, -4.0), Vector3(11.0, 3.6, 0.4), COL_CONCRETE)
    _static_box(shop, Vector3(-5.5, 1.8, 0.0), Vector3(0.4, 3.6, 8.4), COL_CONCRETE)
    _static_box(shop, Vector3(5.5, 1.3, -1.0), Vector3(0.4, 2.6, 6.4), COL_CONCRETE_DARK)
    for px in [-5.0, -1.9, 1.9, 5.0]:
        _static_box(shop, Vector3(px, 1.8, 4.0), Vector3(1.1, 3.6, 0.4), COL_CONCRETE)
    _static_box(shop, Vector3(0.0, 3.25, 4.0), Vector3(11.0, 0.7, 0.4), COL_CONCRETE)
    # Broken windows: dark panes in two bays, open hole in the middle bay.
    _box(shop, Vector3(-3.45, 1.7, 4.02), Vector3(2.0, 1.7, 0.08), COL_GLASS, Vector3.ZERO, 0.0, false)
    _box(shop, Vector3(3.45, 1.7, 4.02), Vector3(2.0, 1.7, 0.08), COL_GLASS, Vector3.ZERO, 0.05, false)
    # Roof: intact slab plus a collapsed corner hanging into the shop.
    _box(shop, Vector3(-1.6, 3.85, -0.6), Vector3(8.2, 0.3, 7.4), COL_CONCRETE_DARK)
    _box(shop, Vector3(3.9, 3.15, 1.8), Vector3(3.6, 0.25, 4.6), COL_CONCRETE_DARK, Vector3(0.32, 0.0, -0.18))
    # Fascia band and lettering.
    _box(shop, Vector3(0.0, 4.35, 4.05), Vector3(9.0, 0.95, 0.18), COL_FADED_RED)
    _add_label(shop, Vector3(0.0, 4.35, 4.22), "GAS - FOOD", 0.62, COL_SIGN_TEXT)
    # Interior shelving and counter, visible through the openings.
    _box(shop, Vector3(-3.2, 0.75, -2.6), Vector3(3.6, 1.5, 0.6), COL_OLIVE_DARK)
    _box(shop, Vector3(2.8, 0.55, 1.6), Vector3(3.0, 1.1, 0.9), COL_WOOD)
    _add_crates(shop, Vector3(4.0, 0.0, -2.8), rng, 2)
    _add_debris(shop, Vector3(0.0, 0.0, 2.6), rng)

    # Forecourt canopy closer to the road, with pumps beneath.
    var canopy: Node3D = _group(cell, Vector3(-13.0, 0.0, 5.0), 0.0, "GasCanopy")
    for px in [-4.6, 4.6]:
        for pz in [-2.8, 2.8]:
            _cylinder(canopy, Vector3(px, 2.15, pz), 0.16, 0.16, 4.3, COL_METAL_DARK, Vector3.ZERO, 0.0, 8, true)
            var leg_body: StaticBody3D = _collider(canopy, Vector3(px, 0.0, pz), 0.0)
            MeshFactory.add_collision_cylinder(leg_body, Vector3(0.0, 2.15, 0.0), 0.24, 4.3)
    _box(canopy, Vector3(0.0, 4.45, 0.0), Vector3(11.0, 0.35, 7.6), COL_CONCRETE)
    _box(canopy, Vector3(0.0, 4.18, 3.82), Vector3(11.0, 0.55, 0.14), COL_FADED_RED, Vector3.ZERO, 0.0, false)
    _box(canopy, Vector3(0.0, 4.18, -3.82), Vector3(11.0, 0.55, 0.14), COL_FADED_RED, Vector3.ZERO, 0.0, false)
    for lx in [-3.4, 0.0, 3.4]:
        _box(canopy, Vector3(lx, 4.24, 0.0), Vector3(1.4, 0.08, 0.5), Color(1.0, 0.88, 0.62), Vector3.ZERO, 0.9, false)
    _add_pump(canopy, Vector3(-2.2, 0.0, 0.0), rng)
    _add_pump(canopy, Vector3(2.2, 0.0, 0.0), rng)
    _add_barrel(canopy, Vector3(-3.6, 0.0, 1.9), 0.4)
    _add_wreck(cell, Vector3(-12.0, 0.0, 13.5), 1.35, rng)

    # Tall roadside sign.
    var sign: Node3D = _group(cell, Vector3(-16.5, 0.0, -3.0), 0.0, "GasSign")
    _cylinder(sign, Vector3(0.0, 4.0, 0.0), 0.13, 0.16, 8.0, COL_METAL_DARK, Vector3.ZERO, 0.0, 8, true)
    _box(sign, Vector3(0.0, 7.6, 0.0), Vector3(3.0, 1.7, 0.16), COL_FADED_TEAL)
    _add_label(sign, Vector3(0.0, 7.6, 0.12), "GAS", 1.05, COL_SIGN_TEXT)
    _box(sign, Vector3(0.0, 6.35, 0.0), Vector3(2.2, 0.7, 0.14), COL_FADED_RED)
    _add_label(sign, Vector3(0.0, 6.35, 0.11), "EAT", 0.45, COL_SIGN_TEXT)
    _add_barrel(cell, Vector3(-1.5, 0.0, -3.2), 1.1)
    _add_crates(cell, Vector3(-12.5, 0.0, -6.0), rng, 2)


static func _motel_exclusions() -> Array:
    return [
        Vector3(5.0, 0.0, 0.0), Vector3(15.0, 0.0, 11.0),
        Vector3(12.0, 0.0, -9.0), Vector3(11.0, 0.0, 3.0),
    ]


static func _build_motel(cell: Node3D, rng: RandomNumberGenerator) -> void:
    # Room block running along Z; doors and windows face +X, towards the road.
    var motel: Node3D = _group(cell, Vector3(5.0, 0.0, 0.0), 0.0, "Motel")
    _static_box(motel, Vector3(-3.0, 1.7, 0.0), Vector3(0.4, 3.4, 18.0), Color(0.62, 0.52, 0.42))
    _static_box(motel, Vector3(0.0, 1.7, -9.0), Vector3(6.4, 3.4, 0.4), Color(0.62, 0.52, 0.42))
    _static_box(motel, Vector3(0.0, 1.15, 9.0), Vector3(6.4, 2.3, 0.4), Color(0.55, 0.46, 0.38))
    _static_box(motel, Vector3(3.0, 3.0, 0.0), Vector3(0.35, 0.85, 18.0), Color(0.62, 0.52, 0.42))
    for i in range(7):
        var pz: float = -9.0 + float(i) * 3.0
        _static_box(motel, Vector3(3.0, 1.3, pz), Vector3(0.35, 2.6, 0.75), Color(0.62, 0.52, 0.42))
    for i in range(6):
        var rz: float = -7.5 + float(i) * 3.0
        var door_col: Color = COL_FADED_TEAL if i % 2 == 0 else COL_FADED_RED
        if i == 3:
            # One door hanging open into darkness.
            _box(motel, Vector3(3.02, 1.05, rz), Vector3(0.08, 2.1, 0.95), Color(0.05, 0.05, 0.05), Vector3.ZERO, 0.0, false)
            _box(motel, Vector3(3.45, 1.05, rz - 0.75), Vector3(0.07, 2.1, 0.95), door_col, Vector3(0.0, 0.9, 0.0), 0.0, false)
        else:
            _box(motel, Vector3(3.05, 1.05, rz - 0.65), Vector3(0.08, 2.1, 0.95), door_col, Vector3.ZERO, 0.0, false)
        var win_glow: float = 0.55 if i == 1 else 0.0
        _box(motel, Vector3(3.05, 1.75, rz + 0.65), Vector3(0.08, 1.05, 1.15), COL_GLASS, Vector3.ZERO, win_glow, false)
    # Roof with a collapsed southern end, walkway and its posts.
    _box(motel, Vector3(0.0, 3.6, -2.5), Vector3(7.2, 0.3, 13.5), Color(0.34, 0.26, 0.20))
    _box(motel, Vector3(0.4, 3.05, 6.8), Vector3(7.0, 0.26, 5.4), Color(0.34, 0.26, 0.20), Vector3(0.16, 0.0, 0.05))
    _static_box(motel, Vector3(4.1, 0.08, 0.0), Vector3(2.2, 0.16, 18.4), COL_CONCRETE, Vector3.ZERO, false)
    _box(motel, Vector3(4.2, 2.85, 0.0), Vector3(2.6, 0.14, 18.4), Color(0.40, 0.32, 0.25))
    for i in range(5):
        var pz2: float = -8.0 + float(i) * 4.0
        _cylinder(motel, Vector3(5.2, 1.42, pz2), 0.07, 0.07, 2.85, COL_METAL_DARK, Vector3.ZERO, 0.0, 6, false)

    # Tall sign, dry pool and lot dressing nearer the road.
    var sign: Node3D = _group(cell, Vector3(15.0, 0.0, 11.0), 0.0, "MotelSign")
    _cylinder(sign, Vector3(0.0, 4.5, 0.0), 0.14, 0.18, 9.0, COL_METAL_DARK, Vector3.ZERO, 0.0, 8, true)
    _box(sign, Vector3(0.0, 8.3, 0.0), Vector3(4.6, 1.6, 0.18), COL_FADED_TEAL)
    _add_label(sign, Vector3(0.0, 8.3, 0.14), "MOTEL", 0.95, COL_SIGN_TEXT)
    _box(sign, Vector3(0.0, 7.05, 0.0), Vector3(3.4, 0.75, 0.15), Color(0.20, 0.16, 0.14))
    _add_label(sign, Vector3(0.0, 7.05, 0.12), "NO VACANCY", 0.42, Color(1.0, 0.45, 0.30))
    var pool: Node3D = _group(cell, Vector3(12.0, 0.0, -9.0), 0.12, "MotelPool")
    _box(pool, Vector3(0.0, 0.05, 0.0), Vector3(6.4, 0.1, 4.2), Color(0.45, 0.62, 0.58), Vector3.ZERO, 0.0, false)
    _box(pool, Vector3(0.0, 0.22, -2.2), Vector3(6.8, 0.44, 0.35), COL_CONCRETE, Vector3.ZERO, 0.0, false)
    _box(pool, Vector3(0.0, 0.22, 2.2), Vector3(6.8, 0.44, 0.35), COL_CONCRETE, Vector3.ZERO, 0.0, false)
    _box(pool, Vector3(-3.4, 0.22, 0.0), Vector3(0.35, 0.44, 4.7), COL_CONCRETE, Vector3.ZERO, 0.0, false)
    _box(pool, Vector3(3.4, 0.22, 0.0), Vector3(0.35, 0.44, 4.7), COL_CONCRETE, Vector3.ZERO, 0.0, false)
    _add_debris(pool, Vector3(0.5, 0.1, 0.0), rng)
    _add_wreck(cell, Vector3(12.5, 0.0, 3.0), -0.25, rng)
    _add_barrel(cell, Vector3(10.8, 0.0, -2.5), 0.8)
    _add_crates(cell, Vector3(10.5, 0.0, 8.2), rng, 2)


static func _hq_windows(parent: Node3D, rng: RandomNumberGenerator, origin: Vector3, cols: int, rows: int, dx: float, dy: float, base_y: float) -> void:
    for row in range(rows):
        for col in range(cols):
            if rng.randf() < 0.42:
                continue
            var warm: bool = rng.randf() < 0.75
            var colr: Color = Color(1.0, 0.78, 0.45) if warm else Color(0.75, 0.85, 0.90)
            var px: float = origin.x + (float(col) - float(cols - 1) * 0.5) * dx
            var py: float = base_y + float(row) * dy
            MeshFactory.box(parent, Vector3(px, py, origin.z), Vector3(1.7, 2.3, 0.18), colr,
                Vector3.ZERO, rng.randf_range(0.6, 1.3), false)


# ---------------------------------------------------------------------------
# Scatter
# ---------------------------------------------------------------------------

static func _scatter(cell: Node3D, rng: RandomNumberGenerator, biome: int, count: int, highway: bool, placed_in: Array) -> void:
    var placed: Array = placed_in.duplicate()
    for i in range(count):
        var pos: Vector3 = _find_spot(rng, highway, placed)
        placed.append(pos)
        _scatter_one(cell, pos, rng, biome, highway)


static func _find_spot(rng: RandomNumberGenerator, highway: bool, placed: Array) -> Vector3:
    var best: Vector3 = Vector3(12.0, 0.0, 12.0)
    var best_clearance: float = -1.0
    for attempt in range(7):
        var candidate: Vector3
        if highway:
            var side: float = 1.0 if rng.randf() < 0.5 else -1.0
            candidate = Vector3(side * rng.randf_range(7.0, 18.0), 0.0, rng.randf_range(-18.0, 18.0))
        else:
            candidate = Vector3(rng.randf_range(-18.0, 18.0), 0.0, rng.randf_range(-18.0, 18.0))
        var clearance: float = 999.0
        for other in placed:
            var other_pos: Vector3 = other
            var flat: Vector2 = Vector2(candidate.x - other_pos.x, candidate.z - other_pos.z)
            clearance = minf(clearance, flat.length())
        if clearance > best_clearance:
            best_clearance = clearance
            best = candidate
        if clearance >= 4.0:
            break
    return best


static func _scatter_one(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator, biome: int, near_road: bool) -> void:
    var roll: float = rng.randf()
    # Biome shifts the mix: 0 desert, 1 rocky, 2 scrub, 3 ruins.
    if biome == 1:
        roll -= 0.10
    elif biome == 3:
        roll += 0.10
    if roll < 0.20:
        _add_rock(parent, pos, rng, biome == 1 and rng.randf() < 0.4)
    elif roll < 0.35:
        if biome == 2:
            _add_bush(parent, pos, rng)
        else:
            _add_cactus(parent, pos, rng)
    elif roll < 0.49:
        if rng.randf() < 0.22:
            _add_dead_tree(parent, pos, rng)
        else:
            _add_bush(parent, pos, rng)
    elif roll < 0.62:
        _add_debris(parent, pos, rng)
    elif roll < 0.71:
        _add_ruin_wall(parent, pos, rng.randf_range(0.0, TAU), rng)
    elif roll < 0.79:
        _add_crates(parent, pos, rng, rng.randi_range(1, 3))
    elif roll < 0.86:
        if near_road or rng.randf() < 0.5:
            _add_wreck(parent, pos, rng.randf_range(0.0, TAU), rng)
        else:
            _add_rock(parent, pos, rng, true)
    elif roll < 0.91:
        _add_barrel(parent, pos, rng.randf_range(0.0, TAU))
        if rng.randf() < 0.45:
            _add_barrel(parent, pos + Vector3(rng.randf_range(0.8, 1.3), 0.0, rng.randf_range(-0.5, 0.5)), rng.randf_range(0.0, TAU))
    elif roll < 0.95:
        if near_road:
            _add_tent(parent, pos, rng.randf_range(0.0, TAU), rng)
        else:
            _add_dead_tree(parent, pos, rng)
    else:
        _add_sandbag_line(parent, pos, rng.randf_range(0.0, TAU), rng.randf_range(2.8, 4.2), rng)


# ---------------------------------------------------------------------------
# Individual props
# ---------------------------------------------------------------------------

static func _add_rock(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator, big: bool) -> void:
    var s: float = snappedf(rng.randf_range(1.5, 2.5) if big else rng.randf_range(0.45, 1.25), 0.1)
    var group: Node3D = _group(parent, pos, rng.randf_range(0.0, TAU), "Rock")
    var col: Color = _rock_color(rng)
    _sphere(group, Vector3(0.0, 0.30 * s, 0.0), 0.72, Vector3(1.25 * s, 0.68 * s, 0.95 * s), col,
        Vector3(0.0, 0.0, rng.randf_range(-0.15, 0.15)), s > 0.7)
    _sphere(group, Vector3(0.55 * s, 0.20 * s, 0.30 * s), 0.5, Vector3(0.8 * s, 0.5 * s, 0.7 * s),
        col.darkened(0.10), Vector3.ZERO, false)
    if s > 1.15:
        var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
        MeshFactory.add_collision_box(body, Vector3(0.0, 0.42 * s, 0.0), Vector3(1.65 * s, 0.95 * s, 1.30 * s))


static func _add_cactus(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rng.randf_range(0.0, TAU), "Cactus")
    var height: float = snappedf(rng.randf_range(1.4, 2.7), 0.15)
    var col: Color = COL_CACTUS.darkened(snappedf(rng.randf_range(0.0, 0.18), 0.06))
    _capsule(group, Vector3(0.0, height * 0.5, 0.0), 0.18, height, col, Vector3.ZERO, false)
    var arms: int = rng.randi_range(1, 2)
    for i in range(arms):
        var side: float = 1.0 if i == 0 else -1.0
        if rng.randf() < 0.5:
            side = -side
        var arm_y: float = height * rng.randf_range(0.45, 0.62)
        var arm_h: float = rng.randf_range(0.5, 0.9)
        _beam(group, Vector3(0.0, arm_y, 0.0), Vector3(side * 0.44, arm_y + 0.05, 0.0), 0.11, col, false)
        _capsule(group, Vector3(side * 0.44, arm_y + arm_h * 0.5, 0.0), 0.11, arm_h + 0.2, col, Vector3.ZERO, false)
    if rng.randf() < 0.3:
        _sphere(group, Vector3(0.0, height + 0.06, 0.0), 0.09, Vector3.ONE, Color(0.85, 0.45, 0.40), Vector3.ZERO, false)


static func _add_bush(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rng.randf_range(0.0, TAU), "Bush")
    for i in range(5):
        var angle: float = TAU * float(i) / 5.0 + rng.randf_range(-0.4, 0.4)
        var reach: float = rng.randf_range(0.45, 0.85)
        var tip: Vector3 = Vector3(sin(angle) * reach, rng.randf_range(0.45, 0.85), cos(angle) * reach)
        _beam(group, Vector3(0.0, 0.05, 0.0), tip, 0.028, COL_WOOD_DARK, false)
    _sphere(group, Vector3(0.0, 0.42, 0.0), 0.55, Vector3(1.15, 0.62, 1.15), COL_DRY_BUSH, Vector3.ZERO, false)
    _sphere(group, Vector3(0.35, 0.30, 0.2), 0.4, Vector3(0.9, 0.55, 0.9), COL_DRY_BUSH.darkened(0.15), Vector3.ZERO, false)


static func _add_dead_tree(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rng.randf_range(0.0, TAU), "DeadTree")
    group.rotation.z = rng.randf_range(-0.07, 0.07)
    var height: float = snappedf(rng.randf_range(2.6, 3.8), 0.2)
    _cylinder(group, Vector3(0.0, height * 0.5, 0.0), 0.09, 0.24, height, Color(0.32, 0.26, 0.20),
        Vector3.ZERO, 0.0, 7, false)
    for i in range(4):
        var angle: float = TAU * float(i) / 4.0 + rng.randf_range(-0.5, 0.5)
        var start: Vector3 = Vector3(0.0, height * rng.randf_range(0.62, 0.9), 0.0)
        var tip: Vector3 = start + Vector3(sin(angle) * rng.randf_range(0.8, 1.4),
            rng.randf_range(0.5, 1.1), cos(angle) * rng.randf_range(0.8, 1.4))
        _beam(group, start, tip, 0.045, Color(0.32, 0.26, 0.20), false)
        _beam(group, tip, tip + Vector3(sin(angle + 0.6) * 0.55, 0.45, cos(angle + 0.6) * 0.55),
            0.025, COL_WOOD_DARK, false)
    var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
    MeshFactory.add_collision_cylinder(body, Vector3(0.0, height * 0.5, 0.0), 0.30, height)


static func _add_debris(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rng.randf_range(0.0, TAU), "Debris")
    var pieces: int = rng.randi_range(2, 4)
    for i in range(pieces):
        var col: Color = COL_CONCRETE_DARK
        var pick: float = rng.randf()
        if pick < 0.35:
            col = _rust_color(rng)
        elif pick < 0.6:
            col = COL_WOOD
        var size: Vector3 = Vector3(
            snappedf(rng.randf_range(0.5, 1.5), 0.15),
            snappedf(rng.randf_range(0.06, 0.16), 0.02),
            snappedf(rng.randf_range(0.3, 0.8), 0.1)
        )
        var offset: Vector3 = Vector3(rng.randf_range(-0.8, 0.8), size.y * 0.5 + 0.02, rng.randf_range(-0.8, 0.8))
        _box(group, offset, size, col, Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.0, TAU), rng.randf_range(-0.12, 0.12)), 0.0, false)


static func _add_crates(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator, count: int) -> void:
    var group: Node3D = _group(parent, pos, rng.randf_range(0.0, TAU), "Crates")
    var spots: Array = [Vector3(0.0, 0.45, 0.0), Vector3(0.98, 0.45, 0.15), Vector3(0.25, 1.35, -0.05)]
    for i in range(mini(count, 3)):
        var spot: Vector3 = spots[i]
        var col: Color = COL_OLIVE if i % 2 == 0 else COL_WOOD
        _static_box(group, spot, Vector3(0.9, 0.9, 0.9), col, Vector3(0.0, rng.randf_range(-0.12, 0.12), 0.0))
        _box(group, spot + Vector3(0.0, 0.28, 0.47), Vector3(0.92, 0.12, 0.04), col.darkened(0.22), Vector3.ZERO, 0.0, false)
        _box(group, spot + Vector3(0.0, -0.28, 0.47), Vector3(0.92, 0.12, 0.04), col.darkened(0.22), Vector3.ZERO, 0.0, false)
        _box(group, spot + Vector3(0.0, 0.47, 0.0), Vector3(0.92, 0.04, 0.2), col.darkened(0.18), Vector3.ZERO, 0.0, false)


static func _add_ruin_wall(parent: Node3D, pos: Vector3, rot_y: float, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rot_y, "RuinWall")
    var length: float = rng.randf_range(4.0, 6.5)
    var segments: int = 3
    var seg_len: float = length / float(segments)
    for i in range(segments):
        var sx: float = -length * 0.5 + seg_len * (float(i) + 0.5)
        var height: float = rng.randf_range(1.1, 3.1)
        if i == 1 and rng.randf() < 0.55:
            # Window opening: two pillars and a lintel.
            _static_box(group, Vector3(sx - seg_len * 0.36, height * 0.5, 0.0), Vector3(seg_len * 0.28, height, 0.36), COL_CONCRETE)
            _static_box(group, Vector3(sx + seg_len * 0.36, height * 0.5, 0.0), Vector3(seg_len * 0.28, height, 0.36), COL_CONCRETE)
            _static_box(group, Vector3(sx, height - 0.25, 0.0), Vector3(seg_len, 0.5, 0.36), COL_CONCRETE_DARK)
            _static_box(group, Vector3(sx, 0.35, 0.0), Vector3(seg_len, 0.7, 0.36), COL_CONCRETE)
        else:
            _static_box(group, Vector3(sx, height * 0.5, 0.0), Vector3(seg_len + 0.04, height, 0.36),
                COL_CONCRETE if i % 2 == 0 else COL_CONCRETE_DARK)
        if rng.randf() < 0.6:
            _beam(group, Vector3(sx, height, 0.0),
                Vector3(sx + rng.randf_range(-0.3, 0.3), height + rng.randf_range(0.4, 0.8), 0.1),
                0.025, _rust_color(rng), false)
    _add_debris(group, Vector3(0.0, 0.0, 0.8), rng)


static func _add_tent(parent: Node3D, pos: Vector3, rot_y: float, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rot_y, "Tent")
    var col: Color = COL_CANVAS.darkened(rng.randf_range(0.0, 0.2))
    _box(group, Vector3(-0.52, 0.72, 0.0), Vector3(1.4, 0.08, 2.7), col, Vector3(0.0, 0.0, 0.82))
    _box(group, Vector3(0.52, 0.72, 0.0), Vector3(1.4, 0.08, 2.7), col.darkened(0.08), Vector3(0.0, 0.0, -0.82))
    _box(group, Vector3(0.0, 0.55, -1.32), Vector3(1.5, 1.1, 0.08), col.darkened(0.15))
    _box(group, Vector3(0.0, 0.5, 1.34), Vector3(0.95, 1.0, 0.06), Color(0.08, 0.09, 0.07), Vector3.ZERO, 0.0, false)
    _capsule(group, Vector3(0.55, 0.16, 1.7), 0.16, 0.95, COL_OLIVE_DARK, Vector3(PI * 0.5, 0.0, 0.0), false)
    var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
    MeshFactory.add_collision_box(body, Vector3(0.0, 0.65, 0.0), Vector3(2.0, 1.3, 2.7))


static func _add_wreck(parent: Node3D, pos: Vector3, rot_y: float, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rot_y, "Wreck")
    group.rotation.z = rng.randf_range(-0.045, 0.045)
    var burnt: bool = rng.randf() < 0.22
    var paint: Color = Color(0.13, 0.12, 0.11) if burnt else _rust_color(rng)
    # Front of the car faces local -Z, matching the model-forward convention.
    _box(group, Vector3(0.0, 0.55, 0.0), Vector3(1.82, 0.58, 4.25), paint)
    _box(group, Vector3(0.0, 0.88, -1.55), Vector3(1.7, 0.16, 1.15), paint.darkened(0.12), Vector3(0.06, 0.0, 0.0), 0.0, false)
    _box(group, Vector3(0.0, 1.08, 0.25), Vector3(1.62, 0.55, 2.0), paint.darkened(0.08))
    _box(group, Vector3(0.0, 1.12, 0.25), Vector3(1.68, 0.34, 1.9), COL_GLASS, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 1.42, 0.25), Vector3(1.55, 0.1, 1.85), paint.darkened(0.18), Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 0.38, -2.16), Vector3(1.86, 0.24, 0.12), COL_METAL_DARK, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 0.42, 2.16), Vector3(1.86, 0.24, 0.12), COL_METAL_DARK, Vector3.ZERO, 0.0, false)
    for side in [-1.0, 1.0]:
        var lamp_col: Color = Color(0.85, 0.80, 0.62) if rng.randf() < 0.5 else COL_METAL_DARK
        _box(group, Vector3(side * 0.62, 0.68, -2.14), Vector3(0.38, 0.18, 0.06), lamp_col, Vector3.ZERO, 0.08, false)
        _box(group, Vector3(side * 0.62, 0.68, 2.14), Vector3(0.38, 0.16, 0.06), COL_FADED_RED, Vector3.ZERO, 0.0, false)
        _box(group, Vector3(side * 0.93, 0.62, 0.1), Vector3(0.05, 0.42, 1.15), paint.darkened(0.2), Vector3.ZERO, 0.0, false)
    var wheel_spots: Array = [
        Vector3(-0.86, 0.36, -1.38), Vector3(0.86, 0.36, -1.38),
        Vector3(-0.86, 0.36, 1.38), Vector3(0.86, 0.36, 1.38),
    ]
    var missing: int = rng.randi_range(0, 4)
    for i in range(wheel_spots.size()):
        if i == missing:
            continue
        var spot: Vector3 = wheel_spots[i]
        _cylinder(group, spot, 0.36, 0.36, 0.26, COL_TYRE, Vector3(0.0, 0.0, PI * 0.5), 0.0, 10, false)
        _cylinder(group, spot + Vector3(signf(spot.x) * 0.14, 0.0, 0.0), 0.17, 0.17, 0.05,
            Color(0.45, 0.44, 0.42), Vector3(0.0, 0.0, PI * 0.5), 0.0, 8, false)
    if missing < 4 and rng.randf() < 0.6:
        _cylinder(group, Vector3(1.45, 0.14, 1.9), 0.36, 0.36, 0.26, COL_TYRE,
            Vector3(PI * 0.5, 0.0, 0.0), 0.0, 10, false)
    var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
    MeshFactory.add_collision_box(body, Vector3(0.0, 0.72, 0.0), Vector3(1.92, 1.45, 4.35))


static func _add_truck(parent: Node3D, pos: Vector3, rot_y: float, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rot_y, "MilitaryTruck")
    # Cab-over military truck, front facing local -Z.
    _box(group, Vector3(0.0, 0.72, 0.0), Vector3(2.3, 0.5, 7.2), COL_OLIVE_DARK)
    _box(group, Vector3(0.0, 1.85, -2.75), Vector3(2.35, 1.85, 1.7), COL_OLIVE)
    _box(group, Vector3(0.0, 2.25, -3.62), Vector3(2.0, 0.85, 0.08), COL_GLASS, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 1.05, -3.62), Vector3(2.1, 0.55, 0.08), COL_OLIVE_DARK, Vector3.ZERO, 0.0, false)
    for side in [-1.0, 1.0]:
        _box(group, Vector3(side * 0.78, 1.22, -3.68), Vector3(0.42, 0.3, 0.07),
            Color(0.85, 0.80, 0.62), Vector3.ZERO, 0.1, false)
        _box(group, Vector3(side * 1.2, 2.05, -2.75), Vector3(0.06, 0.7, 1.2), COL_GLASS, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 1.35, 0.85), Vector3(2.4, 0.85, 4.6), COL_OLIVE_DARK)
    var canvas_top: MeshInstance3D = _cylinder(group, Vector3(0.0, 1.95, 0.85), 1.18, 1.18, 4.6,
        COL_CANVAS.darkened(rng.randf_range(0.0, 0.15)), Vector3(PI * 0.5, 0.0, 0.0), 0.0, 12, true)
    canvas_top.scale = Vector3(1.0, 1.0, 0.82)
    for wz in [-2.55, 1.55, 2.75]:
        for side in [-1.0, 1.0]:
            _cylinder(group, Vector3(side * 1.08, 0.52, wz), 0.52, 0.52, 0.34, COL_TYRE,
                Vector3(0.0, 0.0, PI * 0.5), 0.0, 12, false)
    var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
    MeshFactory.add_collision_box(body, Vector3(0.0, 1.45, 0.0), Vector3(2.5, 2.9, 7.4))


static func _add_sandbag_line(parent: Node3D, pos: Vector3, rot_y: float, length: float, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, rot_y, "Sandbags")
    var per_row: int = maxi(2, int(length / 0.72))
    for row in range(3):
        var bags: int = per_row - (1 if row == 2 else 0)
        for i in range(bags):
            var bx: float = -length * 0.5 + 0.36 + float(i) * 0.72 + (0.3 if row % 2 == 1 else 0.0)
            var col: Color = COL_SAND_BAG.darkened(rng.randf_range(0.0, 0.16))
            _box(group, Vector3(bx, 0.13 + float(row) * 0.24, rng.randf_range(-0.04, 0.04)),
                Vector3(0.68, 0.24, 0.44), col, Vector3(0.0, rng.randf_range(-0.08, 0.08), 0.0), 0.0, row == 2)
    var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
    MeshFactory.add_collision_box(body, Vector3(0.0, 0.38, 0.0), Vector3(length, 0.78, 0.58))


static func _add_barrier(parent: Node3D, pos: Vector3, rot_y: float) -> void:
    var group: Node3D = _group(parent, pos, rot_y, "Barrier")
    _static_box(group, Vector3(0.0, 0.52, 0.0), Vector3(3.0, 1.04, 0.58), COL_CONCRETE)
    _box(group, Vector3(-1.15, 0.09, 0.0), Vector3(0.55, 0.18, 0.95), COL_CONCRETE_DARK, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(1.15, 0.09, 0.0), Vector3(0.55, 0.18, 0.95), COL_CONCRETE_DARK, Vector3.ZERO, 0.0, false)
    for i in range(3):
        var sx: float = -0.95 + float(i) * 0.95
        _box(group, Vector3(sx, 0.62, 0.31), Vector3(0.52, 0.3, 0.04), COL_AMBER,
            Vector3(0.0, 0.0, 0.55), 0.0, false)
        _box(group, Vector3(sx, 0.62, -0.31), Vector3(0.52, 0.3, 0.04), COL_AMBER,
            Vector3(0.0, 0.0, -0.55), 0.0, false)


static func _add_cone(parent: Node3D, pos: Vector3) -> void:
    var group: Node3D = _group(parent, pos, 0.0, "Cone")
    _box(group, Vector3(0.0, 0.03, 0.0), Vector3(0.5, 0.06, 0.5), Color(0.75, 0.35, 0.12), Vector3.ZERO, 0.0, false)
    _cylinder(group, Vector3(0.0, 0.36, 0.0), 0.04, 0.27, 0.66, Color(0.82, 0.38, 0.13),
        Vector3.ZERO, 0.0, 10, false)
    _cylinder(group, Vector3(0.0, 0.38, 0.0), 0.155, 0.20, 0.16, Color(0.90, 0.88, 0.82),
        Vector3.ZERO, 0.0, 10, false)


static func _add_watch_post(parent: Node3D, pos: Vector3, rot_y: float) -> void:
    # Front (railing, floodlight) faces local -Z.
    var group: Node3D = _group(parent, pos, rot_y, "WatchPost")
    for sx in [-1.05, 1.05]:
        for sz in [-1.05, 1.05]:
            _beam(group, Vector3(sx * 1.25, 0.0, sz * 1.25), Vector3(sx, 3.1, sz), 0.09, COL_WOOD_DARK, true)
    _box(group, Vector3(0.0, 3.18, 0.0), Vector3(2.7, 0.18, 2.7), COL_WOOD)
    for sx in [-1.25, 1.25]:
        for sz in [-1.25, 1.25]:
            _cylinder(group, Vector3(sx, 4.15, sz), 0.06, 0.06, 1.9, COL_WOOD_DARK, Vector3.ZERO, 0.0, 6, false)
    _box(group, Vector3(0.0, 3.95, -1.25), Vector3(2.6, 0.09, 0.09), COL_WOOD, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(-1.25, 3.95, 0.0), Vector3(0.09, 0.09, 2.6), COL_WOOD, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(1.25, 3.95, 0.0), Vector3(0.09, 0.09, 2.6), COL_WOOD, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 5.25, 0.0), Vector3(3.3, 0.12, 3.3), COL_OLIVE_DARK, Vector3(0.10, 0.0, 0.0))
    _box(group, Vector3(0.0, 3.55, -1.05), Vector3(1.9, 0.5, 0.4), COL_SAND_BAG, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.75, 3.62, 0.75), Vector3(0.7, 0.7, 0.7), COL_OLIVE, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(-0.6, 4.35, -1.35), Vector3(0.55, 0.4, 0.25), Color(1.0, 0.86, 0.58),
        Vector3.ZERO, 1.1, false)
    # Ladder up the back.
    _beam(group, Vector3(-0.3, 0.0, 1.55), Vector3(-0.3, 3.2, 1.3), 0.04, COL_METAL_DARK, false)
    _beam(group, Vector3(0.3, 0.0, 1.55), Vector3(0.3, 3.2, 1.3), 0.04, COL_METAL_DARK, false)
    for i in range(6):
        var ly: float = 0.45 + float(i) * 0.48
        _box(group, Vector3(0.0, ly, 1.55 - ly * 0.078), Vector3(0.62, 0.05, 0.05), COL_METAL_DARK,
            Vector3.ZERO, 0.0, false)
    var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
    MeshFactory.add_collision_box(body, Vector3(0.0, 1.6, 0.0), Vector3(2.5, 3.2, 2.5))


static func _add_pump(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(parent, pos, 0.0, "FuelPump")
    _static_box(group, Vector3(0.0, 0.68, 0.0), Vector3(0.72, 1.36, 0.52), Color(0.72, 0.70, 0.66))
    _box(group, Vector3(0.0, 1.02, 0.28), Vector3(0.5, 0.42, 0.05), Color(0.35, 0.75, 0.68),
        Vector3.ZERO, 0.55, false)
    _box(group, Vector3(0.0, 0.55, 0.28), Vector3(0.5, 0.3, 0.05), COL_FADED_RED, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 1.45, 0.0), Vector3(0.8, 0.16, 0.6), COL_FADED_RED, Vector3.ZERO, 0.0, false)
    _beam(group, Vector3(0.38, 1.15, 0.0), Vector3(0.62, 0.65, 0.15), 0.035, COL_TYRE, false)
    _beam(group, Vector3(0.62, 0.65, 0.15), Vector3(0.40, 0.30, 0.05), 0.035, COL_TYRE, false)
    if rng.randf() < 0.5:
        _cylinder(group, Vector3(-0.65, 0.4, 0.45), 0.09, 0.09, 0.8, COL_AMBER, Vector3.ZERO, 0.0, 8, false)


static func _add_power_pole(cell: Node3D, rng: RandomNumberGenerator) -> void:
    var group: Node3D = _group(cell, Vector3(8.0, 0.0, 0.0), 0.0, "PowerPole")
    _cylinder(group, Vector3(0.0, 3.5, 0.0), 0.11, 0.17, 7.0, COL_WOOD_DARK, Vector3.ZERO, 0.0, 8, true)
    _box(group, Vector3(0.0, 6.45, 0.0), Vector3(1.9, 0.13, 0.13), COL_WOOD, Vector3.ZERO, 0.0, false)
    _beam(group, Vector3(0.0, 5.7, 0.0), Vector3(-0.8, 6.4, 0.0), 0.04, COL_WOOD_DARK, false)
    _beam(group, Vector3(0.0, 5.7, 0.0), Vector3(0.8, 6.4, 0.0), 0.04, COL_WOOD_DARK, false)
    for sx in [-0.8, 0.8]:
        _sphere(group, Vector3(sx, 6.62, 0.0), 0.09, Vector3.ONE, Color(0.55, 0.62, 0.60), Vector3.ZERO, false)
        # Sagging wire spanning the whole cell so neighbouring cells connect.
        var points: Array = [
            Vector3(sx, 6.28, -20.0), Vector3(sx, 6.42, -10.0), Vector3(sx, 6.58, 0.0),
            Vector3(sx, 6.42, 10.0), Vector3(sx, 6.28, 20.0),
        ]
        for i in range(points.size() - 1):
            _beam(group, points[i], points[i + 1], 0.022, COL_METAL_DARK, false)
    if rng.randf() < 0.3:
        _cylinder(group, Vector3(0.48, 5.55, 0.0), 0.32, 0.32, 0.85, Color(0.42, 0.44, 0.43),
            Vector3.ZERO, 0.0, 10, false)
    var body: StaticBody3D = _collider(group, Vector3.ZERO, 0.0)
    MeshFactory.add_collision_cylinder(body, Vector3(0.0, 3.5, 0.0), 0.26, 7.0)


static func _add_sign(parent: Node3D, pos: Vector3, rot_y: float, text: String, board_col: Color, text_col: Color) -> void:
    # Board front and Label3D face local +Z so a player heading -Z reads it.
    var group: Node3D = _group(parent, pos, rot_y, "RoadSign")
    var board_w: float = clampf(0.34 * float(text.length()) + 0.7, 1.9, 4.2)
    var board_h: float = 0.95
    for sx in [-board_w * 0.32, board_w * 0.32]:
        _cylinder(group, Vector3(sx, 0.85, -0.08), 0.055, 0.055, 1.7, COL_METAL_DARK,
            Vector3.ZERO, 0.0, 6, false)
    _box(group, Vector3(0.0, 1.85, 0.0), Vector3(board_w, board_h, 0.09), board_col)
    _box(group, Vector3(0.0, 1.85 + board_h * 0.5 - 0.05, 0.055), Vector3(board_w - 0.08, 0.07, 0.03),
        text_col, Vector3.ZERO, 0.0, false)
    _box(group, Vector3(0.0, 1.85 - board_h * 0.5 + 0.05, 0.055), Vector3(board_w - 0.08, 0.07, 0.03),
        text_col, Vector3.ZERO, 0.0, false)
    _add_label(group, Vector3(0.0, 1.85, 0.09), text, 0.55, text_col)


static func _add_barrel(parent: Node3D, pos: Vector3, rot_y: float) -> void:
    var barrel: Node3D = BarrelScript.new() as Node3D
    if barrel == null:
        return
    parent.add_child(barrel)
    barrel.call("setup", pos, rot_y)


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

static func _make_rng(coord: Vector2i, salt: int) -> RandomNumberGenerator:
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    var seed_value: int = (coord.x * 73856093) ^ (coord.y * 19349663) ^ (salt * 83492791) ^ 0x2545F491
    rng.seed = seed_value
    return rng


static func _posmod(value: int, divisor: int) -> int:
    var result: int = value % divisor
    if result < 0:
        result += divisor
    return result


static func _biome_for(coord: Vector2i) -> int:
    var band: int = int(floor(float(coord.y) / 6.0))
    return _posmod(band + coord.x, 4)


static func _rock_color(rng: RandomNumberGenerator) -> Color:
    var pick: int = rng.randi_range(0, 3)
    if pick == 0:
        return Color(0.50, 0.42, 0.34)
    if pick == 1:
        return Color(0.44, 0.38, 0.34)
    if pick == 2:
        return Color(0.56, 0.46, 0.36)
    return Color(0.40, 0.34, 0.30)


static func _rust_color(rng: RandomNumberGenerator) -> Color:
    var pick: int = rng.randi_range(0, 4)
    if pick == 0:
        return Color(0.52, 0.26, 0.16)
    if pick == 1:
        return Color(0.42, 0.34, 0.26)
    if pick == 2:
        return Color(0.30, 0.38, 0.40)
    if pick == 3:
        return Color(0.55, 0.44, 0.28)
    return Color(0.38, 0.22, 0.18)


static func _group(parent: Node3D, pos: Vector3, rot_y: float, group_name: String) -> Node3D:
    var group: Node3D = Node3D.new()
    group.name = group_name
    group.position = pos
    group.rotation.y = rot_y
    parent.add_child(group)
    return group


static func _collider(parent: Node3D, pos: Vector3, rot_y: float) -> StaticBody3D:
    var body: StaticBody3D = StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    body.position = pos
    body.rotation.y = rot_y
    parent.add_child(body)
    return body


static func _apply_view_range(instance: MeshInstance3D) -> MeshInstance3D:
    if instance != null:
        instance.visibility_range_end = VIEW_RANGE
        instance.visibility_range_end_margin = 12.0
    return instance


static func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, emission: float = 0.0, shadow: bool = true) -> MeshInstance3D:
    return _apply_view_range(MeshFactory.box(parent, pos, size, color, rot, emission, shadow))


static func _sphere(parent: Node3D, pos: Vector3, radius: float, scale_vec: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
    return _apply_view_range(MeshFactory.sphere(parent, pos, radius, scale_vec, color, rot, 0.0, shadow))


static func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
    return _apply_view_range(MeshFactory.capsule(parent, pos, radius, height, color, rot, 0.0, shadow))


static func _cylinder(parent: Node3D, pos: Vector3, r_top: float, r_bottom: float, height: float, color: Color, rot: Vector3 = Vector3.ZERO, emission: float = 0.0, segments: int = 10, shadow: bool = true) -> MeshInstance3D:
    return _apply_view_range(MeshFactory.cylinder(parent, pos, r_top, r_bottom, height, color, rot, emission, segments, shadow))


static func _static_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, collide: bool = true) -> StaticBody3D:
    var body: StaticBody3D = MeshFactory.static_box(parent, pos, size, color, rot, collide, 0.0)
    for child in body.get_children():
        if child is MeshInstance3D:
            _apply_view_range(child as MeshInstance3D)
    return body


static func _beam(parent: Node3D, from_pos: Vector3, to_pos: Vector3, radius: float, color: Color, shadow: bool) -> MeshInstance3D:
    var delta: Vector3 = to_pos - from_pos
    var length: float = delta.length()
    if length < 0.001:
        length = 0.001
        delta = Vector3.UP * length
    var mid: Vector3 = (from_pos + to_pos) * 0.5
    var instance: MeshInstance3D = _cylinder(parent, mid, radius, radius, length, color,
        Vector3.ZERO, 0.0, 6, shadow)
    var direction: Vector3 = delta / length
    if direction.dot(Vector3.UP) < 0.9999 and direction.dot(Vector3.UP) > -0.9999:
        instance.basis = Basis(Quaternion(Vector3.UP, direction))
    elif direction.y < 0.0:
        instance.basis = Basis(Vector3.RIGHT, PI)
    return instance


static func _add_label(parent: Node3D, pos: Vector3, text: String, height_m: float, color: Color) -> Label3D:
    var label: Label3D = Label3D.new()
    label.text = text
    label.font_size = 128
    # pixel_size converts font pixels to metres; keep the cap height near
    # height_m so lettering fits its board at any board size.
    label.pixel_size = height_m / 128.0
    label.modulate = color
    label.outline_size = 10
    label.outline_modulate = Color(0.05, 0.05, 0.04, 0.9)
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.autowrap_mode = TextServer.AUTOWRAP_OFF
    label.width = 1600.0
    label.double_sided = false
    label.shaded = false
    label.no_depth_test = false
    label.position = pos
    label.visibility_range_end = 170.0
    label.visibility_range_end_margin = 10.0
    parent.add_child(label)
    return label
