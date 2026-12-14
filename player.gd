class_name Player
extends CharacterBody3D

## DEAD MILE player controller: camera-relative movement, manual third-person
## camera with collision, dodge i-frames, four hitscan weapons, controller
## support and the contract health/pickup API. The body itself never yaws;
## the PlayerModel child faces movement or the camera, and camera_yaw /
## camera_pitch drive movement, aiming and the HUD compass. Yaw 0 faces -Z,
## positive pitch looks up, and turning right decreases yaw.

signal died
signal damaged(amount: float, from_pos: Vector3)

const WALK_SPEED: float = 5.2
const SPRINT_SPEED: float = 8.4
const AIM_SPEED: float = 2.7
const DODGE_DURATION: float = 0.28
const DODGE_COOLDOWN: float = 0.9
const DODGE_SPEED: float = 13.5
const GRAVITY: float = 22.0
const PITCH_MIN: float = -1.05
const PITCH_MAX: float = 1.15

var health: float = 100.0
var max_health: float = 100.0
var alive: bool = true
var input_enabled: bool = true
var camera_yaw: float = 0.0
var camera_pitch: float = -0.06
var aim_amount: float = 0.0
var current_weapon: int = 0
var weapons: Array = []
var is_reloading: bool = false
var reload_progress: float = 0.0
var spread_pixels: float = 12.0
# Remaining fraction, matching the HUD: 1 just dodged, 0 ready.
var dodge_cooldown_ratio: float = 0.0
var speed_current: float = 0.0
var fire_lockout: float = 0.0

var _model: PlayerModel = null
var _camera: Camera3D = null
var _flash_root: Node3D = null
var _flash_light: OmniLight3D = null
var _flash_quad: MeshInstance3D = null
var _flash_timer: float = 0.0

var _model_yaw: float = 0.0
var _move_input: Vector2 = Vector2.ZERO
var _desired_direction: Vector3 = Vector3.ZERO
var _sprinting: bool = false
var _aim_held: bool = false
var _dodge_direction: Vector3 = Vector3(0.0, 0.0, 1.0)

var _fire_cooldown: float = 0.0
var _switch_lockout: float = 0.0
var _dodge_time: float = 0.0
var _dodge_cooldown: float = 0.0
var _invulnerable_time: float = 0.0
var _recently_fired_time: float = 0.0
var _hurt_sound_cooldown: float = 0.0
var _spread_bloom: float = 0.0
var _shake: float = 0.0
var _death_amount: float = 0.0
var _died_emitted: bool = false
var _footstep_distance: float = 0.0
var _time: float = 0.0

var _reload_elapsed: float = 0.0
var _reload_total: float = 1.0
var _reload_token: int = 0
var _reload_stage: int = 0
var _trigger_was_held: bool = false
var _joy_previous: Dictionary = {}
var _starting_reserve: Array = []

var _camera_position: Vector3 = Vector3.ZERO
var _camera_initialized: bool = false
var _camera_fov_current: float = 75.0
var _pending_recoil_recovery: float = 0.0


func _ready() -> void:
    GameState.ensure_input_actions()
    if not is_in_group("player"):
        add_to_group("player")
    collision_layer = 4
    collision_mask = 1 | 2
    floor_snap_length = 0.35
    floor_max_angle = deg_to_rad(50.0)
    safe_margin = 0.04
    up_direction = Vector3.UP

    health = max_health
    _setup_collision_shape()
    _setup_weapons()
    _setup_model()
    _setup_camera()
    _setup_muzzle_flash()
    if _model != null:
        _model.set_weapon(current_weapon)
        _model.update_pose(0.0, 0.0, 0.0, false, 0.0, 0.0, 0.0)
    _update_camera(0.0, true)
    _update_spread_pixels()
    if input_enabled and alive:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion:
        if not input_enabled or not alive:
            return
        if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
            return
        var motion: InputEventMouseMotion = event as InputEventMouseMotion
        var sensitivity: float = clampf(
            float(GameState.get_setting("sensitivity", 1.0)), 0.1, 3.0
        )
        var invert_y: bool = bool(GameState.get_setting("invert_y", false))
        camera_yaw = wrapf(
            camera_yaw - motion.relative.x * 0.0022 * sensitivity,
            -PI,
            PI
        )
        var pitch_delta: float = -motion.relative.y * 0.0022 * sensitivity
        if invert_y:
            pitch_delta = -pitch_delta
        camera_pitch = clampf(camera_pitch + pitch_delta, PITCH_MIN, PITCH_MAX)
    elif event is InputEventMouseButton:
        var button: InputEventMouseButton = event as InputEventMouseButton
        if (
            button.pressed
            and button.button_index == MOUSE_BUTTON_LEFT
            and input_enabled
            and alive
            and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
        ):
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
            fire_lockout = maxf(fire_lockout, 0.18)
            get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
    var dodge_pressed: bool = _action_just_pressed("dodge")
    dodge_pressed = _joy_just_pressed(JOY_BUTTON_A) or dodge_pressed
    if delta <= 0.0:
        return
    var dt: float = minf(delta, 0.1)

    _dodge_cooldown = maxf(_dodge_cooldown - dt, 0.0)
    _invulnerable_time = maxf(_invulnerable_time - dt, 0.0)
    _recently_fired_time = maxf(_recently_fired_time - dt, 0.0)
    _hurt_sound_cooldown = maxf(_hurt_sound_cooldown - dt, 0.0)
    dodge_cooldown_ratio = clampf(_dodge_cooldown / DODGE_COOLDOWN, 0.0, 1.0)

    if not alive:
        _sprinting = false
        _desired_direction = Vector3.ZERO
        velocity.x = move_toward(velocity.x, 0.0, 18.0 * dt)
        velocity.z = move_toward(velocity.z, 0.0, 18.0 * dt)
        _apply_gravity(dt)
        move_and_slide()
        speed_current = Vector2(velocity.x, velocity.z).length()
        return

    _aim_held = input_enabled and _aim_is_held()
    _move_input = _read_move_input() if input_enabled else Vector2.ZERO
    _update_desired_direction()

    if input_enabled and dodge_pressed:
        _try_dodge()

    _update_movement(dt)
    _apply_gravity(dt)
    move_and_slide()
    if is_on_floor() and velocity.y < -2.0:
        velocity.y = -2.0
    speed_current = Vector2(velocity.x, velocity.z).length()
    _update_footsteps(dt)
    _update_model_facing(dt)


