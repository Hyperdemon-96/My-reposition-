class_name EnemyModel
extends Node3D

# Procedural demon models for DEAD MILE. All five types face -Z, stand on
# y = 0, and are built only from MeshFactory primitives (shared meshes and
# materials; no per-instance resources except where MeshFactory caches them).
# The Enemy script drives update_animation() every frame; the spawn rise is
# handled by Enemy moving this whole node, so the dead fall/sink lives on an
# inner body_root pivot and never fights the spawn offset.

var enemy_type: String = ""

var body_root: Node3D = null
var torso: Node3D = null
var head: Node3D = null
var jaw: Node3D = null
var arm_l: Node3D = null
var arm_r: Node3D = null
var leg_l: Node3D = null
var leg_r: Node3D = null
var tail: Node3D = null

var _torso_base_pos: Vector3 = Vector3.ZERO
var _torso_base_rot: Vector3 = Vector3.ZERO
var _head_base_rot: Vector3 = Vector3.ZERO
var _jaw_base_rot: Vector3 = Vector3.ZERO
var _arm_l_base_rot: Vector3 = Vector3.ZERO
var _arm_r_base_rot: Vector3 = Vector3.ZERO
var _leg_l_base_rot: Vector3 = Vector3.ZERO
var _leg_r_base_rot: Vector3 = Vector3.ZERO
var _time: float = 0.0


func build(p_type: String) -> void:
    enemy_type = p_type
    for child in get_children():
        remove_child(child)
        child.free()
    body_root = Node3D.new()
    body_root.name = "BodyRoot"
    add_child(body_root)
    torso = null
    head = null
    jaw = null
    arm_l = null
    arm_r = null
    leg_l = null
    leg_r = null
    tail = null
    match p_type:
        "runner":
            _build_runner()
        "crawler":
            _build_crawler()
        "brute":
            _build_brute()
        "stalker":
            _build_stalker()
        _:
            enemy_type = "walker"
            _build_walker()
    _capture_bases()


func _capture_bases() -> void:
    if torso != null:
        _torso_base_pos = torso.position
        _torso_base_rot = torso.rotation
    if head != null:
        _head_base_rot = head.rotation
    if jaw != null:
        _jaw_base_rot = jaw.rotation
    if arm_l != null:
        _arm_l_base_rot = arm_l.rotation
    if arm_r != null:
        _arm_r_base_rot = arm_r.rotation
    if leg_l != null:
        _leg_l_base_rot = leg_l.rotation
    if leg_r != null:
        _leg_r_base_rot = leg_r.rotation


# ---------------------------------------------------------------------------
# Small shared part helpers
# ---------------------------------------------------------------------------

func _eye(parent: Node3D, pos: Vector3, radius: float, color: Color) -> void:
    MeshFactory.sphere(parent, pos, radius, Vector3.ONE, color, Vector3.ZERO, 2.6, false)


func _claws(pivot: Node3D, length: float, color: Color, finger_len: float, count: int) -> void:
    # Fingers hang from the end of a limb pivot, tips curling forward (-Z).
    for i in range(count):
        var t: float = 0.0
        if count > 1:
            t = float(i) / float(count - 1) - 0.5
        var offset := Vector3(t * 0.11, -length - finger_len * 0.32, -0.02)
        var rot := Vector3(0.55, 0.0, t * 0.55)
        MeshFactory.cylinder(pivot, offset, 0.02, 0.004, finger_len, color, rot, 0.0, 6, false)


func _foot(pivot: Node3D, length: float, size: Vector3, color: Color) -> void:
    MeshFactory.box(pivot, Vector3(0.0, -length + size.y * 0.4, -size.z * 0.28), size, color)
    # Toe claws.
    for i in range(3):
        var t: float = float(i) - 1.0
        var pos := Vector3(t * size.x * 0.3, -length + 0.02, -size.z * 0.72)
        MeshFactory.cylinder(pivot, pos, 0.016, 0.003, 0.11, Color(0.78, 0.72, 0.58), Vector3(1.25, 0.0, t * 0.18), 0.0, 6, false)


func _teeth(parent: Node3D, y: float, z: float, width: float, count: int, pointing_down: bool, tooth_len: float) -> void:
    var color := Color(0.85, 0.8, 0.66)
    for i in range(count):
        var t: float = 0.0
        if count > 1:
            t = float(i) / float(count - 1) - 0.5
        var r_top: float = 0.02
        var r_bottom: float = 0.003
        if not pointing_down:
            r_top = 0.003
            r_bottom = 0.02
        var pos := Vector3(t * width, y, z - absf(t) * 0.05)
        MeshFactory.cylinder(parent, pos, r_top, r_bottom, tooth_len, color, Vector3.ZERO, 0.0, 5, false)


func _spike(parent: Node3D, pos: Vector3, length: float, radius: float, color: Color, rot: Vector3) -> void:
    MeshFactory.cylinder(parent, pos, 0.004, radius, length, color, rot, 0.0, 7, false)


# ---------------------------------------------------------------------------
# Walker: hunched grey-green corpse, torn clothes, long claw arms, tilted head
# ---------------------------------------------------------------------------

