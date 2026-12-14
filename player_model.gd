class_name PlayerModel
extends Node3D

## Original tactical operative for DEAD MILE, built only from MeshFactory
## primitives. The model stands on y = 0, is about 1.85 m tall and faces -Z.
## A chest aim pivot carries four distinct gun models; only the selected gun
## is visible. Arms use a small two-bone IK solve so the gloves stay on the
## grips while the left arm is free to swing at the hip or work a reload.

const COLOR_UNIFORM := Color(0.23, 0.26, 0.17)
const COLOR_UNIFORM_DARK := Color(0.16, 0.18, 0.12)
const COLOR_PANTS := Color(0.20, 0.21, 0.15)
const COLOR_PANTS_DARK := Color(0.14, 0.15, 0.11)
const COLOR_VEST := Color(0.12, 0.13, 0.10)
const COLOR_VEST_LIGHT := Color(0.28, 0.29, 0.20)
const COLOR_TAN := Color(0.48, 0.39, 0.25)
const COLOR_TAN_DARK := Color(0.34, 0.27, 0.17)
const COLOR_HELMET := Color(0.25, 0.28, 0.18)
const COLOR_SKIN := Color(0.62, 0.43, 0.30)
const COLOR_BEARD := Color(0.16, 0.11, 0.08)
const COLOR_GLOVE := Color(0.10, 0.10, 0.09)
const COLOR_BOOT := Color(0.13, 0.11, 0.09)
const COLOR_GUNMETAL := Color(0.07, 0.075, 0.08)
const COLOR_POLYMER := Color(0.13, 0.13, 0.12)
const COLOR_WOOD := Color(0.42, 0.25, 0.13)
const COLOR_AMBER := Color(0.85, 0.58, 0.18)
const COLOR_LENS := Color(0.25, 0.75, 0.85)
const COLOR_SCOPE_LENS := Color(0.20, 0.45, 0.95)
const COLOR_SHELL := Color(0.62, 0.12, 0.08)

const UPPER_ARM_LENGTH: float = 0.36
const FOREARM_LENGTH: float = 0.34
const THIGH_LENGTH: float = 0.46
const SHIN_LENGTH: float = 0.42
const HIP_HEIGHT: float = 0.98
const TORSO_HEIGHT: float = 1.02
const SHOULDER_Y: float = 0.46
const SHOULDER_X: float = 0.25

var current_weapon: int = 0

var _built: bool = false
var _body_root: Node3D = null
var _pelvis: Node3D = null
var _torso: Node3D = null
var _head: Node3D = null
var _aim_pivot: Node3D = null

var _hip_l: Node3D = null
var _hip_r: Node3D = null
var _knee_l: Node3D = null
var _knee_r: Node3D = null
var _ankle_l: Node3D = null
var _ankle_r: Node3D = null

var _shoulder_l: Node3D = null
var _shoulder_r: Node3D = null
var _elbow_l: Node3D = null
var _elbow_r: Node3D = null

var _guns: Array = []
var _muzzles: Array = []

# Grip positions in each gun's local space (gun forward is -Z).
var _right_grips: Array = [
    Vector3(0.0, -0.18, 0.10),
    Vector3(0.0, -0.17, 0.08),
    Vector3(0.0, -0.18, 0.12),
    Vector3(0.0, -0.18, 0.12),
]
var _left_grips: Array = [
    Vector3(0.0, -0.13, -0.30),
    Vector3(0.0, -0.12, -0.23),
    Vector3(0.0, -0.10, -0.34),
    Vector3(0.0, -0.10, -0.30),
]

var _time: float = 0.0
var _phase: float = 0.0
var _recoil: float = 0.0
var _weapon_raise: float = 0.0
var _solved_shoulder_basis: Basis = Basis.IDENTITY
var _solved_forearm_basis: Basis = Basis.IDENTITY


func build() -> void:
    if _built:
        return
    _built = true

    _body_root = _make_node(self, "BodyRoot", Vector3.ZERO)
    _build_legs()
    _build_pelvis()
    _build_torso()
    _build_head()
    _build_arms()
    _build_guns()
    _apply_weapon_visibility()
    update_pose(0.0, 0.0, 0.0, false, 0.0, 0.0, 0.0)


func set_weapon(index: int) -> void:
    var clamped: int = clampi(index, 0, 3)
    if clamped == current_weapon and _built:
        _apply_weapon_visibility()
        return
    current_weapon = clamped
    if _built:
        _apply_weapon_visibility()
        _weapon_raise = 1.0


func add_recoil(amount: float) -> void:
    _recoil = clampf(_recoil + maxf(amount, 0.0), 0.0, 1.0)


func get_muzzle_position() -> Vector3:
    if _built and current_weapon >= 0 and current_weapon < _muzzles.size():
        var muzzle: Node3D = _muzzles[current_weapon] as Node3D
        if muzzle != null and is_instance_valid(muzzle):
            return muzzle.global_position
    return global_position + Vector3(0.2, 1.42, -0.7)