func _process(delta: float) -> void:
    var dt: float = clampf(delta, 0.0, 0.1)
    _time += dt

    # Consume controller edges even while paused/disabled so a held button
    # cannot fire an action on the first frame after resuming.
    var prev_pressed: bool = _joy_just_pressed(JOY_BUTTON_LEFT_SHOULDER)
    var next_pressed: bool = _joy_just_pressed(JOY_BUTTON_RIGHT_SHOULDER)
    var reload_pressed: bool = _joy_just_pressed(JOY_BUTTON_X)

    if dt > 0.0:
        _fire_cooldown = maxf(_fire_cooldown - dt, 0.0)
        _switch_lockout = maxf(_switch_lockout - dt, 0.0)
        fire_lockout = maxf(fire_lockout - dt, 0.0)
        _spread_bloom = maxf(_spread_bloom - dt * 2.2, 0.0)
        _shake *= exp(-dt * 6.5)
        if _shake < 0.001:
            _shake = 0.0
        if _pending_recoil_recovery > 0.0:
            var recover: float = minf(_pending_recoil_recovery, dt * deg_to_rad(18.0))
            _pending_recoil_recovery -= recover
            camera_pitch = clampf(camera_pitch - recover, PITCH_MIN, PITCH_MAX)

    _aim_held = input_enabled and alive and _aim_is_held()
    var aim_target: float = 0.0
    if _aim_held and _dodge_time <= 0.0:
        aim_target = 1.0
    var aim_rate: float = 5.5 if current_weapon == 3 else 7.5
    aim_amount = move_toward(aim_amount, aim_target, dt * aim_rate)

    if input_enabled and alive:
        _update_camera_stick(dt)
        _handle_weapon_input(prev_pressed, next_pressed, reload_pressed)
    else:
        _trigger_was_held = _shoot_is_held()

    if alive:
        _update_reload(dt)
    elif _death_amount < 1.0:
        _death_amount = minf(_death_amount + dt * 1.9, 1.0)

    dodge_cooldown_ratio = clampf(_dodge_cooldown / DODGE_COOLDOWN, 0.0, 1.0)
    if _model != null and is_instance_valid(_model):
        _model.update_pose(
            dt,
            speed_current,
            aim_amount,
            _sprinting,
            _dodge_amount(),
            _death_amount,
            reload_progress if is_reloading else 0.0
        )
    _update_camera(dt, false)
    _update_muzzle_flash(dt)
    _update_spread_pixels()


# ------------------------------------------------------------------ public API

func take_damage(
    amount: float,
    from_pos: Vector3 = Vector3.ZERO,
    knockback: Vector3 = Vector3.ZERO
) -> void:
    if not alive or amount <= 0.0 or _invulnerable_time > 0.0:
        return
    health = maxf(health - amount, 0.0)
    damaged.emit(amount, from_pos)
    add_camera_shake(clampf(0.10 + amount * 0.012, 0.10, 0.45))
    if _hurt_sound_cooldown <= 0.0:
        _hurt_sound_cooldown = 0.18
        AudioManager.play("player_hurt", -2.0, randf_range(0.94, 1.04))
    velocity.x += knockback.x
    velocity.z += knockback.z
    if knockback.y > 0.0:
        velocity.y = maxf(velocity.y, knockback.y)
    if health <= 0.0:
        _die()


func heal(amount: float) -> bool:
    if not alive or amount <= 0.0 or health >= max_health:
        return false
    health = minf(health + amount, max_health)
    return true


func add_ammo_all(fraction: float) -> bool:
    if not alive or weapons.is_empty():
        return false
    var frac: float = clampf(fraction, 0.0, 1.0)
    var changed: bool = false
    for i in range(weapons.size()):
        var entry: Dictionary = weapons[i] as Dictionary
        if entry.is_empty():
            continue
        var starting: int = 0
        if i < _starting_reserve.size():
            starting = int(_starting_reserve[i])
        if starting <= 0:
            continue
        var reserve: int = int(entry.get("reserve", 0))
        var cap: int = starting * 2
        var grant: int = mini(cap - reserve, int(round(float(starting) * frac)))
        if grant > 0:
            entry["reserve"] = reserve + grant
            changed = true
    return changed


func can_use_pickup(kind: String) -> bool:
    if not alive:
        return false
    if kind == "health":
        return health < max_health - 0.5
    if kind == "ammo":
        for i in range(weapons.size()):
            var entry: Dictionary = weapons[i] as Dictionary
            if entry.is_empty() or i >= _starting_reserve.size():
                continue
            var cap: int = int(_starting_reserve[i]) * 2
            if int(entry.get("reserve", 0)) < cap:
                return true
        return false
    return false


