class_name HUD
extends CanvasLayer
## DEAD MILE HUD. Built entirely in code with UIFactory. Polls world/player
## defensively each frame; UI timers run on real time (Time.get_ticks_msec)
## so pause (time_scale 0) and death slow-motion do not freeze the interface.

var _world = null
var _player = null
var _built: bool = false

var _health_bar: ProgressBar = null
var _health_fill: StyleBoxFlat = null
var _health_value: Label = null
var _score_label: Label = null
var _compass_label: Label = null
var _combo_label: Label = null
var _combo_bar: ProgressBar = null
var _hq_label: Label = null
var _time_label: Label = null
var _distance_label: Label = null
var _kills_label: Label = null
var _weapon_label: Label = null
var _ammo_label: Label = null
var _slot_labels: Array = []
var _reload_label: Label = null
var _reload_bar: ProgressBar = null
var _dodge_label: Label = null
var _dodge_bar: ProgressBar = null

var _crosshair_lines: Array = []
var _crosshair_dot: ColorRect = null
var _hitmarker_lines: Array = []
var _damage_overlay: TextureRect = null
var _scope_overlay: Control = null
var _scope_h: ColorRect = null
var _scope_v: ColorRect = null
var _toast_label: Label = null
var _tutorial_label: Label = null

var _pause_overlay: ColorRect = null
var _pause_center: CenterContainer = null
var _game_over_overlay: ColorRect = null
var _settings_panel: SettingsPanel = null
var _final_score_label: Label = null
var _record_badge: Label = null
var _stat_value_labels: Dictionary = {}
var _personal_best_label: Label = null

var _pause_visible: bool = false
var _game_over_visible: bool = false
var _scoped: bool = false

var _last_tick_msec: int = 0
var _damage_flash: float = 0.0
var _damage_dir_mark: ColorRect = null
var _damage_dir_t: float = 0.0
var _damage_dir_angle: float = 0.0
var _hitmarker_until_msec: int = 0
var _hitmarker_crit: bool = false
var _toast_queue: Array = []
var _toast_active: Dictionary = {}
var _toast_start_msec: int = 0
var _tutorial_start_msec: int = 0

var _cache_score: int = -1
var _cache_health: int = -1
var _cache_health_band: int = -1
var _cache_combo: int = -1
var _cache_multiplier: int = -1
var _cache_hq_centi: int = -1
var _cache_compass_deg: int = -1
var _cache_time_sec: int = -1
var _cache_distance_m: int = -1
var _cache_kills: int = -1
var _cache_weapon: int = -1
var _cache_mag: int = -1
var _cache_reserve: int = -1
var _cache_slots_signature: String = ""
var _cache_reloading: bool = false
var _cache_dodge_ready: bool = false

var _slot_style_normal: StyleBoxFlat = null
var _slot_style_active: StyleBoxFlat = null

const COLOR_BONE := Color(0.92, 0.9, 0.82)
const COLOR_AMBER := Color(0.95, 0.72, 0.28)
const COLOR_DIM := Color(0.68, 0.66, 0.58)
const COLOR_RED := Color(0.92, 0.28, 0.2)


func _init() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    layer = 10


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _ensure_built()
    _tutorial_start_msec = Time.get_ticks_msec()
    _last_tick_msec = Time.get_ticks_msec()


func setup(p_world, p_player) -> void:
    _world = p_world
    _player = p_player
    _ensure_built()
    _tutorial_start_msec = Time.get_ticks_msec()
    _invalidate_caches()


func show_pause(v: bool) -> void:
    _ensure_built()
    _pause_visible = v
    _pause_overlay.visible = v
    if v:
        _pause_center.visible = true
    else:
        if _settings_panel != null and _settings_panel.visible:
            _settings_panel.close_panel()
        _pause_center.visible = true
    _refresh_crosshair_visibility()


func show_game_over(stats: Dictionary, result: Dictionary) -> void:
    _ensure_built()
    _game_over_visible = true
    _pause_visible = false
    _pause_overlay.visible = false
    if _settings_panel != null and _settings_panel.visible:
        _settings_panel.close_panel()
    _toast_label.visible = false
    _toast_queue.clear()
    _toast_active = {}
    _tutorial_label.visible = false

    var final_score: int = int(stats.get("score", 0))
    _final_score_label.text = _format_number(final_score)
    var is_new_best: bool = bool(result.get("new_best", false))
    _record_badge.visible = is_new_best
    if is_new_best:
        var previous: int = int(result.get("previous_best", 0))
        if previous > 0:
            _record_badge.text = "NEW RECORD!  (WAS %s)" % _format_number(previous)
        else:
            _record_badge.text = "NEW RECORD!"

    _set_stat_value("time", _format_time(float(stats.get("time", 0.0))))
    _set_stat_value("distance", _format_distance(float(stats.get("distance", 0.0))))
    _set_stat_value("kills", _format_number(int(stats.get("kills", 0))))
    _set_stat_value("best_combo", "%d" % int(stats.get("best_combo", 0)))

    var records: Dictionary = GameState.records
    var best_score: int = maxi(final_score, int(records.get("high_score", 0)))
    _personal_best_label.text = "PERSONAL BEST  %s   ·   BEST TIME  %s   ·   BEST DISTANCE  %s" % [
        _format_number(best_score),
        _format_time(float(records.get("longest_time", 0.0))),
        _format_distance(float(records.get("greatest_distance", 0.0))),
    ]
    _game_over_overlay.visible = true
    _refresh_crosshair_visibility()