func update_pose(
    delta: float,
    speed: float,
    aim_amount: float,
    sprinting: bool,
    dodge_amount: float,
    dead_amount: float,
    reload_progress: float
) -> void:
    if not _built:
        build()
    if _body_root == null or _torso == null or _aim_pivot == null:
        return

    var dt: float = clampf(delta, 0.0, 0.1)
    var spd: float = maxf(speed, 0.0)
    var aim: float = clampf(aim_amount, 0.0, 1.0)
    var dodge: float = clampf(dodge_amount, 0.0, 1.0)
    var dead: float = clampf(dead_amount, 0.0, 1.0)
    var dead_ease: float = dead * dead * (3.0 - 2.0 * dead)
    var reload_p: float = clampf(reload_progress, 0.0, 1.0)
    var reloading: bool = reload_p > 0.001 and reload_p < 0.999
    var reload_wave: float = sin(reload_p * PI) if reloading else 0.0

    _time += dt
    if spd > 0.05:
        _phase += dt * (2.4 + spd * 1.05)
    _recoil *= exp(-dt * 9.0)
    if _recoil < 0.001:
        _recoil = 0.0
    _weapon_raise = move_toward(_weapon_raise, 0.0, dt * 4.5)

    var move_factor: float = clampf(spd / 5.2, 0.0, 1.0)
    var sprint_factor: float = 1.0 if sprinting else 0.0
    sprint_factor *= 1.0 - aim
    var breath: float = sin(_time * 1.7)
    var bob: float = absf(sin(_phase)) * 0.038 * move_factor
    bob += breath * 0.004 * (1.0 - move_factor)
    var crouch: float = aim * 0.045 + dodge * 0.30
    crouch *= 1.0 - dead_ease

    # Death falls backward (+Z) around the feet; dodge adds a side tilt.
    _body_root.position = Vector3(0.0, dead_ease * 0.05, dead_ease * 0.12)
    _body_root.rotation = Vector3(
        dead_ease * 1.42,
        0.0,
        dodge * 0.30 * (1.0 - dead_ease)
    )

    # Pelvis and torso: bob, counter-sway, sprint/dodge lean, breathing.
    var pelvis_yaw: float = sin(_phase) * 0.09 * move_factor
    pelvis_yaw += aim * 0.10
    _pelvis.position = Vector3(0.0, 0.99 + bob * 0.65 - crouch * 0.72, 0.0)
    _pelvis.rotation = Vector3(
        -dodge * 0.18 - sprint_factor * 0.05,
        pelvis_yaw * (1.0 - dead_ease),
        sin(_phase) * 0.035 * move_factor
    )

    var torso_lean: float = -0.03
    torso_lean -= move_factor * 0.06
    torso_lean -= sprint_factor * 0.17
    torso_lean -= dodge * 0.42
    torso_lean -= reload_wave * 0.08
    torso_lean += aim * 0.035
    torso_lean += breath * 0.012 * (1.0 - move_factor) * (1.0 - aim)
    torso_lean += _recoil * 0.035
    var torso_yaw: float = -sin(_phase) * 0.07 * move_factor
    torso_yaw -= aim * 0.13
    torso_yaw += sprint_factor * sin(_phase) * 0.05
    _torso.position = Vector3(0.0, TORSO_HEIGHT + bob - crouch, 0.0)
    _torso.rotation = Vector3(
        torso_lean * (1.0 - dead_ease),
        torso_yaw * (1.0 - dead_ease),
        sin(_phase) * 0.025 * move_factor - dodge * 0.10
    )

    # Head counter-rotates against the torso and settles behind the sights.
    var idle_look: float = (1.0 - move_factor) * (1.0 - aim) * (1.0 - dead_ease)
    _head.rotation = Vector3(
        -aim * 0.06 - reload_wave * 0.16 + breath * 0.008 * idle_look,
        -torso_yaw * 0.65 + sin(_time * 0.35) * 0.13 * idle_look,
        dodge * 0.12
    )

    _pose_legs(spd, move_factor, sprint_factor, aim, dodge, dead_ease, bob, crouch)
    _pose_gun(aim, sprint_factor, dodge, dead_ease, reload_wave, breath, torso_yaw)
    _pose_arms(
        move_factor, sprint_factor, aim, dodge, dead_ease,
        reload_p, reloading, reload_wave
    )


# --------------------------------------------------------------------- posing

func _pose_legs(
    spd: float,
    move_factor: float,
    sprint_factor: float,
    aim: float,
    dodge: float,
    dead_ease: float,
    bob: float,
    crouch: float
) -> void:
    var swing: float = 0.0
    if spd > 0.05:
        swing = 0.28 + move_factor * 0.48 + sprint_factor * 0.24
    var hip_y: float = HIP_HEIGHT + bob * 0.35 - crouch * 0.58

    for side_index in range(2):
        var side: float = -1.0 if side_index == 0 else 1.0
        var phase: float = _phase if side < 0.0 else _phase + PI
        var hip: Node3D = _hip_l if side < 0.0 else _hip_r
        var knee: Node3D = _knee_l if side < 0.0 else _knee_r
        var ankle: Node3D = _ankle_l if side < 0.0 else _ankle_r
        if hip == null or knee == null or ankle == null:
            continue

        # Idle stance is slightly staggered; aiming widens and staggers more.
        var idle_hip: float = 0.07 if side < 0.0 else -0.06
        var aim_hip: float = 0.20 if side < 0.0 else -0.24
        var hip_pitch: float = sin(phase) * swing
        hip_pitch += idle_hip * (1.0 - move_factor)
        hip_pitch += aim_hip * aim * (1.0 - move_factor * 0.55)
        var dodge_hip: float = 0.58 if side < 0.0 else -0.48
        hip_pitch = lerpf(hip_pitch, dodge_hip, dodge)
        hip_pitch = lerpf(hip_pitch, 0.03 * side, dead_ease)

        # Knee bends (foot back, negative pitch) while the leg swings through.
        var knee_bend: float = pow(maxf(cos(phase), 0.0), 1.4)
        knee_bend *= 0.25 + move_factor * 0.75 + sprint_factor * 0.35
        knee_bend += aim * 0.20 + dodge * (0.95 if side < 0.0 else 0.30)
        knee_bend += 0.06 * (1.0 - move_factor)
        knee_bend *= 1.0 - dead_ease

        hip.position = Vector3(side * 0.13, hip_y, 0.0)
        hip.rotation = Vector3(
            hip_pitch,
            0.0,
            side * (0.045 + aim * 0.055 + dodge * 0.05)
        )
        knee.rotation = Vector3(-knee_bend, 0.0, 0.0)
        # Keep the boot roughly flat against the ground.
        ankle.rotation = Vector3(
            -(hip_pitch - knee_bend) * 0.72,
            side * 0.06,
            0.0
        )


func _pose_gun(
    aim: float,
    sprint_factor: float,
    dodge: float,
    dead_ease: float,
    reload_wave: float,
    breath: float,
    torso_yaw: float
) -> void:
    var hip_pos: Vector3 = Vector3(0.20, 0.31, -0.14)
    var aim_pos: Vector3 = Vector3(0.21, 0.40, -0.16)
    var pos: Vector3 = hip_pos.lerp(aim_pos, aim)
    pos.y -= sprint_factor * 0.07
    pos.y -= reload_wave * 0.045
    pos.y -= _weapon_raise * 0.15
    pos.y += breath * 0.005 * (1.0 - aim)
    pos.z += sprint_factor * 0.03
    pos.z += _recoil * 0.07

    var pitch: float = lerpf(-0.14, 0.0, aim)
    pitch -= sprint_factor * 0.52
    pitch -= dodge * 0.34
    pitch -= reload_wave * 0.22
    pitch -= _weapon_raise * 0.55
    pitch -= dead_ease * 0.45
    pitch += _recoil * 0.30

    # Counter most of the torso yaw so the muzzle stays on the aim line.
    var yaw: float = (1.0 - aim) * 0.07 + sprint_factor * 0.16 - torso_yaw * 0.62
    var roll: float = sprint_factor * 0.30
    roll += reload_wave * 0.62
    roll -= dodge * 0.22
    roll += _weapon_raise * 0.18

    _aim_pivot.transform = Transform3D(
        Basis.from_euler(Vector3(pitch, yaw, roll)),
        pos
    )