func apply_pickup(kind: String) -> bool:
    if kind == "health":
        if heal(40.0):
            AudioManager.play("pickup", -2.0, 1.0)
            return true
        return false
    if kind == "ammo":
        if add_ammo_all(0.4):
            AudioManager.play("supply", -2.0, 1.0)
            return true
        return false
    return false


func get_camera_forward() -> Vector3:
    var basis: Basis = Basis.from_euler(Vector3(camera_pitch, camera_yaw, 0.0))
    return (-basis.z).normalized()


func get_muzzle_position() -> Vector3:
    if _model != null and is_instance_valid(_model):
        return _model.get_muzzle_position()
    return global_position + Vector3(0.2, 1.42, -0.7)


func is_scoped() -> bool:
    return alive and current_weapon == 3 and aim_amount > 0.72


func set_input_enabled(v: bool) -> void:
    if v and alive:
        input_enabled = true
        fire_lockout = maxf(fire_lockout, 0.25)
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    else:
        input_enabled = false
        _sprinting = false
        _aim_held = false
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_fire_lockout(seconds: float) -> void:
    fire_lockout = maxf(fire_lockout, maxf(seconds, 0.0))


func add_camera_shake(amount: float) -> void:
    _shake = clampf(_shake + maxf(amount, 0.0), 0.0, 1.2)


# -------------------------------------------------------------------- movement

func _read_move_input() -> Vector2:
    var keyboard: Vector2 = Vector2.ZERO
    if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
        keyboard.x += 1.0
    if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
        keyboard.x -= 1.0
    if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
        keyboard.y += 1.0
    if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
        keyboard.y -= 1.0

    var stick: Vector2 = Vector2(
        _apply_deadzone(_joy_axis(JOY_AXIS_LEFT_X)),
        _apply_deadzone(_joy_axis(JOY_AXIS_LEFT_Y))
    )
    var combined: Vector2 = keyboard + stick
    if combined.length() > 1.0:
        combined = combined.normalized()
    return combined


func _apply_deadzone(value: float) -> float:
    var deadzone: float = 0.18
    if absf(value) <= deadzone:
        return 0.0
    return signf(value) * (absf(value) - deadzone) / (1.0 - deadzone)


func _camera_forward_flat() -> Vector3:
    return Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw))


func _camera_right_flat() -> Vector3:
    return Vector3(cos(camera_yaw), 0.0, -sin(camera_yaw))


func _update_desired_direction() -> void:
    var desired: Vector3 = (
        _camera_right_flat() * _move_input.x
        + _camera_forward_flat() * (-_move_input.y)
    )
    desired.y = 0.0
    if desired.length() > 0.001:
        _desired_direction = desired.normalized()
    else:
        _desired_direction = Vector3.ZERO


func _sprint_is_held() -> bool:
    if _action_pressed("sprint"):
        return true
    if Input.is_physical_key_pressed(KEY_SHIFT):
        return true
    return _joy_button(JOY_BUTTON_LEFT_STICK)


func _update_movement(dt: float) -> void:
    if _dodge_time > 0.0:
        _dodge_time = maxf(_dodge_time - dt, 0.0)
        var progress: float = 1.0 - _dodge_time / DODGE_DURATION
        var dodge_speed: float = lerpf(DODGE_SPEED, 9.5, clampf(progress, 0.0, 1.0))
        velocity.x = _dodge_direction.x * dodge_speed
        velocity.z = _dodge_direction.z * dodge_speed
        _sprinting = false
        return

    var input_magnitude: float = clampf(_move_input.length(), 0.0, 1.0)
    var aiming: bool = _aim_held or aim_amount > 0.35
    _sprinting = (
        input_enabled
        and _sprint_is_held()
        and _move_input.y < -0.15
        and not aiming
        and _recently_fired_time <= 0.0
    )

    var speed: float = WALK_SPEED
    if aiming:
        speed = AIM_SPEED
    elif _sprinting:
        speed = SPRINT_SPEED
    if _move_input.y > 0.0:
        speed *= lerpf(1.0, 0.68, clampf(_move_input.y, 0.0, 1.0))
    elif absf(_move_input.x) > 0.1 and absf(_move_input.y) < 0.1:
        speed *= 0.92

    var target: Vector3 = _desired_direction * speed * input_magnitude
    var accel: float = 34.0 if is_on_floor() else 10.0
    if input_magnitude < 0.05:
        accel = 38.0 if is_on_floor() else 6.0
    velocity.x = move_toward(velocity.x, target.x, accel * dt)
    velocity.z = move_toward(velocity.z, target.z, accel * dt)


func _apply_gravity(dt: float) -> void:
    if is_on_floor():
        if velocity.y < 0.0:
            velocity.y = -2.0
    else:
        velocity.y = maxf(velocity.y - GRAVITY * dt, -28.0)


func _try_dodge() -> void:
    if _dodge_cooldown > 0.0 or _dodge_time > 0.0 or not alive:
        return
    if _desired_direction.length() > 0.1 and _move_input.length() > 0.12:
        _dodge_direction = _desired_direction
    else:
        _dodge_direction = -_camera_forward_flat()
    _dodge_time = DODGE_DURATION
    _dodge_cooldown = DODGE_COOLDOWN
    dodge_cooldown_ratio = 1.0
    _invulnerable_time = maxf(_invulnerable_time, DODGE_DURATION + 0.06)
    aim_amount = minf(aim_amount, 0.25)
    _footstep_distance = 0.0
    add_camera_shake(0.06)
    AudioManager.play("dodge", -4.0, randf_range(0.96, 1.05))