func _build_walker() -> void:
    var skin := Color(0.42, 0.48, 0.38)
    var skin_dark := Color(0.32, 0.38, 0.3)
    var shirt := Color(0.3, 0.32, 0.26)
    var pants := Color(0.22, 0.21, 0.19)
    var bone := Color(0.72, 0.68, 0.55)

    leg_l = MeshFactory.limb(body_root, Vector3(-0.16, 0.86, 0.0), pants, 0.095, 0.8)
    leg_r = MeshFactory.limb(body_root, Vector3(0.16, 0.86, 0.02), pants, 0.095, 0.8)
    _foot(leg_l, 0.8, Vector3(0.15, 0.08, 0.3), skin_dark)
    _foot(leg_r, 0.8, Vector3(0.15, 0.08, 0.3), skin_dark)
    # Torn trouser cuffs.
    MeshFactory.cylinder(leg_l, Vector3(0.0, -0.62, 0.0), 0.11, 0.13, 0.18, pants, Vector3.ZERO, 0.0, 8)
    MeshFactory.cylinder(leg_r, Vector3(0.0, -0.58, 0.0), 0.11, 0.12, 0.14, pants, Vector3.ZERO, 0.0, 8)

    torso = Node3D.new()
    torso.name = "Torso"
    torso.position = Vector3(0.0, 0.86, 0.0)
    torso.rotation = Vector3(-0.38, 0.0, 0.06)
    body_root.add_child(torso)
    MeshFactory.box(torso, Vector3(0.0, 0.3, 0.0), Vector3(0.5, 0.66, 0.3), shirt)
    MeshFactory.box(torso, Vector3(0.0, 0.56, -0.02), Vector3(0.56, 0.2, 0.32), shirt)
    # Exposed chest where the shirt is ripped open, plus a hanging flap.
    MeshFactory.box(torso, Vector3(-0.06, 0.38, -0.165), Vector3(0.26, 0.4, 0.03), skin)
    MeshFactory.box(torso, Vector3(0.17, 0.16, -0.17), Vector3(0.16, 0.34, 0.025), shirt, Vector3(0.22, 0.0, 0.18))
    MeshFactory.box(torso, Vector3(-0.2, 0.62, -0.14), Vector3(0.18, 0.14, 0.04), skin_dark)
    # Spine bumps down the hunched back.
    for i in range(4):
        var y: float = 0.14 + float(i) * 0.17
        MeshFactory.sphere(torso, Vector3(0.0, y, 0.17), 0.055, Vector3.ONE, skin_dark, Vector3.ZERO, 0.0, false)

    head = Node3D.new()
    head.name = "Head"
    head.position = Vector3(0.03, 0.74, -0.06)
    head.rotation = Vector3(-0.12, 0.1, 0.3)
    torso.add_child(head)
    MeshFactory.sphere(head, Vector3.ZERO, 0.19, Vector3(0.88, 1.05, 0.95), skin)
    MeshFactory.box(head, Vector3(0.0, 0.1, -0.13), Vector3(0.26, 0.09, 0.1), skin_dark)
    MeshFactory.sphere(head, Vector3(-0.13, -0.04, -0.08), 0.08, Vector3.ONE, skin_dark, Vector3.ZERO, 0.0, false)
    _eye(head, Vector3(-0.07, 0.02, -0.165), 0.03, Color(1.0, 0.16, 0.08))
    _eye(head, Vector3(0.07, 0.02, -0.165), 0.03, Color(1.0, 0.16, 0.08))
    jaw = Node3D.new()
    jaw.position = Vector3(0.0, -0.1, 0.02)
    jaw.rotation = Vector3(0.18, 0.0, 0.05)
    head.add_child(jaw)
    MeshFactory.box(jaw, Vector3(0.0, -0.05, -0.09), Vector3(0.2, 0.09, 0.24), skin_dark)
    _teeth(jaw, 0.0, -0.18, 0.13, 5, false, 0.07)
    _teeth(head, -0.13, -0.16, 0.14, 5, true, 0.06)
    # Strands of hair.
    for i in range(4):
        var x: float = -0.1 + float(i) * 0.07
        MeshFactory.box(head, Vector3(x, 0.16, 0.05), Vector3(0.035, 0.24, 0.035), Color(0.12, 0.11, 0.09), Vector3(0.35, 0.0, x * 1.4), 0.0, false)

    arm_l = MeshFactory.limb(torso, Vector3(-0.33, 0.54, 0.0), skin, 0.07, 0.88)
    arm_r = MeshFactory.limb(torso, Vector3(0.33, 0.54, 0.0), skin, 0.07, 0.84)
    arm_l.rotation = Vector3(0.42, 0.0, -0.14)
    arm_r.rotation = Vector3(0.34, 0.0, 0.18)
    # Torn sleeves on the upper arms.
    MeshFactory.cylinder(arm_l, Vector3(0.0, -0.14, 0.0), 0.1, 0.11, 0.26, shirt, Vector3.ZERO, 0.0, 8)
    MeshFactory.cylinder(arm_r, Vector3(0.0, -0.12, 0.0), 0.1, 0.1, 0.2, shirt, Vector3.ZERO, 0.0, 8)
    _claws(arm_l, 0.88, bone, 0.2, 4)
    _claws(arm_r, 0.84, bone, 0.2, 4)