func show_toast(text: String, duration: float = 3.0) -> void:
    if text == "":
        return
    _ensure_built()
    _toast_queue.append({"text": text, "duration": maxf(duration, 0.5)})


func flash_damage() -> void:
    _damage_flash = 1.0


func show_damage_indicator(from_pos: Vector3) -> void:
    _ensure_built()
    if _player == null or not is_instance_valid(_player):
        return
    var player_pos: Vector3 = (_player as Node3D).global_position
    var to_hit: Vector3 = from_pos - player_pos
    to_hit.y = 0.0
    if to_hit.length_squared() < 0.01:
        return
    to_hit = to_hit.normalized()
    var yaw: float = float(_player.get("camera_yaw"))
    var forward: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw))
    var right: Vector3 = Vector3(cos(yaw), 0.0, -sin(yaw))
    var screen_angle: float = atan2(to_hit.dot(right), to_hit.dot(forward))
    _damage_dir_angle = screen_angle
    _damage_dir_t = 0.85
    if _damage_dir_mark != null and is_instance_valid(_damage_dir_mark):
        _damage_dir_mark.visible = true


func show_hitmarker(is_crit: bool) -> void:
    _ensure_built()
    _hitmarker_crit = is_crit
    _hitmarker_until_msec = Time.get_ticks_msec() + 220


# ------------------------------------------------------------------ process

func _process(_delta: float) -> void:
    if not _built:
        return
    var now: int = Time.get_ticks_msec()
    var real_delta: float = 0.0
    if _last_tick_msec > 0:
        real_delta = clampf(float(now - _last_tick_msec) / 1000.0, 0.0, 0.1)
    _last_tick_msec = now

    _update_toast(now)
    _update_tutorial(now)
    _update_hitmarker(now)
    _update_damage_overlay(real_delta, now)
    _update_damage_direction(real_delta)
    _update_centred_elements()
    _update_world_values()
    _update_player_values()


func _update_world_values() -> void:
    if _world == null or not is_instance_valid(_world):
        return
    var current_score: int = int(_world.get("score"))
    if current_score != _cache_score:
        _cache_score = current_score
        _score_label.text = _format_number(current_score)

    var combo: int = int(_world.get("combo"))
    var multiplier: int = int(_world.get("combo_multiplier"))
    if combo != _cache_combo or multiplier != _cache_multiplier:
        _cache_combo = combo
        _cache_multiplier = multiplier
        if combo > 0:
            _combo_label.text = "COMBO  x%d   ·   %d" % [multiplier, combo]
            _combo_label.add_theme_color_override(
                "font_color", COLOR_AMBER if multiplier > 1 else COLOR_BONE
            )
        else:
            _combo_label.text = "COMBO  x1"
            _combo_label.add_theme_color_override("font_color", COLOR_DIM)
    var combo_window: float = maxf(float(_world.get("combo_window")), 0.01)
    if combo > 0:
        _combo_bar.value = clampf(float(_world.get("combo_timer")) / combo_window, 0.0, 1.0) * 100.0
    else:
        _combo_bar.value = 0.0

    var hq_centi: int = int(round(float(_world.get("hq_distance_km")) * 100.0))
    if hq_centi != _cache_hq_centi:
        _cache_hq_centi = hq_centi
        _hq_label.text = "HQ  %.2f KM NORTH — KEEP MOVING" % (float(hq_centi) / 100.0)

    var time_sec: int = int(float(_world.get("elapsed")))
    if time_sec != _cache_time_sec:
        _cache_time_sec = time_sec
        _time_label.text = _format_time(float(time_sec))
    var distance_m: int = int(float(_world.get("distance_travelled")))
    if distance_m != _cache_distance_m:
        _cache_distance_m = distance_m
        _distance_label.text = _format_distance(float(distance_m))
    var kills: int = int(_world.get("kills"))
    if kills != _cache_kills:
        _cache_kills = kills
        _kills_label.text = "KILLS  %d" % kills