func _dodge_amount() -> float:
    if _dodge_time <= 0.0:
        return 0.0
    var progress: float = 1.0 - _dodge_time / DODGE_DURATION
    return sin(clampf(progress, 0.0, 1.0) * PI)


func _update_footsteps(dt: float) -> void:
    if not is_on_floor() or speed_current < 0.6 or _dodge_time > 0.0:
        return
    _footstep_distance += speed_current * dt
    var stride: float = 2.15 + clampf(speed_current / SPRINT_SPEED, 0.0, 1.0) * 0.75
    if _footstep_distance >= stride:
        _footstep_distance = fmod(_footstep_distance, stride)
        var volume: float = -6.0
        if _sprinting:
            volume = -2.0
        elif aim_amount > 0.35:
            volume = -10.0
        AudioManager.play("footstep", volume, randf_range(0.90, 1.10))


func _update_model_facing(dt: float) -> void:
    if _model == null or not is_instance_valid(_model):
        return
    var target_yaw: float = _model_yaw
    var turn_rate: float = 10.0
    if _dodge_time > 0.0:
        target_yaw = atan2(-_dodge_direction.x, -_dodge_direction.z)
        turn_rate = 18.0
    elif aim_amount > 0.22 or _aim_held or _recently_fired_time > 0.0 or is_reloading:
        target_yaw = camera_yaw
        turn_rate = 16.0
    elif _desired_direction.length() > 0.1:
        target_yaw = atan2(-_desired_direction.x, -_desired_direction.z)
        turn_rate = 10.0
    var blend: float = 1.0 - exp(-turn_rate * dt)
    _model_yaw = lerp_angle(_model_yaw, target_yaw, blend)
    _model.rotation.y = _model_yaw


# ---------------------------------------------------------------------- camera

func _update_camera_stick(dt: float) -> void:
    if dt <= 0.0:
        return
    var axis_x: float = _apply_deadzone(_joy_axis(JOY_AXIS_RIGHT_X))
    var axis_y: float = _apply_deadzone(_joy_axis(JOY_AXIS_RIGHT_Y))
    if axis_x == 0.0 and axis_y == 0.0:
        return
    var sensitivity: float = clampf(
        float(GameState.get_setting("sensitivity", 1.0)), 0.1, 3.0
    )
    var invert_y: bool = bool(GameState.get_setting("invert_y", false))
    camera_yaw = wrapf(camera_yaw - axis_x * dt * 2.6 * sensitivity, -PI, PI)
    var pitch_delta: float = -axis_y * dt * 2.0 * sensitivity
    if invert_y:
        pitch_delta = -pitch_delta
    camera_pitch = clampf(camera_pitch + pitch_delta, PITCH_MIN, PITCH_MAX)


func _update_camera(dt: float, snap: bool) -> void:
    if _camera == null or not is_instance_valid(_camera):
        return
    var basis: Basis = Basis.from_euler(Vector3(camera_pitch, camera_yaw, 0.0))
    var right: Vector3 = _camera_right_flat()
    var shoulder: float = lerpf(0.58, 0.40, aim_amount)
    if is_scoped():
        shoulder = 0.34
    var pivot: Vector3 = global_position + Vector3(0.0, 1.58, 0.0) + right * shoulder
    var distance: float = lerpf(4.25, 2.15, aim_amount)
    if _sprinting:
        distance += 0.25
    if is_scoped():
        distance = 1.85
    distance += _death_amount * 1.2
    var desired: Vector3 = pivot + basis.z * distance

    # Camera collision against world/props only (layer 1).
    if is_inside_tree():
        var hit: Dictionary = _raycast(pivot, desired, 1)
        if not hit.is_empty():
            var hit_pos: Vector3 = hit.get("position", desired)
            var allowed: float = maxf(pivot.distance_to(hit_pos) - 0.18, 0.35)
            desired = pivot + basis.z * allowed

    if snap or not _camera_initialized or _camera_position.distance_to(desired) > 8.0:
        _camera_position = desired
        _camera_initialized = true
    elif dt > 0.0:
        # Feed player motion forward so smoothing lags the offset, not travel.
        _camera_position += Vector3(velocity.x, velocity.y, velocity.z) * dt
        var blend: float = 1.0 - exp(-18.0 * dt)
        if desired.distance_to(pivot) < _camera_position.distance_to(pivot):
            blend = maxf(blend, 0.65)
        _camera_position = _camera_position.lerp(desired, blend)

    var shake_offset: Vector3 = Vector3.ZERO
    var shaken_basis: Basis = basis
    if _shake > 0.001:
        shake_offset = (
            basis.x * sin(_time * 71.0) * _shake * 0.07
            + basis.y * cos(_time * 83.0) * _shake * 0.07
        )
        shaken_basis = basis * Basis.from_euler(Vector3(
            sin(_time * 67.0) * _shake * 0.012,
            cos(_time * 59.0) * _shake * 0.012,
            0.0
        ))
    _camera.global_transform = Transform3D(
        shaken_basis, _camera_position + shake_offset
    )

    var base_fov: float = clampf(float(GameState.get_setting("fov", 75.0)), 55.0, 100.0)
    var weapon: Dictionary = _current_weapon_data()
    var zoom_fov: float = float(weapon.get("zoom_fov", 55.0))
    var target_fov: float = lerpf(base_fov, zoom_fov, aim_amount)
    if _sprinting:
        target_fov += 4.0 * (1.0 - aim_amount)
    target_fov += _dodge_amount() * 2.5
    target_fov -= _death_amount * 5.0
    target_fov = clampf(target_fov, 20.0, 110.0)
    if snap:
        _camera_fov_current = target_fov
    elif dt > 0.0:
        _camera_fov_current = lerpf(
            _camera_fov_current, target_fov, 1.0 - exp(-10.0 * dt)
        )
    _camera.fov = _camera_fov_current