# ---------------------------------------------------------------------------
# Runner: lean exposed red muscle, long legs, head thrust forward
# ---------------------------------------------------------------------------

func _build_runner() -> void:
    var muscle := Color(0.62, 0.2, 0.16)
    var muscle_dark := Color(0.45, 0.14, 0.12)
    var sinew := Color(0.78, 0.42, 0.34)
    var bone := Color(0.8, 0.74, 0.6)

    leg_l = MeshFactory.limb(body_root, Vector3(-0.15, 1.0, 0.0), muscle_dark, 0.085, 0.94)
    leg_r = MeshFactory.limb(body_root, Vector3(0.15, 1.0, 0.0), muscle_dark, 0.085, 0.94)
    MeshFactory.sphere(leg_l, Vector3(0.0, -0.24, -0.03), 0.13, Vector3(0.85, 1.5, 0.95), muscle)
    MeshFactory.sphere(leg_r, Vector3(0.0, -0.24, -0.03), 0.13, Vector3(0.85, 1.5, 0.95), muscle)
    _foot(leg_l, 0.94, Vector3(0.13, 0.07, 0.34), muscle_dark)
    _foot(leg_r, 0.94, Vector3(0.13, 0.07, 0.34), muscle_dark)

    torso = Node3D.new()
    torso.name = "Torso"
    torso.position = Vector3(0.0, 1.0, 0.0)
    torso.rotation = Vector3(-0.46, 0.0, 0.0)
    body_root.add_child(torso)
    MeshFactory.cylinder(torso, Vector3(0.0, 0.3, 0.0), 0.2, 0.13, 0.66, muscle, Vector3.ZERO, 0.0, 10)
    MeshFactory.sphere(torso, Vector3(0.0, 0.52, -0.05), 0.21, Vector3(1.15, 0.95, 0.85), muscle)
    # Rib striations.
    for i in range(4):
        var y: float = 0.24 + float(i) * 0.13
        MeshFactory.box(torso, Vector3(0.0, y, -0.17), Vector3(0.34 - float(i) * 0.02, 0.035, 0.03), sinew, Vector3.ZERO, 0.0, false)
    # Back spikes swept rearward.
    for i in range(4):
        var y2: float = 0.2 + float(i) * 0.16
        _spike(torso, Vector3(0.0, y2, 0.19), 0.24, 0.04, bone, Vector3(0.85, 0.0, 0.0))

    head = Node3D.new()
    head.name = "Head"
    head.position = Vector3(0.0, 0.72, -0.12)
    head.rotation = Vector3(0.22, 0.0, 0.0)
    torso.add_child(head)
    MeshFactory.sphere(head, Vector3.ZERO, 0.165, Vector3(0.85, 0.95, 1.15), muscle)
    MeshFactory.box(head, Vector3(0.0, 0.07, -0.13), Vector3(0.22, 0.08, 0.12), muscle_dark)
    _eye(head, Vector3(-0.065, 0.02, -0.16), 0.028, Color(1.0, 0.45, 0.1))
    _eye(head, Vector3(0.065, 0.02, -0.16), 0.028, Color(1.0, 0.45, 0.1))
    jaw = Node3D.new()
    jaw.position = Vector3(0.0, -0.09, 0.03)
    jaw.rotation = Vector3(0.1, 0.0, 0.0)
    head.add_child(jaw)
    MeshFactory.box(jaw, Vector3(0.0, -0.04, -0.12), Vector3(0.17, 0.07, 0.3), muscle_dark)
    _teeth(jaw, 0.01, -0.24, 0.11, 6, false, 0.08)
    _teeth(head, -0.11, -0.2, 0.12, 6, true, 0.07)
    # Skull crest.
    for i in range(3):
        var z: float = -0.05 + float(i) * 0.1
        _spike(head, Vector3(0.0, 0.17, z), 0.2, 0.035, bone, Vector3(0.55, 0.0, 0.0))

    arm_l = MeshFactory.limb(torso, Vector3(-0.27, 0.56, 0.0), muscle, 0.06, 0.78)
    arm_r = MeshFactory.limb(torso, Vector3(0.27, 0.56, 0.0), muscle, 0.06, 0.78)
    arm_l.rotation = Vector3(0.3, 0.0, -0.1)
    arm_r.rotation = Vector3(0.3, 0.0, 0.1)
    MeshFactory.sphere(arm_l, Vector3(0.0, -0.16, 0.0), 0.1, Vector3(0.8, 1.4, 0.8), muscle_dark)
    MeshFactory.sphere(arm_r, Vector3(0.0, -0.16, 0.0), 0.1, Vector3(0.8, 1.4, 0.8), muscle_dark)
    _claws(arm_l, 0.78, bone, 0.22, 3)
    _claws(arm_r, 0.78, bone, 0.22, 3)


# ---------------------------------------------------------------------------
# Crawler: low horizontal torso on four splayed limbs, oversized jaw
# ---------------------------------------------------------------------------