func _pose_arms(
    move_factor: float,
    sprint_factor: float,
    aim: float,
    dodge: float,
    dead_ease: float,
    reload_p: float,
    reloading: bool,
    reload_wave: float
) -> void:
    var gun_basis: Basis = _aim_pivot.transform.basis
    var gun_pos: Vector3 = _aim_pivot.position
    var right_grip: Vector3 = _right_grips[current_weapon]
    var left_grip: Vector3 = _left_grips[current_weapon]
    var right_target: Vector3 = gun_pos + gun_basis * right_grip
    var left_target: Vector3 = gun_pos + gun_basis * left_grip

    # Right hand stays on the pistol grip in every living pose.
    _solve_arm(1.0, Vector3(SHOULDER_X, SHOULDER_Y, 0.0), right_target)
    var right_shoulder: Basis = _solved_shoulder_basis
    var right_forearm: Basis = _solved_forearm_basis
    right_shoulder = _blend_basis(
        right_shoulder, Basis.from_euler(Vector3(-0.35, 0.0, 1.15)), dead_ease
    )
    right_forearm = _blend_basis(
        right_forearm, Basis.from_euler(Vector3(0.25, 0.0, 0.20)), dead_ease
    )
    _apply_arm(_shoulder_r, _elbow_r, right_shoulder, right_forearm)

    # Left hand: swings at the hip, grips when aiming/dodging, and works
    # pouch -> magwell -> foregrip across a reload.
    if reloading:
        var pouch: Vector3 = Vector3(-0.11, 0.04, -0.30)
        var magwell: Vector3 = gun_pos + gun_basis * Vector3(0.0, -0.24, -0.08)
        if reload_p < 0.38:
            left_target = left_target.lerp(pouch, _smooth01(reload_p / 0.38))
        elif reload_p < 0.68:
            left_target = pouch.lerp(magwell, _smooth01((reload_p - 0.38) / 0.30))
        else:
            left_target = magwell.lerp(
                left_target, _smooth01((reload_p - 0.68) / 0.32)
            )

    _solve_arm(-1.0, Vector3(-SHOULDER_X, SHOULDER_Y, 0.0), left_target)
    var ik_shoulder: Basis = _solved_shoulder_basis
    var ik_forearm: Basis = _solved_forearm_basis

    var swing_amp: float = move_factor * 0.55 + sprint_factor * 0.45
    var swing_pitch: float = sin(_phase + PI) * swing_amp
    var hip_shoulder_euler: Vector3 = Vector3(swing_pitch, 0.0, -0.15)
    var hip_elbow_euler: Vector3 = Vector3(
        0.28 + maxf(-sin(_phase + PI), 0.0) * 0.40 * move_factor,
        0.0,
        -0.06
    )
    var hip_shoulder: Basis = Basis.from_euler(hip_shoulder_euler)
    var hip_forearm: Basis = hip_shoulder * Basis.from_euler(hip_elbow_euler)

    var reload_blend: float = 0.0
    if reloading:
        reload_blend = _smooth01(reload_p / 0.12)
        reload_blend *= 1.0 - _smooth01((reload_p - 0.86) / 0.14)
    var grip_blend: float = maxf(aim, maxf(reload_blend, dodge * 0.85))
    grip_blend = maxf(grip_blend, reload_wave * 0.9)

    var left_shoulder: Basis = _blend_basis(hip_shoulder, ik_shoulder, grip_blend)
    var left_forearm: Basis = _blend_basis(hip_forearm, ik_forearm, grip_blend)
    left_shoulder = _blend_basis(
        left_shoulder, Basis.from_euler(Vector3(-0.35, 0.0, -1.15)), dead_ease
    )
    left_forearm = _blend_basis(
        left_forearm, Basis.from_euler(Vector3(0.25, 0.0, -0.20)), dead_ease
    )
    _apply_arm(_shoulder_l, _elbow_l, left_shoulder, left_forearm)


func _solve_arm(side: float, shoulder_pos: Vector3, target: Vector3) -> void:
    var to_target: Vector3 = target - shoulder_pos
    var max_reach: float = (UPPER_ARM_LENGTH + FOREARM_LENGTH) * 0.985
    var dist: float = clampf(to_target.length(), 0.16, max_reach)
    var dir: Vector3 = Vector3(0.0, -1.0, 0.0)
    if to_target.length() > 0.001:
        dir = to_target.normalized()
    var clamped_target: Vector3 = shoulder_pos + dir * dist

    var a: float = (
        UPPER_ARM_LENGTH * UPPER_ARM_LENGTH
        - FOREARM_LENGTH * FOREARM_LENGTH
        + dist * dist
    ) / (2.0 * dist)
    var h: float = sqrt(maxf(UPPER_ARM_LENGTH * UPPER_ARM_LENGTH - a * a, 0.0))
    var pole: Vector3 = Vector3(side * 0.75, -1.0, 0.60)
    pole = pole - dir * pole.dot(dir)
    if pole.length() < 0.001:
        pole = Vector3(side, 0.0, 0.0)
    pole = pole.normalized()
    var elbow_pos: Vector3 = shoulder_pos + dir * a + pole * h

    var upper_dir: Vector3 = (elbow_pos - shoulder_pos).normalized()
    var fore_dir: Vector3 = (clamped_target - elbow_pos).normalized()
    _solved_shoulder_basis = _basis_for_limb(
        upper_dir, Vector3(side, 0.0, 0.30)
    )
    _solved_forearm_basis = _basis_for_limb(
        fore_dir, Vector3(side * 0.6, -0.2, 0.45)
    )