# --------------------------------------------------------------------- weapons

func _setup_weapons() -> void:
    if not weapons.is_empty():
        return
    weapons = [
        {
            "name": "AR-7 Jackal Rifle",
            "damage": 22.0,
            "fire_interval": 0.115,
            "mag_size": 30,
            "mag": 30,
            "reserve": 180,
            "reload_time": 1.6,
            "spread_hip": 2.4,
            "spread_aim": 0.45,
            "pellets": 1,
            "range": 90.0,
            "auto": true,
            "recoil": 0.55,
            "zoom_fov": 55.0,
            "sound": "shoot_ar",
        },
        {
            "name": "SMG-9 Hornet",
            "damage": 14.0,
            "fire_interval": 0.065,
            "mag_size": 36,
            "mag": 36,
            "reserve": 252,
            "reload_time": 1.35,
            "spread_hip": 3.4,
            "spread_aim": 0.80,
            "pellets": 1,
            "range": 65.0,
            "auto": true,
            "recoil": 0.32,
            "zoom_fov": 58.0,
            "sound": "shoot_smg",
        },
        {
            "name": "SG-12 Mule Shotgun",
            "damage": 11.0,
            "fire_interval": 0.85,
            "mag_size": 6,
            "mag": 6,
            "reserve": 42,
            "reload_time": 2.4,
            "spread_hip": 4.5,
            "spread_aim": 2.2,
            "pellets": 8,
            "range": 38.0,
            "auto": false,
            "recoil": 1.6,
            "zoom_fov": 60.0,
            "sound": "shoot_shotgun",
        },
        {
            "name": "SR-50 Long Eye Sniper",
            "damage": 180.0,
            "fire_interval": 1.45,
            "mag_size": 5,
            "mag": 5,
            "reserve": 30,
            "reload_time": 2.6,
            "spread_hip": 5.0,
            "spread_aim": 0.03,
            "pellets": 1,
            "range": 180.0,
            "auto": false,
            "recoil": 2.2,
            "zoom_fov": 28.0,
            "sound": "shoot_sniper",
        },
    ]
    _starting_reserve.clear()
    for entry in weapons:
        var weapon: Dictionary = entry as Dictionary
        _starting_reserve.append(int(weapon.get("reserve", 0)))


func _current_weapon_data() -> Dictionary:
    if weapons.is_empty():
        return {}
    var index: int = clampi(current_weapon, 0, weapons.size() - 1)
    return weapons[index] as Dictionary


func _handle_weapon_input(
    prev_pressed: bool,
    next_pressed: bool,
    reload_pressed: bool
) -> void:
    for i in range(4):
        if _action_just_pressed("weapon_%d" % (i + 1)):
            _switch_weapon(i)
            break
    var next_edge: bool = next_pressed or _action_just_pressed("next_weapon")
    var prev_edge: bool = prev_pressed or _action_just_pressed("prev_weapon")
    if next_edge and not prev_edge:
        _switch_weapon((current_weapon + 1) % 4)
    elif prev_edge and not next_edge:
        _switch_weapon((current_weapon + 3) % 4)

    if reload_pressed or _action_just_pressed("reload"):
        _start_reload(false)

    var held: bool = _shoot_is_held()
    var just_pressed: bool = held and not _trigger_was_held
    _trigger_was_held = held
    if fire_lockout > 0.0 or _switch_lockout > 0.0:
        return
    var weapon: Dictionary = _current_weapon_data()
    if weapon.is_empty():
        return
    if held and (bool(weapon.get("auto", false)) or just_pressed):
        _try_fire(just_pressed)


func _switch_weapon(index: int) -> void:
    if not alive or index == current_weapon or index < 0 or index >= weapons.size():
        return
    _cancel_reload()
    current_weapon = index
    _switch_lockout = 0.28
    _fire_cooldown = maxf(_fire_cooldown, 0.12)
    _spread_bloom *= 0.4
    _recently_fired_time = maxf(_recently_fired_time, 0.35)
    if _model != null and is_instance_valid(_model):
        _model.set_weapon(current_weapon)
    AudioManager.play("weapon_switch", -3.0, randf_range(0.97, 1.03))
    _update_spread_pixels()


func _start_reload(auto_prompt: bool) -> bool:
    if not alive or is_reloading or _switch_lockout > 0.0:
        return false
    var weapon: Dictionary = _current_weapon_data()
    if weapon.is_empty():
        return false
    var mag: int = int(weapon.get("mag", 0))
    var mag_size: int = int(weapon.get("mag_size", 0))
    var reserve: int = int(weapon.get("reserve", 0))
    if mag >= mag_size:
        return false
    if reserve <= 0:
        if not auto_prompt:
            AudioManager.play("empty_click", -3.0, 1.0)
        return false
    is_reloading = true
    _reload_elapsed = 0.0
    _reload_total = maxf(float(weapon.get("reload_time", 1.5)), 0.1)
    reload_progress = 0.0
    _reload_token += 1
    _reload_stage = 0
    _recently_fired_time = maxf(_recently_fired_time, 0.4)
    AudioManager.play("reload_start", -3.0, 1.0)
    return true