func _build_crawler() -> void:
    var hide := Color(0.38, 0.34, 0.26)
    var hide_dark := Color(0.27, 0.24, 0.19)
    var belly := Color(0.52, 0.46, 0.36)
    var bone := Color(0.82, 0.78, 0.64)

    torso = Node3D.new()
    torso.name = "Torso"
    torso.position = Vector3(0.0, 0.46, 0.08)
    torso.rotation = Vector3(0.06, 0.0, 0.0)
    body_root.add_child(torso)
    MeshFactory.box(torso, Vector3(0.0, 0.02, 0.0), Vector3(0.46, 0.34, 0.95), hide)
    MeshFactory.sphere(torso, Vector3(0.0, -0.08, -0.05), 0.24, Vector3(0.95, 0.75, 1.9), belly)
    MeshFactory.sphere(torso, Vector3(0.0, 0.1, 0.38), 0.22, Vector3(1.0, 0.85, 1.0), hide_dark)
    # Spine ridge.
    for i in range(5):
        var z: float = -0.34 + float(i) * 0.19
        _spike(torso, Vector3(0.0, 0.27, z), 0.17, 0.045, bone, Vector3(0.4, 0.0, 0.0))

    head = Node3D.new()
    head.name = "Head"
    head.position = Vector3(0.0, 0.02, -0.58)
    head.rotation = Vector3(0.05, 0.0, 0.0)
    torso.add_child(head)
    MeshFactory.sphere(head, Vector3.ZERO, 0.26, Vector3(1.0, 0.82, 1.1), hide)
    MeshFactory.box(head, Vector3(0.0, 0.13, -0.14), Vector3(0.4, 0.1, 0.22), hide_dark)
    _eye(head, Vector3(-0.13, 0.1, -0.22), 0.04, Color(1.0, 0.2, 0.06))
    _eye(head, Vector3(0.13, 0.1, -0.22), 0.04, Color(1.0, 0.2, 0.06))
    # Nostrils / snout.
    MeshFactory.box(head, Vector3(0.0, -0.02, -0.27), Vector3(0.3, 0.14, 0.12), hide_dark)
    _teeth(head, -0.1, -0.3, 0.26, 7, true, 0.11)
    jaw = Node3D.new()
    jaw.position = Vector3(0.0, -0.14, 0.08)
    jaw.rotation = Vector3(0.12, 0.0, 0.0)
    head.add_child(jaw)
    MeshFactory.box(jaw, Vector3(0.0, -0.05, -0.16), Vector3(0.4, 0.11, 0.48), hide_dark)
    MeshFactory.box(jaw, Vector3(0.0, 0.0, -0.18), Vector3(0.24, 0.04, 0.34), Color(0.5, 0.18, 0.18))
    _teeth(jaw, 0.02, -0.36, 0.3, 7, false, 0.1)

    # Front limbs (arms) and rear limbs (legs), all splayed outward.
    arm_l = MeshFactory.limb(body_root, Vector3(-0.28, 0.44, -0.32), hide_dark, 0.075, 0.5)
    arm_r = MeshFactory.limb(body_root, Vector3(0.28, 0.44, -0.32), hide_dark, 0.075, 0.5)
    leg_l = MeshFactory.limb(body_root, Vector3(-0.28, 0.44, 0.46), hide_dark, 0.085, 0.52)
    leg_r = MeshFactory.limb(body_root, Vector3(0.28, 0.44, 0.46), hide_dark, 0.085, 0.52)
    arm_l.rotation = Vector3(0.25, 0.0, -0.62)
    arm_r.rotation = Vector3(0.25, 0.0, 0.62)
    leg_l.rotation = Vector3(-0.3, 0.0, -0.66)
    leg_r.rotation = Vector3(-0.3, 0.0, 0.66)
    _claws(arm_l, 0.5, bone, 0.18, 3)
    _claws(arm_r, 0.5, bone, 0.18, 3)
    _claws(leg_l, 0.52, bone, 0.18, 3)
    _claws(leg_r, 0.52, bone, 0.18, 3)

    tail = Node3D.new()
    tail.position = Vector3(0.0, 0.5, 0.55)
    tail.rotation = Vector3(1.15, 0.0, 0.0)
    body_root.add_child(tail)
    MeshFactory.cylinder(tail, Vector3(0.0, -0.3, 0.0), 0.07, 0.015, 0.65, hide_dark, Vector3.ZERO, 0.0, 8)
    _spike(tail, Vector3(0.0, -0.68, 0.0), 0.18, 0.04, bone, Vector3(PI, 0.0, 0.0))


# ---------------------------------------------------------------------------
# Brute: huge torso, horns, massive fists, small head sunk into shoulders
# ---------------------------------------------------------------------------