func _update_player_values() -> void:
    if _player == null or not is_instance_valid(_player):
        return
    var max_health: float = maxf(float(_player.get("max_health")), 1.0)
    var health: float = clampf(float(_player.get("health")), 0.0, max_health)
    var health_frac: float = health / max_health
    _health_bar.value = health_frac * 100.0
    var health_int: int = int(ceil(health))
    if health_int != _cache_health:
        _cache_health = health_int
        _health_value.text = "%d" % health_int
    var band: int = 2
    if health_frac <= 0.25:
        band = 0
    elif health_frac <= 0.5:
        band = 1
    if band != _cache_health_band:
        _cache_health_band = band
        if band == 2:
            _health_fill.bg_color = Color(0.45, 0.58, 0.28)
        elif band == 1:
            _health_fill.bg_color = Color(0.85, 0.62, 0.2)
        else:
            _health_fill.bg_color = Color(0.78, 0.2, 0.14)

    # Compass: camera_yaw 0 faces -Z (north); turning right decreases yaw.
    var heading_deg: float = wrapf(rad_to_deg(-float(_player.get("camera_yaw"))), 0.0, 360.0)
    var heading_int: int = int(round(heading_deg)) % 360
    if heading_int != _cache_compass_deg:
        _cache_compass_deg = heading_int
        var points: Array = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        var point_index: int = int(round(heading_deg / 45.0)) % 8
        _compass_label.text = "%s  ·  %03d°" % [str(points[point_index]), heading_int]

    _update_weapon_values()

    var reloading: bool = bool(_player.get("is_reloading"))
    if reloading != _cache_reloading:
        _cache_reloading = reloading
        _reload_label.visible = reloading
        _reload_bar.visible = reloading
    if reloading:
        _reload_bar.value = clampf(float(_player.get("reload_progress")), 0.0, 1.0) * 100.0

    # dodge_cooldown_ratio is the remaining fraction: 1 just dodged, 0 ready.
    var dodge_ratio: float = clampf(float(_player.get("dodge_cooldown_ratio")), 0.0, 1.0)
    _dodge_bar.value = (1.0 - dodge_ratio) * 100.0
    var dodge_ready: bool = dodge_ratio <= 0.02
    if dodge_ready != _cache_dodge_ready:
        _cache_dodge_ready = dodge_ready
        _dodge_label.text = "DODGE  READY" if dodge_ready else "DODGE"
        _dodge_label.add_theme_color_override(
            "font_color", COLOR_AMBER if dodge_ready else COLOR_DIM
        )

    var scoped_now: bool = false
    if _player.has_method("is_scoped"):
        scoped_now = bool(_player.is_scoped())
    if scoped_now != _scoped:
        _scoped = scoped_now
        _scope_overlay.visible = _scoped
        _refresh_crosshair_visibility()


func _update_weapon_values() -> void:
    var weapons = _player.get("weapons")
    if not (weapons is Array) or weapons.is_empty():
        return
    var current: int = clampi(int(_player.get("current_weapon")), 0, weapons.size() - 1)
    var entry = weapons[current]
    if not (entry is Dictionary):
        return
    var mag: int = int(entry.get("mag", 0))
    var reserve: int = int(entry.get("reserve", 0))
    if current != _cache_weapon:
        _cache_weapon = current
        _weapon_label.text = str(entry.get("name", "WEAPON")).to_upper()
        _refresh_slot_highlight(current)
    if mag != _cache_mag or reserve != _cache_reserve or current != _cache_weapon:
        _cache_mag = mag
        _cache_reserve = reserve
        _ammo_label.text = "%d  /  %d" % [mag, reserve]
        var mag_size: int = maxi(int(entry.get("mag_size", entry.get("mag_capacity", 30))), 1)
        var low_threshold: int = maxi(int(ceil(float(mag_size) * 0.25)), 1)
        var ammo_color: Color = COLOR_BONE
        if mag <= 0:
            ammo_color = COLOR_RED
        elif mag <= low_threshold:
            ammo_color = Color(1.0, 0.72, 0.18) # amber low-ammo warning
        _ammo_label.add_theme_color_override("font_color", ammo_color)

    var signature_parts: Array = []
    for i in range(mini(weapons.size(), 4)):
        var item = weapons[i]
        if item is Dictionary:
            signature_parts.append(str(item.get("name", "")))
    var signature: String = ""
    for part in signature_parts:
        signature += str(part) + "|"
    if signature != _cache_slots_signature:
        _cache_slots_signature = signature
        for i in range(_slot_labels.size()):
            var slot: Label = _slot_labels[i]
            if i < weapons.size() and weapons[i] is Dictionary:
                slot.text = "%d %s" % [i + 1, _short_weapon_name(str(weapons[i].get("name", "")))]
            else:
                slot.text = "%d --" % (i + 1)
        _refresh_slot_highlight(current)


func _refresh_slot_highlight(current: int) -> void:
    for i in range(_slot_labels.size()):
        var slot: Label = _slot_labels[i]
        if i == current:
            slot.add_theme_stylebox_override("normal", _slot_style_active)
            slot.add_theme_color_override("font_color", Color(0.12, 0.11, 0.07))
        else:
            slot.add_theme_stylebox_override("normal", _slot_style_normal)
            slot.add_theme_color_override("font_color", COLOR_DIM)


func _update_centred_elements() -> void:
    var view_size: Vector2 = get_viewport().get_visible_rect().size
    if view_size.x < 10.0 or view_size.y < 10.0:
        return
    var centre: Vector2 = view_size * 0.5
    var spread: float = 0.0
    if _player != null and is_instance_valid(_player):
        spread = clampf(float(_player.get("spread_pixels")), 0.0, 90.0)
    var gap: float = 6.0 + spread
    var line_len: float = 11.0
    var thick: float = 2.0
    if _crosshair_lines.size() == 4:
        var left: ColorRect = _crosshair_lines[0]
        var right: ColorRect = _crosshair_lines[1]
        var top: ColorRect = _crosshair_lines[2]
        var bottom: ColorRect = _crosshair_lines[3]
        left.position = Vector2(centre.x - gap - line_len, centre.y - thick * 0.5)
        left.size = Vector2(line_len, thick)
        right.position = Vector2(centre.x + gap, centre.y - thick * 0.5)
        right.size = Vector2(line_len, thick)
        top.position = Vector2(centre.x - thick * 0.5, centre.y - gap - line_len)
        top.size = Vector2(thick, line_len)
        bottom.position = Vector2(centre.x - thick * 0.5, centre.y + gap)
        bottom.size = Vector2(thick, line_len)
    if _crosshair_dot != null:
        _crosshair_dot.position = centre - Vector2(1.5, 1.5)
        _crosshair_dot.size = Vector2(3.0, 3.0)

    if _scope_overlay != null and _scope_overlay.visible:
        _scope_h.position = Vector2(0.0, centre.y - 0.5)
        _scope_h.size = Vector2(view_size.x, 1.0)
        _scope_v.position = Vector2(centre.x - 0.5, 0.0)
        _scope_v.size = Vector2(1.0, view_size.y)