func _basis_for_limb(direction: Vector3, pole_hint: Vector3) -> Basis:
    # Limbs hang along local -Y, so local +Y is opposite the limb direction.
    var y_axis: Vector3 = -direction.normalized()
    var z_axis: Vector3 = pole_hint - y_axis * pole_hint.dot(y_axis)
    if z_axis.length() < 0.001:
        z_axis = Vector3(0.0, 0.0, 1.0) - y_axis * y_axis.z
    if z_axis.length() < 0.001:
        z_axis = Vector3.RIGHT
    z_axis = z_axis.normalized()
    var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
    z_axis = x_axis.cross(y_axis).normalized()
    return Basis(x_axis, y_axis, z_axis)


func _blend_basis(from_basis: Basis, to_basis: Basis, amount: float) -> Basis:
    var t: float = clampf(amount, 0.0, 1.0)
    if t <= 0.001:
        return from_basis
    if t >= 0.999:
        return to_basis
    var from_q: Quaternion = from_basis.get_rotation_quaternion()
    var to_q: Quaternion = to_basis.get_rotation_quaternion()
    return Basis(from_q.slerp(to_q, t).normalized())


func _apply_arm(
    shoulder: Node3D,
    elbow: Node3D,
    shoulder_basis: Basis,
    forearm_basis: Basis
) -> void:
    if shoulder == null or elbow == null:
        return
    shoulder.transform = Transform3D(shoulder_basis, shoulder.position)
    elbow.transform = Transform3D(
        shoulder_basis.inverse() * forearm_basis,
        Vector3(0.0, -UPPER_ARM_LENGTH, 0.0)
    )