func _update_reload(dt: float) -> void:
    if not is_reloading or dt <= 0.0:
        return
    var token: int = _reload_token
    _reload_elapsed += dt
    reload_progress = clampf(_reload_elapsed / _reload_total, 0.0, 1.0)
    if _reload_stage < 1 and reload_progress >= 0.38:
        _reload_stage = 1
        AudioManager.play("reload_mag", -3.0, 1.0)
    if _reload_stage < 2 and reload_progress >= 0.82:
        _reload_stage = 2
        AudioManager.play("reload_end", -3.0, 1.0)
    if _reload_elapsed < _reload_total or token != _reload_token:
        return
    var weapon: Dictionary = _current_weapon_data()
    if not weapon.is_empty():
        var mag: int = int(weapon.get("mag", 0))
        var mag_size: int = int(weapon.get("mag_size", 0))
        var reserve: int = int(weapon.get("reserve", 0))
        var transfer: int = mini(mag_size - mag, reserve)
        if transfer > 0:
            weapon["mag"] = mag + transfer
            weapon["reserve"] = reserve - transfer
    is_reloading = false
    reload_progress = 0.0
    _reload_elapsed = 0.0
    _reload_stage = 0


func _cancel_reload() -> void:
    _reload_token += 1
    is_reloading = false
    reload_progress = 0.0
    _reload_elapsed = 0.0
    _reload_stage = 0


func _try_fire(just_pressed: bool) -> void:
    if is_reloading or _fire_cooldown > 0.0 or not alive:
        return
    var weapon: Dictionary = _current_weapon_data()
    if weapon.is_empty():
        return
    var mag: int = int(weapon.get("mag", 0))
    if mag <= 0:
        _fire_cooldown = 0.32
        AudioManager.play("dry_fire", -3.0, 1.0)
        if int(weapon.get("reserve", 0)) > 0:
            _start_reload(true)
        elif just_pressed:
            AudioManager.play("empty_click", -5.0, 1.0)
        return
    _fire_weapon(weapon)


func _fire_weapon(weapon: Dictionary) -> void:
    var mag: int = int(weapon.get("mag", 0))
    weapon["mag"] = maxi(mag - 1, 0)
    _fire_cooldown = maxf(float(weapon.get("fire_interval", 0.15)), 0.01)
    _recently_fired_time = 0.85

    var recoil: float = float(weapon.get("recoil", 0.5))
    var spread_degrees: float = _current_spread_degrees(weapon)
    _spread_bloom = minf(_spread_bloom + recoil * 0.22, 2.2)
    if _model != null and is_instance_valid(_model):
        _model.add_recoil(clampf(recoil * 0.45, 0.0, 1.0))
    var kick: float = deg_to_rad(recoil * 2.4)
    camera_pitch = clampf(camera_pitch + kick, PITCH_MIN, PITCH_MAX)
    _pending_recoil_recovery += kick * 0.55
    camera_yaw = wrapf(
        camera_yaw + randf_range(-1.0, 1.0) * kick * 0.18, -PI, PI
    )
    add_camera_shake(recoil * 0.05)
    AudioManager.play(
        str(weapon.get("sound", "shoot_ar")),
        1.0 if current_weapon >= 2 else 0.0,
        randf_range(0.97, 1.03)
    )
    _trigger_muzzle_flash()

    var origin: Vector3 = global_position + Vector3(0.0, 1.58, 0.0)
    var basis: Basis = Basis.from_euler(Vector3(camera_pitch, camera_yaw, 0.0))
    if _camera != null and is_instance_valid(_camera):
        origin = _camera.global_position
        basis = _camera.global_transform.basis.orthonormalized()
    var forward: Vector3 = (-basis.z).normalized()
    var right: Vector3 = basis.x.normalized()
    var up: Vector3 = basis.y.normalized()
    var muzzle_pos: Vector3 = get_muzzle_position()
    var world: Node = _get_world()
    var pellets: int = maxi(int(weapon.get("pellets", 1)), 1)
    var any_enemy_hit: bool = false
    var any_crit: bool = false
    var have_impact: bool = false
    var impact_pos: Vector3 = Vector3.ZERO
    var impact_normal: Vector3 = Vector3.UP
    var impact_kind: String = "dust"

    for pellet_index in range(pellets):
        var direction: Vector3 = _spread_direction(
            forward, right, up, spread_degrees
        )
        var result: Dictionary = _shoot_pellet(
            weapon, origin, direction, muzzle_pos, world, false
        )
        if bool(result.get("enemy_hit", false)):
            any_enemy_hit = true
        if bool(result.get("crit", false)):
            any_crit = true
        if bool(result.get("hit", false)):
            # Prefer blood impacts; otherwise keep first dust/spark.
            var kind: String = str(result.get("impact_kind", "dust"))
            if not have_impact or kind == "blood":
                have_impact = true
                impact_pos = result.get("hit_pos", impact_pos)
                impact_normal = result.get("hit_normal", impact_normal)
                impact_kind = kind

    if have_impact and world != null and world.has_method("spawn_impact"):
        world.call("spawn_impact", impact_pos, impact_normal, impact_kind)
    if any_enemy_hit:
        AudioManager.play("enemy_hit", -11.0, randf_range(0.95, 1.05))
        if world != null and world.has_method("notify_hit"):
            world.call("notify_hit", any_crit)
    _update_spread_pixels()