func _update_hitmarker(now: int) -> void:
    var remaining: int = _hitmarker_until_msec - now
    var show: bool = remaining > 0 and not _pause_visible and not _game_over_visible
    var view_size: Vector2 = get_viewport().get_visible_rect().size
    var centre: Vector2 = view_size * 0.5
    var alpha: float = clampf(float(remaining) / 220.0, 0.0, 1.0) if show else 0.0
    var base: Color = COLOR_RED if _hitmarker_crit else Color(1.0, 0.92, 0.75)
    var diagonals: Array = [
        Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)
    ]
    for i in range(_hitmarker_lines.size()):
        var line: ColorRect = _hitmarker_lines[i]
        line.visible = show
        if not show:
            continue
        var dir: Vector2 = diagonals[i]
        line.color = Color(base.r, base.g, base.b, alpha)
        line.pivot_offset = Vector2(7.0, 1.0)
        line.size = Vector2(14.0, 2.0)
        line.rotation_degrees = 45.0 if dir.x * dir.y > 0.0 else -45.0
        line.position = centre + dir * 13.0 - Vector2(7.0, 1.0)


func _update_damage_overlay(real_delta: float, now: int) -> void:
    _damage_flash = maxf(0.0, _damage_flash - real_delta * 1.7)
    var alpha: float = _damage_flash * 0.5
    if _player != null and is_instance_valid(_player) and bool(_player.get("alive")):
        var max_health: float = maxf(float(_player.get("max_health")), 1.0)
        var frac: float = clampf(float(_player.get("health")) / max_health, 0.0, 1.0)
        if frac < 0.3:
            var pulse: float = 0.16 + 0.11 * (0.5 + 0.5 * sin(float(now) * 0.006))
            alpha += pulse * (1.0 - frac / 0.3)
    _damage_overlay.modulate = Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 0.68))
    _damage_overlay.visible = alpha > 0.005


func _update_damage_direction(real_delta: float) -> void:
    if _damage_dir_mark == null or not is_instance_valid(_damage_dir_mark):
        return
    if _damage_dir_t <= 0.0:
        _damage_dir_mark.visible = false
        return
    _damage_dir_t = maxf(_damage_dir_t - real_delta, 0.0)
    var centre: Vector2 = get_viewport().get_visible_rect().size * 0.5
    var radius: float = minf(centre.x, centre.y) * 0.62
    var ang: float = _damage_dir_angle
    # Screen Y is down; angle 0 is forward (top of screen).
    var offset: Vector2 = Vector2(sin(ang), -cos(ang)) * radius
    _damage_dir_mark.position = centre + offset - _damage_dir_mark.pivot_offset
    _damage_dir_mark.rotation = ang
    var a: float = clampf(_damage_dir_t / 0.85, 0.0, 1.0)
    _damage_dir_mark.color = Color(0.95, 0.18, 0.12, 0.85 * a)
    _damage_dir_mark.visible = a > 0.02


func _update_toast(now: int) -> void:
    if _toast_active.is_empty():
        if _toast_queue.is_empty() or _game_over_visible:
            _toast_label.visible = false
            return
        _toast_active = _toast_queue.pop_front()
        _toast_start_msec = now
        _toast_label.text = str(_toast_active.get("text", ""))
        _toast_label.visible = true
    var duration_ms: float = float(_toast_active.get("duration", 3.0)) * 1000.0
    var elapsed_ms: float = float(now - _toast_start_msec)
    if elapsed_ms >= duration_ms:
        _toast_active = {}
        _toast_label.visible = false
        return
    var fade_in: float = clampf(elapsed_ms / 200.0, 0.0, 1.0)
    var fade_out: float = clampf((duration_ms - elapsed_ms) / 400.0, 0.0, 1.0)
    _toast_label.modulate = Color(1.0, 1.0, 1.0, minf(fade_in, fade_out))


func _update_tutorial(now: int) -> void:
    if _game_over_visible:
        _tutorial_label.visible = false
        return
    var elapsed_sec: float = float(now - _tutorial_start_msec) / 1000.0
    if elapsed_sec >= 9.0:
        _tutorial_label.visible = false
        return
    _tutorial_label.visible = true
    var alpha: float = 1.0
    if elapsed_sec > 7.5:
        alpha = clampf((9.0 - elapsed_sec) / 1.5, 0.0, 1.0)
    _tutorial_label.modulate = Color(1.0, 1.0, 1.0, alpha)


func _refresh_crosshair_visibility() -> void:
    var show: bool = not _pause_visible and not _game_over_visible and not _scoped
    for line in _crosshair_lines:
        line.visible = show
    if _crosshair_dot != null:
        _crosshair_dot.visible = show