func _smooth01(value: float) -> float:
    var t: float = clampf(value, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# -------------------------------------------------------------------- building

func _make_node(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
    var node: Node3D = Node3D.new()
    node.name = node_name
    node.position = pos
    parent.add_child(node)
    return node


func _build_legs() -> void:
    for side_index in range(2):
        var side: float = -1.0 if side_index == 0 else 1.0
        var suffix: String = "L" if side < 0.0 else "R"
        var hip: Node3D = MeshFactory.limb(
            _body_root,
            Vector3(side * 0.13, HIP_HEIGHT, 0.0),
            COLOR_PANTS,
            0.105,
            THIGH_LENGTH
        )
        hip.name = "Hip" + suffix
        var knee: Node3D = MeshFactory.limb(
            hip, Vector3(0.0, -THIGH_LENGTH, 0.0),
            COLOR_PANTS_DARK, 0.085, SHIN_LENGTH
        )
        knee.name = "Knee" + suffix
        var ankle: Node3D = _make_node(
            knee, "Ankle" + suffix, Vector3(0.0, -SHIN_LENGTH, 0.0)
        )

        # Knee pad, shin guard and cargo/holster detail.
        MeshFactory.box(
            hip, Vector3(0.0, -THIGH_LENGTH, -0.095),
            Vector3(0.16, 0.18, 0.06), COLOR_VEST
        )
        MeshFactory.box(
            knee, Vector3(0.0, -0.27, -0.082),
            Vector3(0.15, 0.26, 0.045), COLOR_UNIFORM_DARK
        )
        if side > 0.0:
            MeshFactory.box(
                hip, Vector3(0.135, -0.20, -0.01),
                Vector3(0.07, 0.24, 0.13), COLOR_VEST
            )
            MeshFactory.box(
                hip, Vector3(0.135, -0.10, -0.01),
                Vector3(0.075, 0.07, 0.14), COLOR_TAN_DARK
            )
        else:
            MeshFactory.box(
                hip, Vector3(-0.13, -0.22, 0.0),
                Vector3(0.06, 0.18, 0.16), COLOR_TAN_DARK
            )

        # Boot: sole, upper, toe cap and heel, toe toward -Z.
        MeshFactory.box(
            ankle, Vector3(0.0, -0.058, -0.055),
            Vector3(0.145, 0.07, 0.32), COLOR_BOOT
        )
        MeshFactory.box(
            ankle, Vector3(0.0, -0.005, -0.045),
            Vector3(0.135, 0.09, 0.27), Color(0.20, 0.17, 0.12)
        )
        MeshFactory.box(
            ankle, Vector3(0.0, -0.028, -0.195),
            Vector3(0.14, 0.075, 0.10), COLOR_BOOT
        )
        MeshFactory.box(
            ankle, Vector3(0.0, -0.055, 0.095),
            Vector3(0.14, 0.08, 0.07), COLOR_BOOT
        )
        MeshFactory.box(
            ankle, Vector3(0.0, 0.045, -0.06),
            Vector3(0.11, 0.035, 0.16), COLOR_TAN_DARK
        )

        if side < 0.0:
            _hip_l = hip
            _knee_l = knee
            _ankle_l = ankle
        else:
            _hip_r = hip
            _knee_r = knee
            _ankle_r = ankle


func _build_pelvis() -> void:
    _pelvis = _make_node(_body_root, "Pelvis", Vector3(0.0, 0.99, 0.0))
    MeshFactory.box(
        _pelvis, Vector3.ZERO, Vector3(0.37, 0.24, 0.27), COLOR_PANTS
    )
    MeshFactory.box(
        _pelvis, Vector3(0.0, 0.105, 0.0),
        Vector3(0.39, 0.09, 0.29), COLOR_VEST
    )
    MeshFactory.box(
        _pelvis, Vector3(0.0, 0.105, -0.152),
        Vector3(0.10, 0.055, 0.02), COLOR_AMBER
    )
    MeshFactory.box(
        _pelvis, Vector3(0.0, -0.10, -0.13),
        Vector3(0.20, 0.16, 0.05), COLOR_VEST_LIGHT
    )
    MeshFactory.box(
        _pelvis, Vector3(-0.22, 0.02, 0.03),
        Vector3(0.09, 0.18, 0.16), COLOR_TAN_DARK
    )
    MeshFactory.box(
        _pelvis, Vector3(0.22, 0.02, 0.03),
        Vector3(0.09, 0.18, 0.16), COLOR_TAN_DARK
    )
    MeshFactory.box(
        _pelvis, Vector3(0.0, 0.03, 0.165),
        Vector3(0.26, 0.17, 0.07), COLOR_VEST_LIGHT
    )


func _build_torso() -> void:
    _torso = _make_node(_body_root, "Torso", Vector3(0.0, TORSO_HEIGHT, 0.0))

    MeshFactory.box(
        _torso, Vector3(0.0, 0.16, 0.0),
        Vector3(0.38, 0.34, 0.26), COLOR_UNIFORM
    )
    MeshFactory.box(
        _torso, Vector3(0.0, 0.38, 0.0),
        Vector3(0.46, 0.36, 0.30), COLOR_UNIFORM
    )
    # Tactical vest: front plate, side plates, straps and collar.
    MeshFactory.box(
        _torso, Vector3(0.0, 0.35, -0.175),
        Vector3(0.42, 0.43, 0.09), COLOR_VEST
    )
    MeshFactory.box(
        _torso, Vector3(-0.245, 0.34, 0.0),
        Vector3(0.07, 0.36, 0.28), COLOR_VEST
    )
    MeshFactory.box(
        _torso, Vector3(0.245, 0.34, 0.0),
        Vector3(0.07, 0.36, 0.28), COLOR_VEST
    )
    MeshFactory.box(
        _torso, Vector3(-0.15, 0.575, -0.01),
        Vector3(0.13, 0.075, 0.34), COLOR_VEST_LIGHT
    )
    MeshFactory.box(
        _torso, Vector3(0.15, 0.575, -0.01),
        Vector3(0.13, 0.075, 0.34), COLOR_VEST_LIGHT
    )
    MeshFactory.box(
        _torso, Vector3(0.0, 0.585, 0.0),
        Vector3(0.25, 0.09, 0.25), COLOR_UNIFORM_DARK
    )

    # Magazine pouches with flaps across the lower vest.
    for i in range(3):
        var pouch_x: float = -0.14 + float(i) * 0.14
        MeshFactory.box(
            _torso, Vector3(pouch_x, 0.19, -0.245),
            Vector3(0.115, 0.17, 0.07), COLOR_TAN_DARK
        )
        MeshFactory.box(
            _torso, Vector3(pouch_x, 0.285, -0.25),
            Vector3(0.12, 0.045, 0.075), COLOR_VEST_LIGHT
        )
    # Admin pouch, radio, patch and name tape.
    MeshFactory.box(
        _torso, Vector3(-0.11, 0.46, -0.235),
        Vector3(0.19, 0.13, 0.055), COLOR_VEST_LIGHT
    )
    MeshFactory.box(
        _torso, Vector3(0.14, 0.44, -0.245),
        Vector3(0.10, 0.18, 0.06), COLOR_GUNMETAL
    )
    MeshFactory.cylinder(
        _torso, Vector3(0.17, 0.62, -0.24),
        0.008, 0.008, 0.22, COLOR_GUNMETAL,
        Vector3(0.0, 0.0, -0.10), 0.0, 6
    )
    MeshFactory.box(
        _torso, Vector3(-0.11, 0.46, -0.268),
        Vector3(0.09, 0.055, 0.012), COLOR_AMBER,
        Vector3.ZERO, 0.25
    )
    MeshFactory.box(
        _torso, Vector3(0.02, 0.545, -0.228),
        Vector3(0.20, 0.04, 0.015), COLOR_TAN
    )

    # Backpack with flap, pockets, bedroll and whip antenna.
    MeshFactory.box(
        _torso, Vector3(0.0, 0.35, 0.26),
        Vector3(0.37, 0.48, 0.19), COLOR_TAN_DARK
    )
    MeshFactory.box(
        _torso, Vector3(0.0, 0.53, 0.345),
        Vector3(0.34, 0.16, 0.05), COLOR_TAN
    )
    MeshFactory.box(
        _torso, Vector3(-0.10, 0.28, 0.365),
        Vector3(0.14, 0.20, 0.045), COLOR_VEST_LIGHT
    )
    MeshFactory.box(
        _torso, Vector3(0.10, 0.28, 0.365),
        Vector3(0.14, 0.20, 0.045), COLOR_VEST_LIGHT
    )
    MeshFactory.cylinder(
        _torso, Vector3(0.0, 0.66, 0.27),
        0.085, 0.085, 0.42, COLOR_TAN,
        Vector3(0.0, 0.0, PI * 0.5), 0.0, 10
    )
    MeshFactory.cylinder(
        _torso, Vector3(0.17, 0.82, 0.29),
        0.007, 0.009, 0.58, COLOR_GUNMETAL,
        Vector3(0.0, 0.0, -0.13), 0.0, 6
    )
    MeshFactory.sphere(
        _torso, Vector3(0.208, 1.105, 0.29),
        0.016, Vector3.ONE, COLOR_AMBER, Vector3.ZERO, 0.8, false
    )

    # Shoulder pads.
    MeshFactory.sphere(
        _torso, Vector3(-0.27, 0.48, 0.0),
        0.13, Vector3(1.0, 0.75, 1.0), COLOR_VEST
    )
    MeshFactory.sphere(
        _torso, Vector3(0.27, 0.48, 0.0),
        0.13, Vector3(1.0, 0.75, 1.0), COLOR_VEST
    )


func _build_head() -> void:
    _head = _make_node(_torso, "Head", Vector3(0.0, 0.56, 0.0))
    MeshFactory.cylinder(
        _head, Vector3(0.0, -0.02, 0.0),
        0.065, 0.075, 0.16, COLOR_SKIN, Vector3.ZERO, 0.0, 10
    )
    MeshFactory.sphere(
        _head, Vector3(0.0, 0.11, 0.0),
        0.135, Vector3(0.92, 1.05, 0.98), COLOR_SKIN
    )
    MeshFactory.box(
        _head, Vector3(0.0, 0.015, -0.045),
        Vector3(0.17, 0.13, 0.17), COLOR_SKIN
    )
    MeshFactory.box(
        _head, Vector3(0.0, -0.018, -0.105),
        Vector3(0.16, 0.11, 0.07), COLOR_BEARD
    )
    MeshFactory.box(
        _head, Vector3(0.0, 0.085, -0.14),
        Vector3(0.045, 0.07, 0.05), COLOR_SKIN
    )

    # Goggles with emissive lenses and a wrap-around strap.
    MeshFactory.box(
        _head, Vector3(0.0, 0.145, -0.122),
        Vector3(0.255, 0.095, 0.055), COLOR_GUNMETAL
    )
    MeshFactory.box(
        _head, Vector3(-0.064, 0.145, -0.155),
        Vector3(0.105, 0.062, 0.018), COLOR_LENS,
        Vector3.ZERO, 0.55, false
    )
    MeshFactory.box(
        _head, Vector3(0.064, 0.145, -0.155),
        Vector3(0.105, 0.062, 0.018), COLOR_LENS,
        Vector3.ZERO, 0.55, false
    )
    MeshFactory.box(
        _head, Vector3(-0.14, 0.145, -0.01),
        Vector3(0.035, 0.045, 0.25), COLOR_GUNMETAL
    )
    MeshFactory.box(
        _head, Vector3(0.14, 0.145, -0.01),
        Vector3(0.035, 0.045, 0.25), COLOR_GUNMETAL
    )
    MeshFactory.box(
        _head, Vector3(0.0, 0.145, 0.125),
        Vector3(0.24, 0.045, 0.035), COLOR_GUNMETAL
    )

    # Helmet dome, brim, band, front mount, side rails and patch.
    MeshFactory.sphere(
        _head, Vector3(0.0, 0.185, 0.01),
        0.17, Vector3(1.08, 0.72, 1.14), COLOR_HELMET
    )
    var brim: MeshInstance3D = MeshFactory.cylinder(
        _head, Vector3(0.0, 0.132, 0.0),
        0.205, 0.205, 0.032, COLOR_HELMET,
        Vector3.ZERO, 0.0, 14
    )
    brim.scale = Vector3(1.0, 1.0, 1.12)
    var band: MeshInstance3D = MeshFactory.cylinder(
        _head, Vector3(0.0, 0.15, 0.005),
        0.185, 0.185, 0.055, COLOR_TAN_DARK,
        Vector3.ZERO, 0.0, 14
    )
    band.scale = Vector3(1.0, 1.0, 1.10)
    MeshFactory.box(
        _head, Vector3(0.0, 0.125, -0.205),
        Vector3(0.24, 0.025, 0.11), COLOR_HELMET
    )
    MeshFactory.box(
        _head, Vector3(0.0, 0.20, -0.18),
        Vector3(0.09, 0.09, 0.05), COLOR_GUNMETAL
    )
    MeshFactory.box(
        _head, Vector3(-0.185, 0.16, 0.0),
        Vector3(0.035, 0.05, 0.20), COLOR_GUNMETAL
    )
    MeshFactory.box(
        _head, Vector3(0.185, 0.16, 0.0),
        Vector3(0.035, 0.05, 0.20), COLOR_GUNMETAL
    )
    MeshFactory.box(
        _head, Vector3(0.205, 0.20, -0.05),
        Vector3(0.015, 0.06, 0.09), COLOR_AMBER,
        Vector3.ZERO, 0.2
    )
    MeshFactory.box(
        _head, Vector3(-0.125, 0.02, -0.02),
        Vector3(0.025, 0.16, 0.05), COLOR_GUNMETAL
    )
    MeshFactory.box(
        _head, Vector3(0.125, 0.02, -0.02),
        Vector3(0.025, 0.16, 0.05), COLOR_GUNMETAL
    )

    # Headset ear cups and boom microphone.
    for side_index in range(2):
        var side: float = -1.0 if side_index == 0 else 1.0
        MeshFactory.cylinder(
            _head, Vector3(side * 0.155, 0.10, 0.0),
            0.07, 0.07, 0.05, COLOR_GUNMETAL,
            Vector3(0.0, 0.0, PI * 0.5), 0.0, 12
        )
        MeshFactory.cylinder(
            _head, Vector3(side * 0.182, 0.10, 0.0),
            0.045, 0.045, 0.018, COLOR_TAN_DARK,
            Vector3(0.0, 0.0, PI * 0.5), 0.0, 12
        )
    MeshFactory.cylinder(
        _head, Vector3(0.115, 0.015, -0.105),
        0.011, 0.011, 0.20, COLOR_GUNMETAL,
        Vector3(1.15, 0.0, -0.25), 0.0, 6
    )
    MeshFactory.box(
        _head, Vector3(0.055, -0.028, -0.175),
        Vector3(0.055, 0.04, 0.07), COLOR_GUNMETAL
    )


func _build_arms() -> void:
    for side_index in range(2):
        var side: float = -1.0 if side_index == 0 else 1.0
        var suffix: String = "L" if side < 0.0 else "R"
        var shoulder: Node3D = MeshFactory.limb(
            _torso,
            Vector3(side * SHOULDER_X, SHOULDER_Y, 0.0),
            COLOR_UNIFORM,
            0.095,
            UPPER_ARM_LENGTH
        )
        shoulder.name = "Shoulder" + suffix
        var elbow: Node3D = MeshFactory.limb(
            shoulder, Vector3(0.0, -UPPER_ARM_LENGTH, 0.0),
            COLOR_UNIFORM_DARK, 0.078, FOREARM_LENGTH
        )
        elbow.name = "Elbow" + suffix

        # Tourniquet band, elbow pad and forearm guard.
        MeshFactory.cylinder(
            shoulder, Vector3(0.0, -0.15, 0.0),
            0.104, 0.104, 0.07,
            COLOR_AMBER if side < 0.0 else COLOR_TAN_DARK,
            Vector3.ZERO, 0.0, 10
        )
        MeshFactory.box(
            shoulder, Vector3(0.0, -UPPER_ARM_LENGTH, 0.075),
            Vector3(0.13, 0.15, 0.05), COLOR_VEST
        )
        MeshFactory.box(
            elbow, Vector3(0.0, -0.17, -0.072),
            Vector3(0.12, 0.23, 0.04), COLOR_VEST_LIGHT
        )
        MeshFactory.box(
            elbow, Vector3(side * 0.075, -0.10, 0.0),
            Vector3(0.025, 0.09, 0.09), COLOR_AMBER,
            Vector3.ZERO, 0.15
        )

        # Glove with fingers and thumb at the wrist end of the forearm.
        MeshFactory.sphere(
            elbow, Vector3(0.0, -FOREARM_LENGTH, 0.0),
            0.075, Vector3(0.9, 1.15, 1.0), COLOR_GLOVE
        )
        MeshFactory.box(
            elbow, Vector3(0.0, -FOREARM_LENGTH - 0.055, -0.02),
            Vector3(0.09, 0.10, 0.11), COLOR_GLOVE
        )
        MeshFactory.sphere(
            elbow,
            Vector3(-side * 0.06, -FOREARM_LENGTH - 0.02, -0.045),
            0.032, Vector3.ONE, COLOR_GLOVE
        )

        if side < 0.0:
            _shoulder_l = shoulder
            _elbow_l = elbow
        else:
            _shoulder_r = shoulder
            _elbow_r = elbow


func _build_guns() -> void:
    _aim_pivot = _make_node(_torso, "AimPivot", Vector3(0.20, 0.31, -0.14))
    _guns.clear()
    _muzzles.clear()
    _build_assault_rifle()
    _build_smg()
    _build_shotgun()
    _build_sniper()


func _apply_weapon_visibility() -> void:
    for i in range(_guns.size()):
        var gun: Node3D = _guns[i] as Node3D
        if gun != null and is_instance_valid(gun):
            gun.visible = i == current_weapon


func _make_gun(gun_name: String, muzzle_pos: Vector3) -> Node3D:
    var gun: Node3D = _make_node(_aim_pivot, gun_name, Vector3.ZERO)
    var muzzle: Marker3D = Marker3D.new()
    muzzle.name = "Muzzle"
    muzzle.position = muzzle_pos
    gun.add_child(muzzle)
    _guns.append(gun)
    _muzzles.append(muzzle)
    return gun


func _barrel(
    parent: Node3D,
    pos: Vector3,
    radius: float,
    length: float,
    color: Color
) -> MeshInstance3D:
    return MeshFactory.cylinder(
        parent, pos, radius, radius, length, color,
        Vector3(PI * 0.5, 0.0, 0.0), 0.0, 10
    )


func _build_assault_rifle() -> void:
    var gun: Node3D = _make_gun(
        "AssaultRifle", Vector3(0.0, 0.015, -0.84)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.02, 0.24),
        Vector3(0.075, 0.16, 0.28), COLOR_POLYMER
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.03, 0.395),
        Vector3(0.085, 0.20, 0.045), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.0, -0.02),
        Vector3(0.095, 0.15, 0.48), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.095, -0.09),
        Vector3(0.07, 0.035, 0.54), COLOR_POLYMER
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.01, -0.39),
        Vector3(0.105, 0.13, 0.30), COLOR_TAN_DARK
    )
    for i in range(3):
        MeshFactory.box(
            gun, Vector3(0.056, -0.01, -0.30 - float(i) * 0.09),
            Vector3(0.012, 0.05, 0.045), COLOR_GUNMETAL
        )
    _barrel(gun, Vector3(0.0, 0.015, -0.62), 0.022, 0.28, COLOR_GUNMETAL)
    _barrel(gun, Vector3(0.0, 0.015, -0.78), 0.035, 0.10, COLOR_POLYMER)
    MeshFactory.box(
        gun, Vector3(0.0, -0.20, -0.10),
        Vector3(0.075, 0.28, 0.11), COLOR_POLYMER,
        Vector3(-0.18, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.335, -0.125),
        Vector3(0.085, 0.035, 0.13), COLOR_GUNMETAL,
        Vector3(-0.18, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.17, 0.10),
        Vector3(0.075, 0.24, 0.10), COLOR_POLYMER,
        Vector3(-0.35, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.115, 0.015),
        Vector3(0.035, 0.025, 0.16), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.15, -0.30),
        Vector3(0.065, 0.18, 0.075), COLOR_POLYMER,
        Vector3(0.12, 0.0, 0.0)
    )
    # Red-dot optic and front sight post.
    MeshFactory.box(
        gun, Vector3(0.0, 0.115, -0.10),
        Vector3(0.045, 0.05, 0.08), COLOR_GUNMETAL
    )
    _barrel(gun, Vector3(0.0, 0.16, -0.10), 0.045, 0.16, COLOR_POLYMER)
    MeshFactory.cylinder(
        gun, Vector3(0.0, 0.16, -0.185),
        0.036, 0.036, 0.015, COLOR_LENS,
        Vector3(PI * 0.5, 0.0, 0.0), 0.7, 12, false
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.13, -0.52),
        Vector3(0.025, 0.10, 0.03), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.052, 0.02, 0.02),
        Vector3(0.012, 0.05, 0.12), COLOR_AMBER
    )