func _build_brute() -> void:
    var hide := Color(0.36, 0.3, 0.27)
    var hide_dark := Color(0.26, 0.21, 0.19)
    var plate := Color(0.44, 0.36, 0.3)
    var bone := Color(0.76, 0.7, 0.56)

    leg_l = MeshFactory.limb(body_root, Vector3(-0.34, 1.18, 0.0), hide_dark, 0.18, 1.1)
    leg_r = MeshFactory.limb(body_root, Vector3(0.34, 1.18, 0.0), hide_dark, 0.18, 1.1)
    MeshFactory.sphere(leg_l, Vector3(0.0, -0.3, -0.04), 0.24, Vector3(0.9, 1.35, 0.95), hide)
    MeshFactory.sphere(leg_r, Vector3(0.0, -0.3, -0.04), 0.24, Vector3(0.9, 1.35, 0.95), hide)
    _foot(leg_l, 1.1, Vector3(0.34, 0.16, 0.55), hide_dark)
    _foot(leg_r, 1.1, Vector3(0.34, 0.16, 0.55), hide_dark)

    torso = Node3D.new()
    torso.name = "Torso"
    torso.position = Vector3(0.0, 1.18, 0.0)
    torso.rotation = Vector3(-0.16, 0.0, 0.0)
    body_root.add_child(torso)
    MeshFactory.box(torso, Vector3(0.0, 0.58, 0.0), Vector3(1.28, 1.2, 0.68), hide)
    MeshFactory.sphere(torso, Vector3(0.0, 0.28, -0.22), 0.42, Vector3(1.25, 1.05, 0.8), plate)
    MeshFactory.box(torso, Vector3(-0.34, 0.88, -0.34), Vector3(0.55, 0.42, 0.12), plate, Vector3(-0.1, 0.12, 0.06))
    MeshFactory.box(torso, Vector3(0.34, 0.88, -0.34), Vector3(0.55, 0.42, 0.12), plate, Vector3(-0.1, -0.12, -0.06))
    # Shoulder masses and back plates.
    MeshFactory.sphere(torso, Vector3(-0.74, 1.0, 0.0), 0.36, Vector3.ONE, hide_dark)
    MeshFactory.sphere(torso, Vector3(0.74, 1.0, 0.0), 0.36, Vector3.ONE, hide_dark)
    for i in range(3):
        var y: float = 0.45 + float(i) * 0.34
        MeshFactory.box(torso, Vector3(0.0, y, 0.38), Vector3(0.7 - float(i) * 0.12, 0.3, 0.12), plate, Vector3(0.3, 0.0, 0.0))
        _spike(torso, Vector3(0.0, y + 0.18, 0.42), 0.3, 0.06, bone, Vector3(0.7, 0.0, 0.0))
    # Scars.
    MeshFactory.box(torso, Vector3(-0.2, 0.62, -0.56), Vector3(0.05, 0.4, 0.02), Color(0.55, 0.25, 0.2), Vector3(0.0, 0.0, 0.4), 0.0, false)
    MeshFactory.box(torso, Vector3(0.28, 0.4, -0.55), Vector3(0.05, 0.3, 0.02), Color(0.55, 0.25, 0.2), Vector3(0.0, 0.0, -0.5), 0.0, false)

    head = Node3D.new()
    head.name = "Head"
    head.position = Vector3(0.0, 1.26, -0.1)
    head.rotation = Vector3(0.12, 0.0, 0.0)
    torso.add_child(head)
    MeshFactory.sphere(head, Vector3.ZERO, 0.23, Vector3(0.95, 0.9, 0.95), hide_dark)
    MeshFactory.box(head, Vector3(0.0, 0.1, -0.16), Vector3(0.36, 0.12, 0.14), hide)
    _eye(head, Vector3(-0.09, 0.01, -0.2), 0.035, Color(1.0, 0.25, 0.05))
    _eye(head, Vector3(0.09, 0.01, -0.2), 0.035, Color(1.0, 0.25, 0.05))
    jaw = Node3D.new()
    jaw.position = Vector3(0.0, -0.12, 0.04)
    jaw.rotation = Vector3(0.08, 0.0, 0.0)
    head.add_child(jaw)
    MeshFactory.box(jaw, Vector3(0.0, -0.07, -0.12), Vector3(0.34, 0.14, 0.34), hide)
    # Underbite tusks.
    _spike(jaw, Vector3(-0.13, 0.05, -0.24), 0.2, 0.04, bone, Vector3(-0.25, 0.0, 0.15))
    _spike(jaw, Vector3(0.13, 0.05, -0.24), 0.2, 0.04, bone, Vector3(-0.25, 0.0, -0.15))
    _teeth(head, -0.14, -0.2, 0.18, 5, true, 0.08)
    # Horns curving out and up.
    MeshFactory.cylinder(head, Vector3(-0.34, 0.2, 0.02), 0.012, 0.085, 0.62, bone, Vector3(0.15, 0.0, 1.05), 0.0, 9)
    MeshFactory.cylinder(head, Vector3(0.34, 0.2, 0.02), 0.012, 0.085, 0.62, bone, Vector3(0.15, 0.0, -1.05), 0.0, 9)
    MeshFactory.cylinder(head, Vector3(-0.52, 0.42, 0.06), 0.006, 0.04, 0.34, bone, Vector3(0.3, 0.0, 0.35), 0.0, 8)
    MeshFactory.cylinder(head, Vector3(0.52, 0.42, 0.06), 0.006, 0.04, 0.34, bone, Vector3(0.3, 0.0, -0.35), 0.0, 8)

    arm_l = MeshFactory.limb(torso, Vector3(-0.8, 0.96, 0.0), hide, 0.2, 1.24)
    arm_r = MeshFactory.limb(torso, Vector3(0.8, 0.96, 0.0), hide, 0.2, 1.24)
    arm_l.rotation = Vector3(0.12, 0.0, -0.16)
    arm_r.rotation = Vector3(0.12, 0.0, 0.16)
    MeshFactory.sphere(arm_l, Vector3(0.0, -0.34, 0.0), 0.27, Vector3(0.9, 1.3, 0.9), hide_dark)
    MeshFactory.sphere(arm_r, Vector3(0.0, -0.34, 0.0), 0.27, Vector3(0.9, 1.3, 0.9), hide_dark)
    # Massive fists with knuckle bumps.
    for side in range(2):
        var arm: Node3D = arm_l if side == 0 else arm_r
        MeshFactory.sphere(arm, Vector3(0.0, -1.34, -0.04), 0.32, Vector3(1.0, 0.9, 1.1), hide_dark)
        for i in range(4):
            var x: float = -0.18 + float(i) * 0.12
            MeshFactory.sphere(arm, Vector3(x, -1.42, -0.32), 0.085, Vector3.ONE, plate, Vector3.ZERO, 0.0, false)