func _invalidate_caches() -> void:
    _cache_score = -1
    _cache_health = -1
    _cache_health_band = -1
    _cache_combo = -1
    _cache_multiplier = -1
    _cache_hq_centi = -1
    _cache_compass_deg = -1
    _cache_time_sec = -1
    _cache_distance_m = -1
    _cache_kills = -1
    _cache_weapon = -1
    _cache_mag = -1
    _cache_reserve = -1
    _cache_slots_signature = ""


# ------------------------------------------------------------------ building

func _ensure_built() -> void:
    if _built:
        return
    _built = true

    _slot_style_normal = StyleBoxFlat.new()
    _slot_style_normal.bg_color = Color(0.08, 0.09, 0.07, 0.85)
    _slot_style_normal.border_color = Color(0.45, 0.42, 0.32, 0.9)
    _slot_style_normal.set_border_width_all(1)
    _slot_style_normal.set_corner_radius_all(3)
    _slot_style_active = StyleBoxFlat.new()
    _slot_style_active.bg_color = Color(0.85, 0.62, 0.2, 0.95)
    _slot_style_active.border_color = Color(0.98, 0.8, 0.4, 1.0)
    _slot_style_active.set_border_width_all(1)
    _slot_style_active.set_corner_radius_all(3)

    _build_scope_overlay()
    _build_damage_overlay()
    _build_top_left()
    _build_top_centre()
    _build_top_right()
    _build_bottom_right()
    _build_bottom_left()
    _build_crosshair()
    _build_toast_and_tutorial()
    _build_pause_overlay()
    _build_game_over_overlay()

    _settings_panel = SettingsPanel.new()
    _place(_settings_panel, 0.5, 0.5, 0.5, 0.5, -280, -332, 280, 332)
    _settings_panel.visible = false
    _settings_panel.closed.connect(Callable(self, "_on_settings_closed"))
    _settings_panel.changed.connect(Callable(self, "_on_settings_changed"))
    add_child(_settings_panel)


func _build_scope_overlay() -> void:
    _scope_overlay = Control.new()
    _scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
    _scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _scope_overlay.visible = false
    add_child(_scope_overlay)

    var shade := TextureRect.new()
    shade.set_anchors_preset(Control.PRESET_FULL_RECT)
    shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    shade.stretch_mode = TextureRect.STRETCH_SCALE
    shade.texture = _make_radial_texture(
        [0.0, 0.34, 0.44, 1.0],
        [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.97), Color(0, 0, 0, 0.97)]
    )
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _scope_overlay.add_child(shade)

    _scope_h = ColorRect.new()
    _scope_h.color = Color(0.02, 0.02, 0.02, 0.85)
    _scope_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _scope_overlay.add_child(_scope_h)
    _scope_v = ColorRect.new()
    _scope_v.color = Color(0.02, 0.02, 0.02, 0.85)
    _scope_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _scope_overlay.add_child(_scope_v)


func _build_damage_overlay() -> void:
    _damage_overlay = TextureRect.new()
    _damage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
    _damage_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    _damage_overlay.stretch_mode = TextureRect.STRETCH_SCALE
    _damage_overlay.texture = _make_radial_texture(
        [0.0, 0.52, 1.0],
        [Color(0.55, 0.02, 0.02, 0), Color(0.55, 0.02, 0.02, 0), Color(0.55, 0.02, 0.02, 1)]
    )
    _damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _damage_overlay.modulate = Color(1, 1, 1, 0)
    _damage_overlay.visible = false
    add_child(_damage_overlay)


func _make_radial_texture(offsets: Array, colors: Array) -> GradientTexture2D:
    var gradient := Gradient.new()
    var packed_offsets := PackedFloat32Array()
    for value in offsets:
        packed_offsets.append(float(value))
    var packed_colors := PackedColorArray()
    for value in colors:
        packed_colors.append(value)
    gradient.offsets = packed_offsets
    gradient.colors = packed_colors
    var texture := GradientTexture2D.new()
    texture.gradient = gradient
    texture.width = 512
    texture.height = 512
    texture.fill = GradientTexture2D.FILL_RADIAL
    texture.fill_from = Vector2(0.5, 0.5)
    texture.fill_to = Vector2(1.0, 0.5)
    return texture


func _build_top_left() -> void:
    var parts: Dictionary = _make_panel_box()
    var panel: PanelContainer = parts["panel"]
    var vbox: VBoxContainer = parts["vbox"]
    _place(panel, 0, 0, 0, 0, 16, 16, 320, 98)
    add_child(panel)

    var row := HBoxContainer.new()
    var title: Label = UIFactory.label("INTEGRITY", 14, COLOR_DIM)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(title)
    _health_value = UIFactory.label("100", 22, COLOR_BONE, HORIZONTAL_ALIGNMENT_RIGHT)
    row.add_child(_health_value)
    vbox.add_child(row)

    var bar_parts: Dictionary = _make_bar(Color(0.45, 0.58, 0.28), Vector2(272, 18))
    _health_bar = bar_parts["bar"]
    _health_fill = bar_parts["fill"]
    _health_bar.value = 100.0
    vbox.add_child(_health_bar)
    _ignore_mouse(panel)