func _build_smg() -> void:
    var gun: Node3D = _make_gun("SMG", Vector3(0.0, 0.01, -0.66))
    MeshFactory.box(
        gun, Vector3(0.0, -0.01, 0.20),
        Vector3(0.07, 0.13, 0.20), COLOR_POLYMER
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.02, 0.315),
        Vector3(0.08, 0.17, 0.04), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.0, -0.02),
        Vector3(0.09, 0.14, 0.42), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.085, -0.04),
        Vector3(0.065, 0.03, 0.44), COLOR_POLYMER
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.01, -0.27),
        Vector3(0.10, 0.12, 0.16), COLOR_TAN_DARK
    )
    _barrel(gun, Vector3(0.0, 0.01, -0.51), 0.046, 0.30, COLOR_POLYMER)
    _barrel(gun, Vector3(0.0, 0.01, -0.38), 0.030, 0.08, COLOR_GUNMETAL)
    MeshFactory.box(
        gun, Vector3(0.0, -0.24, -0.08),
        Vector3(0.07, 0.34, 0.09), COLOR_POLYMER,
        Vector3(-0.08, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.415, -0.095),
        Vector3(0.08, 0.035, 0.11), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.16, 0.08),
        Vector3(0.07, 0.22, 0.095), COLOR_POLYMER,
        Vector3(-0.32, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.13, -0.23),
        Vector3(0.06, 0.15, 0.07), COLOR_POLYMER,
        Vector3(0.10, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.115, -0.08),
        Vector3(0.04, 0.045, 0.07), COLOR_GUNMETAL
    )
    _barrel(gun, Vector3(0.0, 0.15, -0.08), 0.038, 0.13, COLOR_POLYMER)
    MeshFactory.cylinder(
        gun, Vector3(0.0, 0.15, -0.15),
        0.030, 0.030, 0.014, COLOR_LENS,
        Vector3(PI * 0.5, 0.0, 0.0), 0.7, 12, false
    )
    MeshFactory.box(
        gun, Vector3(0.05, 0.0, -0.02),
        Vector3(0.012, 0.035, 0.24), COLOR_AMBER
    )
    MeshFactory.box(
        gun, Vector3(-0.05, 0.0, -0.02),
        Vector3(0.012, 0.035, 0.24), COLOR_AMBER
    )