func _spread_direction(
    forward: Vector3,
    right: Vector3,
    up: Vector3,
    spread_degrees: float
) -> Vector3:
    var spread_rad: float = deg_to_rad(maxf(spread_degrees, 0.0))
    if spread_rad <= 0.0001:
        return forward
    var angle: float = randf() * TAU
    var radius: float = sqrt(randf()) * spread_rad
    var offset: Vector3 = right * cos(angle) + up * sin(angle)
    return (forward * cos(radius) + offset * sin(radius)).normalized()


func _shoot_pellet(
    weapon: Dictionary,
    origin: Vector3,
    direction: Vector3,
    muzzle_pos: Vector3,
    world: Node,
    emit_impact: bool = true
) -> Dictionary:
    var weapon_range: float = maxf(float(weapon.get("range", 80.0)), 1.0)
    var end_pos: Vector3 = origin + direction * weapon_range
    var hit_pos: Vector3 = end_pos
    var hit_normal: Vector3 = -direction
    var collider: Object = null

    var hit: Dictionary = _raycast(origin, end_pos, 1 | 2)
    if not hit.is_empty():
        hit_pos = hit.get("position", end_pos)
        hit_normal = hit.get("normal", -direction)
        collider = hit.get("collider", null) as Object

    if world != null and world.has_method("spawn_tracer"):
        world.call("spawn_tracer", muzzle_pos, hit_pos)
    if collider == null:
        return {"enemy_hit": false, "crit": false, "hit": false}

    var collider_node: Node = collider as Node
    var is_enemy: bool = (
        collider_node != null and collider_node.is_in_group("enemies")
    )
    var is_crit: bool = false
    var enemy_hit: bool = false
    var impact_kind: String = "dust"

    if is_enemy:
        impact_kind = "blood"
        var alive_value = collider.get("alive")
        var enemy_alive: bool = alive_value == null or bool(alive_value)
        if enemy_alive:
            enemy_hit = true
            var enemy_height: float = 1.75
            var height_value = collider.get("height")
            if height_value != null:
                enemy_height = maxf(float(height_value), 0.1)
            var enemy_pos: Vector3 = global_position
            if collider_node is Node3D:
                enemy_pos = (collider_node as Node3D).global_position
            is_crit = hit_pos.y >= enemy_pos.y + enemy_height * 0.78
    elif (
        collider_node != null
        and collider_node.is_in_group("explosive_barrels")
    ) or collider.has_method("take_damage"):
        # The only non-enemy damageable in the contract is a barrel.
        impact_kind = "spark"

    if collider.has_method("take_damage") and is_instance_valid(collider):
        var damage: float = float(weapon.get("damage", 10.0))
        if current_weapon == 2:
            var hit_distance: float = global_position.distance_to(hit_pos)
            var falloff: float = 1.0
            if hit_distance > 8.0:
                falloff = lerpf(
                    1.0,
                    0.35,
                    clampf((hit_distance - 8.0) / maxf(weapon_range - 8.0, 1.0), 0.0, 1.0)
                )
            damage *= falloff
        if is_crit:
            damage *= 2.0
        if not is_enemy or enemy_hit:
            # play_hit_sound left to caller for consolidated mix; enemies accept optional flag.
            if is_enemy and collider.has_method("take_damage"):
                collider.call("take_damage", damage, hit_pos, is_crit, direction, false)
            else:
                collider.call("take_damage", damage, hit_pos, is_crit, direction)

    if emit_impact and world != null and world.has_method("spawn_impact"):
        world.call("spawn_impact", hit_pos, hit_normal, impact_kind)
    return {
        "enemy_hit": enemy_hit,
        "crit": is_crit and enemy_hit,
        "hit": true,
        "hit_pos": hit_pos,
        "hit_normal": hit_normal,
        "impact_kind": impact_kind
    }


func _current_spread_degrees(weapon: Dictionary) -> float:
    var spread: float = lerpf(
        float(weapon.get("spread_hip", 2.5)),
        float(weapon.get("spread_aim", 0.5)),
        aim_amount
    )
    var speed_factor: float = clampf(speed_current / SPRINT_SPEED, 0.0, 1.0)
    spread += speed_factor * lerpf(1.15, 0.30, aim_amount)
    spread += _dodge_amount() * 1.8
    if not is_on_floor():
        spread += 0.8
    spread += _spread_bloom
    return clampf(spread, 0.02, 8.0)


func _update_spread_pixels() -> void:
    var weapon: Dictionary = _current_weapon_data()
    if weapon.is_empty() or not is_inside_tree():
        return
    var view_height: float = get_viewport().get_visible_rect().size.y
    if view_height < 10.0:
        return
    var fov: float = clampf(_camera_fov_current, 20.0, 110.0)
    var spread_rad: float = deg_to_rad(_current_spread_degrees(weapon))
    var pixels: float = tan(spread_rad) * view_height
    pixels /= 2.0 * tan(deg_to_rad(fov * 0.5))
    spread_pixels = clampf(pixels, 0.0, 90.0)


func _raycast(from_pos: Vector3, to_pos: Vector3, mask: int) -> Dictionary:
    if not is_inside_tree():
        return {}
    var exclude: Array[RID] = [get_rid()]
    var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
        from_pos, to_pos, mask, exclude
    )
    query.collide_with_areas = false
    query.collide_with_bodies = true
    return get_world_3d().direct_space_state.intersect_ray(query)


func _get_world() -> Node:
    if not is_inside_tree():
        return null
    var world: Node = get_tree().get_first_node_in_group("world")
    if world != null and is_instance_valid(world):
        return world
    return null


# ----------------------------------------------------------------------- death