func _build_top_centre() -> void:
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 1)
    _place(vbox, 0.5, 0, 0.5, 0, -230, 10, 230, 170)
    add_child(vbox)

    _score_label = UIFactory.label("0", 40, COLOR_AMBER, HORIZONTAL_ALIGNMENT_CENTER)
    _add_outline(_score_label, 8)
    vbox.add_child(_score_label)
    _compass_label = UIFactory.label("N  ·  000°", 16, COLOR_BONE, HORIZONTAL_ALIGNMENT_CENTER)
    vbox.add_child(_compass_label)
    _combo_label = UIFactory.label("COMBO  x1", 19, COLOR_DIM, HORIZONTAL_ALIGNMENT_CENTER)
    vbox.add_child(_combo_label)

    var bar_parts: Dictionary = _make_bar(Color(0.85, 0.62, 0.2), Vector2(280, 8))
    _combo_bar = bar_parts["bar"]
    _combo_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    vbox.add_child(_combo_bar)

    _hq_label = UIFactory.label(
        "HQ  14.20 KM NORTH — KEEP MOVING", 15, COLOR_BONE, HORIZONTAL_ALIGNMENT_CENTER
    )
    vbox.add_child(_hq_label)
    _ignore_mouse(vbox)


func _build_top_right() -> void:
    var parts: Dictionary = _make_panel_box()
    var panel: PanelContainer = parts["panel"]
    var vbox: VBoxContainer = parts["vbox"]
    vbox.add_theme_constant_override("separation", 0)
    _place(panel, 1, 0, 1, 0, -216, 16, -16, 118)
    add_child(panel)

    _time_label = UIFactory.label("00:00", 30, COLOR_BONE, HORIZONTAL_ALIGNMENT_RIGHT)
    vbox.add_child(_time_label)
    _distance_label = UIFactory.label("0 M", 18, COLOR_AMBER, HORIZONTAL_ALIGNMENT_RIGHT)
    vbox.add_child(_distance_label)
    _kills_label = UIFactory.label("KILLS  0", 16, COLOR_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
    vbox.add_child(_kills_label)
    _ignore_mouse(panel)


func _build_bottom_right() -> void:
    var parts: Dictionary = _make_panel_box()
    var panel: PanelContainer = parts["panel"]
    var vbox: VBoxContainer = parts["vbox"]
    vbox.add_theme_constant_override("separation", 4)
    _place(panel, 1, 1, 1, 1, -336, -198, -16, -16)
    add_child(panel)

    _weapon_label = UIFactory.label("WEAPON", 19, COLOR_AMBER, HORIZONTAL_ALIGNMENT_RIGHT)
    vbox.add_child(_weapon_label)
    _ammo_label = UIFactory.label("0  /  0", 42, COLOR_BONE, HORIZONTAL_ALIGNMENT_RIGHT)
    _add_outline(_ammo_label, 6)
    vbox.add_child(_ammo_label)

    var slots := HBoxContainer.new()
    slots.alignment = BoxContainer.ALIGNMENT_END
    slots.add_theme_constant_override("separation", 6)
    for i in range(4):
        var slot: Label = UIFactory.label(
            "%d --" % (i + 1), 15, COLOR_DIM, HORIZONTAL_ALIGNMENT_CENTER
        )
        slot.custom_minimum_size = Vector2(66, 30)
        slot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        slot.add_theme_stylebox_override("normal", _slot_style_normal)
        slots.add_child(slot)
        _slot_labels.append(slot)
    vbox.add_child(slots)

    _reload_label = UIFactory.label("RELOADING…", 15, COLOR_AMBER, HORIZONTAL_ALIGNMENT_RIGHT)
    _reload_label.visible = false
    vbox.add_child(_reload_label)
    var bar_parts: Dictionary = _make_bar(Color(0.85, 0.62, 0.2), Vector2(272, 8))
    _reload_bar = bar_parts["bar"]
    _reload_bar.visible = false
    vbox.add_child(_reload_bar)
    _ignore_mouse(panel)


func _build_bottom_left() -> void:
    var parts: Dictionary = _make_panel_box()
    var panel: PanelContainer = parts["panel"]
    var vbox: VBoxContainer = parts["vbox"]
    vbox.add_theme_constant_override("separation", 5)
    _place(panel, 0, 1, 0, 1, 16, -112, 320, -16)
    add_child(panel)

    _dodge_label = UIFactory.label("DODGE  READY", 15, COLOR_AMBER)
    vbox.add_child(_dodge_label)
    var bar_parts: Dictionary = _make_bar(Color(0.55, 0.68, 0.72), Vector2(272, 10))
    _dodge_bar = bar_parts["bar"]
    _dodge_bar.value = 100.0
    vbox.add_child(_dodge_bar)
    var hint: Label = UIFactory.label(
        "WASD move · Shift sprint · Space dodge · R reload · 1-4 weapons", 12, COLOR_DIM
    )
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    vbox.add_child(hint)
    _ignore_mouse(panel)


func _build_crosshair() -> void:
    for i in range(4):
        var line := ColorRect.new()
        line.color = Color(0.95, 0.93, 0.85, 0.92)
        line.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(line)
        _crosshair_lines.append(line)
    _crosshair_dot = ColorRect.new()
    _crosshair_dot.color = Color(0.95, 0.72, 0.28, 0.95)
    _crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_crosshair_dot)
    for i in range(4):
        var marker := ColorRect.new()
        marker.color = Color(1, 1, 1, 0)
        marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
        marker.visible = false
        add_child(marker)
        _hitmarker_lines.append(marker)
    # Directional damage wedge (rotated around screen centre).
    _damage_dir_mark = ColorRect.new()
    _damage_dir_mark.color = Color(0.95, 0.18, 0.12, 0.85)
    _damage_dir_mark.size = Vector2(18, 46)
    _damage_dir_mark.pivot_offset = Vector2(9, 46)
    _damage_dir_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _damage_dir_mark.visible = false
    add_child(_damage_dir_mark)