func _build_shotgun() -> void:
    var gun: Node3D = _make_gun("Shotgun", Vector3(0.0, 0.02, -0.82))
    MeshFactory.box(
        gun, Vector3(0.0, -0.04, 0.27),
        Vector3(0.08, 0.17, 0.30), COLOR_WOOD,
        Vector3(0.10, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.06, 0.43),
        Vector3(0.085, 0.21, 0.045), COLOR_BOOT
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.0, 0.02),
        Vector3(0.10, 0.15, 0.34), COLOR_GUNMETAL
    )
    _barrel(gun, Vector3(0.0, 0.02, -0.48), 0.032, 0.62, COLOR_GUNMETAL)
    _barrel(gun, Vector3(0.0, -0.075, -0.44), 0.026, 0.56, COLOR_POLYMER)
    MeshFactory.box(
        gun, Vector3(0.0, 0.065, -0.42),
        Vector3(0.075, 0.025, 0.48), COLOR_POLYMER
    )
    for i in range(4):
        MeshFactory.box(
            gun, Vector3(0.0, 0.082, -0.26 - float(i) * 0.11),
            Vector3(0.04, 0.012, 0.05), COLOR_GUNMETAL
        )
    MeshFactory.box(
        gun, Vector3(0.0, -0.055, -0.36),
        Vector3(0.11, 0.11, 0.30), COLOR_WOOD
    )
    for i in range(3):
        MeshFactory.box(
            gun, Vector3(0.0, -0.055, -0.27 - float(i) * 0.09),
            Vector3(0.118, 0.118, 0.025), COLOR_TAN_DARK
        )
    MeshFactory.box(
        gun, Vector3(0.0, -0.17, 0.12),
        Vector3(0.075, 0.23, 0.10), COLOR_WOOD,
        Vector3(-0.34, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.115, 0.03),
        Vector3(0.035, 0.025, 0.15), COLOR_GUNMETAL
    )
    MeshFactory.sphere(
        gun, Vector3(0.0, 0.075, -0.76),
        0.016, Vector3.ONE, COLOR_AMBER, Vector3.ZERO, 0.6, false
    )
    # Side shell holder with three red shells.
    MeshFactory.box(
        gun, Vector3(0.058, 0.0, 0.04),
        Vector3(0.018, 0.10, 0.20), COLOR_POLYMER
    )
    for i in range(3):
        MeshFactory.cylinder(
            gun, Vector3(0.072, 0.0, -0.02 + float(i) * 0.06),
            0.018, 0.018, 0.075, COLOR_SHELL,
            Vector3.ZERO, 0.0, 8
        )