# ---------------------------------------------------------------------------
# Stalker: tall thin pale figure, dark cloak cone, long fingers, white eyes
# ---------------------------------------------------------------------------

func _build_stalker() -> void:
    var pale := Color(0.82, 0.8, 0.74)
    var pale_dark := Color(0.62, 0.6, 0.55)
    var cloak := Color(0.07, 0.08, 0.11)
    var cloak_edge := Color(0.13, 0.14, 0.19)

    leg_l = MeshFactory.limb(body_root, Vector3(-0.14, 1.16, 0.0), pale_dark, 0.06, 1.1)
    leg_r = MeshFactory.limb(body_root, Vector3(0.14, 1.16, 0.0), pale_dark, 0.06, 1.1)
    _foot(leg_l, 1.1, Vector3(0.11, 0.06, 0.38), pale)
    _foot(leg_r, 1.1, Vector3(0.11, 0.06, 0.38), pale)

    torso = Node3D.new()
    torso.name = "Torso"
    torso.position = Vector3(0.0, 1.12, 0.0)
    torso.rotation = Vector3(-0.07, 0.0, 0.03)
    body_root.add_child(torso)
    # Cloak cone swallowing the hips and trailing behind.
    MeshFactory.cylinder(torso, Vector3(0.0, 0.28, 0.05), 0.2, 0.5, 1.3, cloak, Vector3(0.06, 0.0, 0.0), 0.0, 12)
    MeshFactory.cylinder(torso, Vector3(0.0, -0.32, 0.16), 0.42, 0.56, 0.24, cloak_edge, Vector3(0.14, 0.0, 0.0), 0.0, 12)
    # Thin chest visible above the cloak clasp.
    MeshFactory.capsule(torso, Vector3(0.0, 0.78, -0.05), 0.15, 0.55, pale, Vector3(-0.08, 0.0, 0.0))
    MeshFactory.sphere(torso, Vector3(0.0, 0.66, -0.2), 0.055, Vector3.ONE, Color(0.85, 0.62, 0.2), Vector3.ZERO, 0.7, false)
    for i in range(3):
        var y: float = 0.68 + float(i) * 0.14
        MeshFactory.box(torso, Vector3(0.0, y, -0.18), Vector3(0.22, 0.025, 0.02), pale_dark, Vector3.ZERO, 0.0, false)

    head = Node3D.new()
    head.name = "Head"
    head.position = Vector3(0.0, 1.08, -0.06)
    head.rotation = Vector3(0.1, 0.0, 0.14)
    torso.add_child(head)
    # Hood behind the skull.
    MeshFactory.cylinder(head, Vector3(0.0, 0.1, 0.1), 0.05, 0.3, 0.58, cloak, Vector3(0.32, 0.0, 0.0), 0.0, 10)
    MeshFactory.sphere(head, Vector3(0.0, 0.0, -0.03), 0.185, Vector3(0.74, 1.38, 0.86), pale)
    _eye(head, Vector3(-0.055, 0.05, -0.17), 0.032, Color(0.95, 0.97, 1.0))
    _eye(head, Vector3(0.055, 0.05, -0.17), 0.032, Color(0.95, 0.97, 1.0))
    # Dark vertical mouth slit and sunken cheeks.
    MeshFactory.box(head, Vector3(0.0, -0.13, -0.155), Vector3(0.035, 0.16, 0.03), Color(0.05, 0.04, 0.05), Vector3.ZERO, 0.0, false)
    MeshFactory.sphere(head, Vector3(-0.1, -0.06, -0.09), 0.06, Vector3.ONE, pale_dark, Vector3.ZERO, 0.0, false)
    MeshFactory.sphere(head, Vector3(0.1, -0.06, -0.09), 0.06, Vector3.ONE, pale_dark, Vector3.ZERO, 0.0, false)
    jaw = Node3D.new()
    jaw.position = Vector3(0.0, -0.18, 0.0)
    jaw.rotation = Vector3(0.04, 0.0, 0.0)
    head.add_child(jaw)
    MeshFactory.sphere(jaw, Vector3(0.0, -0.05, -0.05), 0.09, Vector3(0.75, 1.1, 0.9), pale)
    _teeth(jaw, 0.02, -0.11, 0.07, 5, false, 0.06)

    arm_l = MeshFactory.limb(torso, Vector3(-0.3, 0.88, 0.0), pale, 0.045, 1.14)
    arm_r = MeshFactory.limb(torso, Vector3(0.3, 0.88, 0.0), pale, 0.045, 1.14)
    arm_l.rotation = Vector3(-0.18, 0.0, -0.2)
    arm_r.rotation = Vector3(-0.18, 0.0, 0.2)
    # Cloak sleeves.
    MeshFactory.cylinder(arm_l, Vector3(0.0, -0.2, 0.0), 0.09, 0.13, 0.42, cloak, Vector3.ZERO, 0.0, 9)
    MeshFactory.cylinder(arm_r, Vector3(0.0, -0.2, 0.0), 0.09, 0.13, 0.42, cloak, Vector3.ZERO, 0.0, 9)
    # Very long fingers.
    _claws(arm_l, 1.14, pale, 0.38, 4)
    _claws(arm_r, 1.14, pale, 0.38, 4)


# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

func update_animation(delta: float, phase: float, speed_factor: float, state: String, windup_amount: float, dead_amount: float, frozen: bool) -> void:
    if body_root == null or torso == null:
        return
    _time += delta
    var windup: float = clampf(windup_amount, 0.0, 1.0)
    var dead: float = clampf(dead_amount, 0.0, 1.0)
    var speed_f: float = clampf(speed_factor, 0.0, 1.7)
    if state == "idle" or state == "spawn":
        speed_f = minf(speed_f, 0.25)

    # Dead: fall completes early, sinking happens over the rest of the amount.
    if dead > 0.001:
        var fall_t: float = clampf(dead * 3.0, 0.0, 1.0)
        var fall_e: float = fall_t * fall_t * (3.0 - 2.0 * fall_t)
        var sink_t: float = clampf((dead - 0.35) / 0.65, 0.0, 1.0)
        var sink_e: float = sink_t * sink_t * (3.0 - 2.0 * sink_t)
        if enemy_type == "crawler":
            body_root.rotation = Vector3(-0.25 * fall_e, 0.0, 1.25 * fall_e)
            body_root.position.y = -0.45 * sink_e
        else:
            body_root.rotation = Vector3(-1.42 * fall_e, 0.0, 0.18 * fall_e)
            body_root.position.y = -0.6 * sink_e
    else:
        body_root.rotation = Vector3.ZERO
        body_root.position.y = 0.0

    var swing: float = sin(phase)
    var swing2: float = sin(phase + PI)

    var torso_rot: Vector3 = _torso_base_rot
    var torso_pos: Vector3 = _torso_base_pos
    var head_rot: Vector3 = _head_base_rot
    var arm_l_rot: Vector3 = _arm_l_base_rot
    var arm_r_rot: Vector3 = _arm_r_base_rot
    var leg_l_rot: Vector3 = _leg_l_base_rot
    var leg_r_rot: Vector3 = _leg_r_base_rot
    var jaw_rot: Vector3 = _jaw_base_rot

    if frozen and dead <= 0.001:
        # Eerie stillness: everything returns to base except the head, which
        # tracks the watcher with a slow, wrong tilt.
        head_rot.y += sin(_time * 0.65) * 0.22
        head_rot.z += sin(_time * 0.43) * 0.1
        head_rot.x += 0.06 + sin(_time * 0.9) * 0.03
        jaw_rot.x -= 0.12 + sin(_time * 1.7) * 0.04
        _apply_pose(delta, 26.0, torso_pos, torso_rot, head_rot, jaw_rot, arm_l_rot, arm_r_rot, leg_l_rot, leg_r_rot)
        return

    match enemy_type:
        "walker":
            # Shamble: wide leg swing, rolling sway, arms dragging forward.
            leg_l_rot.x += swing * 0.55 * speed_f
            leg_r_rot.x += swing2 * 0.55 * speed_f
            arm_l_rot.x += swing2 * 0.28 * speed_f
            arm_r_rot.x += swing * 0.28 * speed_f
            torso_rot.z += sin(phase * 0.5) * 0.13 * speed_f
            torso_rot.y += sin(phase * 0.5) * 0.1 * speed_f
            torso_pos.y += absf(cos(phase)) * 0.035 * speed_f
            head_rot.z += sin(phase * 0.5 + 0.6) * 0.12
            head_rot.x += sin(phase * 2.0) * 0.05 * speed_f
            jaw_rot.x -= 0.25 + sin(_time * 2.3) * 0.12
        "runner":
            leg_l_rot.x += swing * 0.95 * speed_f
            leg_r_rot.x += swing2 * 0.95 * speed_f
            arm_l_rot.x += swing2 * 0.85 * speed_f
            arm_r_rot.x += swing * 0.85 * speed_f
            torso_rot.x -= 0.14 * speed_f
            torso_rot.y += swing * 0.12 * speed_f
            torso_pos.y += absf(sin(phase)) * 0.07 * speed_f
            head_rot.x += sin(phase * 2.0) * 0.06 * speed_f
            jaw_rot.x -= 0.35 + maxf(0.0, sin(_time * 3.1)) * 0.2
        "crawler":
            # Diagonal scuttle pairs: front-left with rear-right.
            arm_l_rot.x += swing * 0.7 * speed_f
            leg_r_rot.x += swing * 0.7 * speed_f
            arm_r_rot.x += swing2 * 0.7 * speed_f
            leg_l_rot.x += swing2 * 0.7 * speed_f
            torso_rot.z += sin(phase) * 0.09 * speed_f
            torso_rot.y += sin(phase * 0.5) * 0.08 * speed_f
            torso_pos.y += absf(sin(phase)) * 0.03 * speed_f
            head_rot.y += sin(phase * 0.5) * 0.16
            head_rot.x += sin(phase * 2.0) * 0.05 * speed_f
            jaw_rot.x -= 0.3 + absf(sin(_time * 4.2)) * 0.25
            if tail != null:
                tail.rotation.z = sin(phase * 0.5) * 0.35 * speed_f
        "brute":
            # Heavy stomp: short strides, deep bob, rolling shoulders.
            leg_l_rot.x += swing * 0.42 * speed_f
            leg_r_rot.x += swing2 * 0.42 * speed_f
            arm_l_rot.x += swing2 * 0.34 * speed_f
            arm_r_rot.x += swing * 0.34 * speed_f
            torso_rot.z += sin(phase) * 0.07 * speed_f
            torso_rot.y += swing * 0.08 * speed_f
            torso_pos.y -= absf(sin(phase)) * 0.055 * speed_f
            head_rot.x += absf(sin(phase)) * 0.07 * speed_f
            jaw_rot.x -= 0.18 + sin(_time * 1.4) * 0.08
        "stalker":
            # Gliding: legs barely move under the cloak, arms trail, head
            # holds its tilt and sways against the stride.
            leg_l_rot.x += swing * 0.3 * speed_f
            leg_r_rot.x += swing2 * 0.3 * speed_f
            arm_l_rot.x += swing2 * 0.12 * speed_f
            arm_r_rot.x += swing * 0.12 * speed_f
            arm_l_rot.z -= sin(_time * 0.8) * 0.05
            arm_r_rot.z += sin(_time * 0.8 + 1.2) * 0.05
            torso_pos.y += sin(phase) * 0.02 * speed_f
            torso_rot.z += sin(_time * 0.5) * 0.03
            head_rot.z += sin(_time * 0.37) * 0.09
            head_rot.y += sin(_time * 0.53) * 0.14
            jaw_rot.x -= 0.15 + sin(_time * 1.1) * 0.06

    if windup > 0.001 and dead <= 0.001:
        # Rear back and raise both arms, then lean into the strike. The
        # lean grows with windup so the attack reads before it lands.
        var raise: float = windup * windup * (3.0 - 2.0 * windup)
        arm_l_rot.x += raise * 2.15
        arm_r_rot.x += raise * 2.15
        arm_l_rot.z -= raise * 0.38
        arm_r_rot.z += raise * 0.38
        torso_rot.x += raise * 0.22 - windup * 0.5
        torso_pos.y += raise * 0.06
        head_rot.x -= windup * 0.25
        jaw_rot.x -= windup * 0.65
        if enemy_type == "crawler":
            torso_pos.y -= windup * 0.12
            leg_l_rot.x -= windup * 0.5
            leg_r_rot.x -= windup * 0.5
        if enemy_type == "brute":
            torso_rot.x += raise * 0.18
            torso_pos.y += raise * 0.14

    if dead > 0.001:
        arm_l_rot.x += dead * 0.7
        arm_r_rot.x += dead * 0.45
        arm_l_rot.z -= dead * 0.5
        arm_r_rot.z += dead * 0.5
        head_rot.x += dead * 0.4
        jaw_rot.x -= dead * 0.5

    _apply_pose(delta, 20.0, torso_pos, torso_rot, head_rot, jaw_rot, arm_l_rot, arm_r_rot, leg_l_rot, leg_r_rot)


func _apply_pose(delta: float, rate: float, torso_pos: Vector3, torso_rot: Vector3, head_rot: Vector3, jaw_rot: Vector3, arm_l_rot: Vector3, arm_r_rot: Vector3, leg_l_rot: Vector3, leg_r_rot: Vector3) -> void:
    var w: float = 1.0
    if delta > 0.0:
        w = 1.0 - exp(-rate * delta)
    torso.position = torso.position.lerp(torso_pos, w)
    torso.rotation = torso.rotation.lerp(torso_rot, w)
    if head != null:
        head.rotation = head.rotation.lerp(head_rot, w)
    if jaw != null:
        jaw.rotation = jaw.rotation.lerp(jaw_rot, w)
    if arm_l != null:
        arm_l.rotation = arm_l.rotation.lerp(arm_l_rot, w)
    if arm_r != null:
        arm_r.rotation = arm_r.rotation.lerp(arm_r_rot, w)
    if leg_l != null:
        leg_l.rotation = leg_l.rotation.lerp(leg_l_rot, w)
    if leg_r != null:
        leg_r.rotation = leg_r.rotation.lerp(leg_r_rot, w)