func _build_toast_and_tutorial() -> void:
    _toast_label = UIFactory.label("", 21, COLOR_AMBER, HORIZONTAL_ALIGNMENT_CENTER)
    _toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _toast_label.add_theme_stylebox_override("normal", UIFactory.panel_style())
    _place(_toast_label, 0.5, 0, 0.5, 0, -360, 184, 360, 232)
    _toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _toast_label.visible = false
    add_child(_toast_label)

    _tutorial_label = UIFactory.label(
        "WASD MOVE · SHIFT SPRINT · SPACE DODGE · LMB FIRE · RMB AIM · R RELOAD · 1-4 / Q-E WEAPONS",
        14, COLOR_BONE, HORIZONTAL_ALIGNMENT_CENTER
    )
    _tutorial_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _tutorial_label.add_theme_stylebox_override("normal", UIFactory.panel_style())
    _place(_tutorial_label, 0.5, 1, 0.5, 1, -420, -150, 420, -116)
    _tutorial_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_tutorial_label)


func _build_pause_overlay() -> void:
    _pause_overlay = ColorRect.new()
    _pause_overlay.color = Color(0.02, 0.025, 0.02, 0.66)
    _pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
    _pause_overlay.visible = false
    add_child(_pause_overlay)

    _pause_center = CenterContainer.new()
    _pause_center.set_anchors_preset(Control.PRESET_FULL_RECT)
    _pause_overlay.add_child(_pause_center)

    var panel: PanelContainer = UIFactory.make_panel(Vector2(400, 0))
    _pause_center.add_child(panel)
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 30)
    margin.add_theme_constant_override("margin_right", 30)
    margin.add_theme_constant_override("margin_top", 26)
    margin.add_theme_constant_override("margin_bottom", 26)
    panel.add_child(margin)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 13)
    margin.add_child(vbox)

    var title: Label = UIFactory.label(
        "PAUSED", 38, COLOR_AMBER, HORIZONTAL_ALIGNMENT_CENTER
    )
    vbox.add_child(title)
    vbox.add_child(UIFactory.hsep())
    vbox.add_child(_make_overlay_button("Resume", "_on_resume_pressed"))
    vbox.add_child(_make_overlay_button("Restart Run", "_on_restart_pressed"))
    vbox.add_child(_make_overlay_button("Settings", "_on_settings_pressed"))
    vbox.add_child(_make_overlay_button("Main Menu", "_on_main_menu_pressed"))


func _build_game_over_overlay() -> void:
    _game_over_overlay = ColorRect.new()
    _game_over_overlay.color = Color(0.04, 0.01, 0.01, 0.72)
    _game_over_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
    _game_over_overlay.visible = false
    add_child(_game_over_overlay)

    var centre := CenterContainer.new()
    centre.set_anchors_preset(Control.PRESET_FULL_RECT)
    _game_over_overlay.add_child(centre)

    var panel: PanelContainer = UIFactory.make_panel(Vector2(560, 0))
    centre.add_child(panel)
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 34)
    margin.add_theme_constant_override("margin_right", 34)
    margin.add_theme_constant_override("margin_top", 28)
    margin.add_theme_constant_override("margin_bottom", 28)
    panel.add_child(margin)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 10)
    margin.add_child(vbox)

    var title: Label = UIFactory.label(
        "DEAD MILE", 52, COLOR_RED, HORIZONTAL_ALIGNMENT_CENTER
    )
    _add_outline(title, 10)
    vbox.add_child(title)
    var subtitle: Label = UIFactory.label(
        "THE MILE CLAIMS ANOTHER", 16, COLOR_DIM, HORIZONTAL_ALIGNMENT_CENTER
    )
    vbox.add_child(subtitle)

    _final_score_label = UIFactory.label(
        "0", 56, COLOR_AMBER, HORIZONTAL_ALIGNMENT_CENTER
    )
    _add_outline(_final_score_label, 8)
    vbox.add_child(_final_score_label)

    _record_badge = UIFactory.label(
        "NEW RECORD!", 22, Color(1.0, 0.85, 0.3), HORIZONTAL_ALIGNMENT_CENTER
    )
    _record_badge.visible = false
    vbox.add_child(_record_badge)
    vbox.add_child(UIFactory.hsep())

    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 36)
    grid.add_theme_constant_override("v_separation", 7)
    vbox.add_child(grid)
    _add_stat_row(grid, "time", "SURVIVED")
    _add_stat_row(grid, "distance", "DISTANCE")
    _add_stat_row(grid, "kills", "KILLS")
    _add_stat_row(grid, "best_combo", "BEST COMBO")

    vbox.add_child(UIFactory.hsep())
    _personal_best_label = UIFactory.label(
        "", 15, COLOR_BONE, HORIZONTAL_ALIGNMENT_CENTER
    )
    _personal_best_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    vbox.add_child(_personal_best_label)
    vbox.add_child(UIFactory.spacer(6.0))
    vbox.add_child(_make_overlay_button("Restart Run", "_on_restart_pressed"))
    vbox.add_child(_make_overlay_button("Main Menu", "_on_main_menu_pressed"))