func _build_sniper() -> void:
    var gun: Node3D = _make_gun("Sniper", Vector3(0.0, 0.02, -1.00))
    MeshFactory.box(
        gun, Vector3(0.0, -0.04, 0.28),
        Vector3(0.08, 0.18, 0.32), COLOR_TAN_DARK,
        Vector3(0.08, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.045, 0.28),
        Vector3(0.085, 0.07, 0.26), COLOR_POLYMER
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.06, 0.45),
        Vector3(0.085, 0.22, 0.045), COLOR_BOOT
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.0, -0.02),
        Vector3(0.095, 0.14, 0.42), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.045, -0.34),
        Vector3(0.10, 0.11, 0.34), COLOR_TAN_DARK
    )
    _barrel(gun, Vector3(0.0, 0.02, -0.58), 0.024, 0.78, COLOR_GUNMETAL)
    _barrel(gun, Vector3(0.0, 0.02, -0.94), 0.040, 0.11, COLOR_POLYMER)
    MeshFactory.box(
        gun, Vector3(0.0, -0.17, -0.08),
        Vector3(0.075, 0.20, 0.11), COLOR_POLYMER,
        Vector3(-0.10, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.17, 0.12),
        Vector3(0.075, 0.23, 0.10), COLOR_POLYMER,
        Vector3(-0.36, 0.0, 0.0)
    )
    MeshFactory.box(
        gun, Vector3(0.0, -0.11, 0.03),
        Vector3(0.035, 0.025, 0.15), COLOR_GUNMETAL
    )
    # Bolt handle with knob on the right side.
    MeshFactory.cylinder(
        gun, Vector3(0.085, 0.01, 0.06),
        0.013, 0.013, 0.09, COLOR_GUNMETAL,
        Vector3(0.0, 0.0, PI * 0.5), 0.0, 8
    )
    MeshFactory.sphere(
        gun, Vector3(0.135, -0.015, 0.06),
        0.028, Vector3.ONE, COLOR_POLYMER
    )
    # Scope: mounts, tube, objective/ocular bells, turrets and lens.
    MeshFactory.box(
        gun, Vector3(0.0, 0.095, -0.18),
        Vector3(0.045, 0.07, 0.05), COLOR_GUNMETAL
    )
    MeshFactory.box(
        gun, Vector3(0.0, 0.095, 0.04),
        Vector3(0.045, 0.07, 0.05), COLOR_GUNMETAL
    )
    _barrel(gun, Vector3(0.0, 0.17, -0.07), 0.042, 0.34, COLOR_POLYMER)
    _barrel(gun, Vector3(0.0, 0.17, -0.27), 0.062, 0.09, COLOR_GUNMETAL)
    _barrel(gun, Vector3(0.0, 0.17, 0.115), 0.050, 0.07, COLOR_GUNMETAL)
    MeshFactory.cylinder(
        gun, Vector3(0.0, 0.17, -0.32),
        0.052, 0.052, 0.016, COLOR_SCOPE_LENS,
        Vector3(PI * 0.5, 0.0, 0.0), 0.9, 14, false
    )
    MeshFactory.cylinder(
        gun, Vector3(0.0, 0.235, -0.07),
        0.032, 0.032, 0.055, COLOR_GUNMETAL,
        Vector3.ZERO, 0.0, 10
    )
    MeshFactory.cylinder(
        gun, Vector3(0.065, 0.17, -0.07),
        0.032, 0.032, 0.05, COLOR_GUNMETAL,
        Vector3(0.0, 0.0, PI * 0.5), 0.0, 10
    )
    # Folded bipod legs under the forend.
    for side_index in range(2):
        var side: float = -1.0 if side_index == 0 else 1.0
        MeshFactory.cylinder(
            gun, Vector3(side * 0.085, -0.20, -0.46),
            0.014, 0.014, 0.34, COLOR_GUNMETAL,
            Vector3(-0.18, 0.0, side * 0.42), 0.0, 8
        )
        MeshFactory.box(
            gun, Vector3(side * 0.155, -0.355, -0.49),
            Vector3(0.07, 0.025, 0.09), COLOR_POLYMER
        )