func _die() -> void:
    if _died_emitted:
        return
    _died_emitted = true
    alive = false
    health = 0.0
    input_enabled = false
    _sprinting = false
    _aim_held = false
    _cancel_reload()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    AudioManager.play("player_die", 0.0, 1.0)
    died.emit()


# ------------------------------------------------------------------------ input

func _action_pressed(action: String) -> bool:
    return InputMap.has_action(action) and Input.is_action_pressed(action)


func _action_just_pressed(action: String) -> bool:
    return InputMap.has_action(action) and Input.is_action_just_pressed(action)


func _joy_button(button: JoyButton) -> bool:
    return Input.is_joy_button_pressed(0, button)


func _joy_just_pressed(button: JoyButton) -> bool:
    var current: bool = _joy_button(button)
    var key: int = int(button)
    var previous: bool = bool(_joy_previous.get(key, false))
    _joy_previous[key] = current
    return current and not previous


func _joy_axis(axis: JoyAxis) -> float:
    if Input.get_connected_joypads().is_empty():
        return 0.0
    return Input.get_joy_axis(0, axis)


func _shoot_is_held() -> bool:
    if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
        return true
    if _joy_axis(JOY_AXIS_TRIGGER_RIGHT) > 0.35:
        return true
    return _action_pressed("shoot")


func _aim_is_held() -> bool:
    if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        return true
    if _joy_axis(JOY_AXIS_TRIGGER_LEFT) > 0.35:
        return true
    return _action_pressed("aim")


# ------------------------------------------------------------------------ setup

func _setup_collision_shape() -> void:
    var shape_node: CollisionShape3D = null
    for child in get_children():
        if child is CollisionShape3D:
            shape_node = child as CollisionShape3D
            break
    if shape_node == null:
        shape_node = CollisionShape3D.new()
        shape_node.name = "CollisionShape3D"
        add_child(shape_node)

    var capsule: CapsuleShape3D = null
    if shape_node.shape != null:
        var duplicated: Shape3D = shape_node.shape.duplicate() as Shape3D
        capsule = duplicated as CapsuleShape3D
    if capsule == null:
        capsule = CapsuleShape3D.new()
    capsule.radius = 0.38
    capsule.height = 1.8
    shape_node.shape = capsule
    shape_node.position = Vector3(0.0, 0.9, 0.0)
    shape_node.rotation = Vector3.ZERO
    shape_node.disabled = false


func _setup_model() -> void:
    for child in get_children():
        if child is PlayerModel:
            _model = child as PlayerModel
            break
    if _model == null:
        _model = PlayerModel.new()
        _model.name = "PlayerModel"
        add_child(_model)
    _model.position = Vector3.ZERO
    _model.rotation = Vector3(0.0, _model_yaw, 0.0)
    _model.build()


func _setup_camera() -> void:
    for child in get_children():
        if child is Camera3D:
            _camera = child as Camera3D
            break
    if _camera == null:
        _camera = Camera3D.new()
        _camera.name = "Camera3D"
        add_child(_camera)
    _camera.current = true
    _camera.near = 0.08
    _camera.far = 650.0
    _camera_fov_current = clampf(float(GameState.get_setting("fov", 75.0)), 55.0, 100.0)
    _camera.fov = _camera_fov_current
    _camera.position = Vector3(0.58, 1.9, 4.25)


func _setup_muzzle_flash() -> void:
    _flash_root = Node3D.new()
    _flash_root.name = "MuzzleFlash"
    _flash_root.visible = false
    add_child(_flash_root)

    _flash_light = OmniLight3D.new()
    _flash_light.name = "FlashLight"
    _flash_light.light_color = Color(1.0, 0.62, 0.22)
    _flash_light.light_energy = 0.0
    _flash_light.omni_range = 5.5
    _flash_light.omni_attenuation = 1.2
    _flash_light.shadow_enabled = false
    _flash_root.add_child(_flash_light)

    var quad_mesh: QuadMesh = QuadMesh.new()
    quad_mesh.size = Vector2(0.46, 0.46)
    var material: StandardMaterial3D = StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    material.albedo_color = Color(1.0, 0.62, 0.18, 0.9)
    material.emission_enabled = true
    material.emission = Color(1.0, 0.55, 0.15, 1.0)
    material.emission_energy_multiplier = 2.5

    _flash_quad = MeshInstance3D.new()
    _flash_quad.name = "FlashQuad"
    _flash_quad.mesh = quad_mesh
    _flash_quad.set_surface_override_material(0, material)
    _flash_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _flash_root.add_child(_flash_quad)


func _trigger_muzzle_flash() -> void:
    if _flash_root == null or not is_instance_valid(_flash_root):
        return
    _flash_timer = 0.045
    _flash_root.visible = true
    _flash_root.global_position = get_muzzle_position()
    if _flash_light != null:
        _flash_light.light_energy = 2.4
    if _flash_quad != null:
        var flash_scale: float = randf_range(0.85, 1.25)
        _flash_quad.scale = Vector3(flash_scale, flash_scale, 1.0)


func _update_muzzle_flash(dt: float) -> void:
    if _flash_root == null or not is_instance_valid(_flash_root):
        return
    if _flash_timer <= 0.0:
        if _flash_root.visible:
            _flash_root.visible = false
        if _flash_light != null:
            _flash_light.light_energy = 0.0
        return
    _flash_timer = maxf(_flash_timer - dt, 0.0)
    _flash_root.global_position = get_muzzle_position()
    if _flash_light != null:
        _flash_light.light_energy = 2.4 * clampf(_flash_timer / 0.045, 0.0, 1.0)
    if _flash_timer <= 0.0:
        _flash_root.visible = false