func _add_stat_row(grid: GridContainer, key: String, title_text: String) -> void:
    var name_label: Label = UIFactory.label(title_text, 17, COLOR_DIM)
    name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    grid.add_child(name_label)
    var value_label: Label = UIFactory.label("-", 20, COLOR_BONE, HORIZONTAL_ALIGNMENT_RIGHT)
    grid.add_child(value_label)
    _stat_value_labels[key] = value_label


func _set_stat_value(key: String, text: String) -> void:
    var label = _stat_value_labels.get(key)
    if label != null and is_instance_valid(label):
        label.text = text


func _make_overlay_button(text: String, method: String) -> Button:
    var button: Button = UIFactory.button(text, Vector2(320, 50))
    button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    button.pressed.connect(Callable(self, method))
    return button


func _make_panel_box() -> Dictionary:
    var panel: PanelContainer = UIFactory.make_panel()
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 14)
    margin.add_theme_constant_override("margin_right", 14)
    margin.add_theme_constant_override("margin_top", 10)
    margin.add_theme_constant_override("margin_bottom", 10)
    panel.add_child(margin)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 4)
    margin.add_child(vbox)
    return {"panel": panel, "vbox": vbox}


func _make_bar(fill_color: Color, min_size: Vector2) -> Dictionary:
    var bar := ProgressBar.new()
    bar.min_value = 0.0
    bar.max_value = 100.0
    bar.value = 0.0
    bar.show_percentage = false
    bar.custom_minimum_size = min_size
    var background := StyleBoxFlat.new()
    background.bg_color = Color(0.04, 0.045, 0.04, 0.85)
    background.border_color = Color(0.4, 0.38, 0.3, 0.8)
    background.set_border_width_all(1)
    background.set_corner_radius_all(3)
    var fill := StyleBoxFlat.new()
    fill.bg_color = fill_color
    fill.set_corner_radius_all(3)
    bar.add_theme_stylebox_override("background", background)
    bar.add_theme_stylebox_override("fill", fill)
    return {"bar": bar, "fill": fill}


func _place(control: Control, anchor_l: float, anchor_t: float, anchor_r: float, anchor_b: float, off_l: float, off_t: float, off_r: float, off_b: float) -> void:
    control.anchor_left = anchor_l
    control.anchor_top = anchor_t
    control.anchor_right = anchor_r
    control.anchor_bottom = anchor_b
    control.offset_left = off_l
    control.offset_top = off_t
    control.offset_right = off_r
    control.offset_bottom = off_b


func _ignore_mouse(node: Node) -> void:
    if node is Control:
        node.mouse_filter = Control.MOUSE_FILTER_IGNORE
    for child in node.get_children():
        _ignore_mouse(child)


func _add_outline(label: Label, size: int) -> void:
    label.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.02, 0.95))
    label.add_theme_constant_override("outline_size", size)


# ------------------------------------------------------------------ callbacks

func _on_resume_pressed() -> void:
    if _world != null and is_instance_valid(_world) and _world.has_method("resume_game"):
        _world.resume_game()


func _on_restart_pressed() -> void:
    if _world != null and is_instance_valid(_world) and _world.has_method("restart_run"):
        _world.restart_run()


func _on_main_menu_pressed() -> void:
    if _world != null and is_instance_valid(_world) and _world.has_method("go_to_main_menu"):
        _world.go_to_main_menu()


func _on_settings_pressed() -> void:
    if _pause_center != null:
        _pause_center.visible = false
    if _settings_panel != null:
        _settings_panel.open_panel()


func _on_settings_changed() -> void:
    if _world != null and is_instance_valid(_world) and _world.has_method("apply_settings"):
        _world.apply_settings()


func _on_settings_closed() -> void:
    if _pause_visible and _pause_center != null:
        _pause_center.visible = true


# ------------------------------------------------------------------ formatting

func _short_weapon_name(weapon_name: String) -> String:
    var upper: String = weapon_name.to_upper()
    if upper.contains("SNIPER"):
        return "SR"
    if upper.contains("SHOTGUN"):
        return "SG"
    if upper.contains("SMG") or upper.contains("SUBMACHINE"):
        return "SMG"
    if upper.contains("PISTOL"):
        return "PST"
    if upper.contains("RIFLE") or upper.contains("ASSAULT") or upper == "AR":
        return "AR"
    var first: String = upper.split(" ")[0]
    if first.length() > 6:
        first = first.substr(0, 6)
    return first if first != "" else "--"


func _format_number(value: int) -> String:
    var negative: bool = value < 0
    var digits: String = str(absi(value))
    var result: String = ""
    var count: int = 0
    var i: int = digits.length() - 1
    while i >= 0:
        result = digits.substr(i, 1) + result
        count += 1
        if count == 3 and i > 0:
            result = "," + result
            count = 0
        i -= 1
    return ("-" + result) if negative else result


func _format_time(seconds: float) -> String:
    var total: int = maxi(int(seconds), 0)
    var hours: int = total / 3600
    var minutes: int = (total % 3600) / 60
    var secs: int = total % 60
    if hours > 0:
        return "%d:%02d:%02d" % [hours, minutes, secs]
    return "%02d:%02d" % [minutes, secs]


func _format_distance(metres: float) -> String:
    if metres >= 1000.0:
        return "%.2f KM" % (metres / 1000.0)
    return "%d M" % int(metres)
