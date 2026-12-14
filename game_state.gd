extends Node

## Autoload: persistent records/settings plus runtime input registration.
## Registered as the "GameState" autoload; no class_name on purpose so the
## autoload name does not collide with a global class.

const SAVE_PATH: String = "user://dead_mile_save.cfg"

var records: Dictionary = {
    "high_score": 0,
    "longest_time": 0.0,
    "greatest_distance": 0.0,
    "total_kills": 0,
    "best_combo": 0,
    "total_runs": 0,
}

var settings: Dictionary = {
    "sensitivity": 1.0,
    "invert_y": false,
    "volume": 0.8,
    "ambience": 0.7,
    "fov": 75.0,
    "shadows": true,
    "quality": 1,
}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _load_data()
    ensure_input_actions()
    apply_settings()


func get_setting(key: String, fallback):
    if settings.has(key):
        return settings[key]
    return fallback


func set_setting(key: String, value) -> void:
    settings[key] = _sanitize_setting(key, value)
    _save_data()
    apply_settings()


func record_run(score: int, time_sec: float, distance: float, kills: int, best_combo: int) -> Dictionary:
    var previous_best: int = int(records.get("high_score", 0))
    var new_best: bool = score > previous_best
    records["high_score"] = maxi(previous_best, score)
    records["longest_time"] = maxf(float(records.get("longest_time", 0.0)), maxf(time_sec, 0.0))
    records["greatest_distance"] = maxf(float(records.get("greatest_distance", 0.0)), maxf(distance, 0.0))
    records["total_kills"] = int(records.get("total_kills", 0)) + maxi(kills, 0)
    records["best_combo"] = maxi(int(records.get("best_combo", 0)), maxi(best_combo, 0))
    records["total_runs"] = int(records.get("total_runs", 0)) + 1
    _save_data()
    return {"new_best": new_best, "previous_best": previous_best}


func reset_records() -> void:
    records = {
        "high_score": 0,
        "longest_time": 0.0,
        "greatest_distance": 0.0,
        "total_kills": 0,
        "best_combo": 0,
        "total_runs": 0,
    }
    _save_data()


func apply_settings() -> void:
    var volume: float = clampf(float(settings.get("volume", 0.8)), 0.0, 1.0)
    if AudioServer.bus_count > 0:
        AudioServer.set_bus_mute(0, volume <= 0.001)
        AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))


## Registers every contract action. Safe to call repeatedly and safe when
## project.godot already defines some actions: existing events are checked
## before adding so nothing is ever duplicated.
func ensure_input_actions() -> void:
    _ensure_action("move_forward")
    _add_key("move_forward", KEY_W)
    _add_key("move_forward", KEY_UP)
    _add_joy_motion("move_forward", JOY_AXIS_LEFT_Y, -1.0)

    _ensure_action("move_back")
    _add_key("move_back", KEY_S)
    _add_key("move_back", KEY_DOWN)
    _add_joy_motion("move_back", JOY_AXIS_LEFT_Y, 1.0)

    _ensure_action("move_left")
    _add_key("move_left", KEY_A)
    _add_key("move_left", KEY_LEFT)
    _add_joy_motion("move_left", JOY_AXIS_LEFT_X, -1.0)

    _ensure_action("move_right")
    _add_key("move_right", KEY_D)
    _add_key("move_right", KEY_RIGHT)
    _add_joy_motion("move_right", JOY_AXIS_LEFT_X, 1.0)

    _ensure_action("shoot")
    _add_mouse_button("shoot", MOUSE_BUTTON_LEFT)
    _add_joy_motion("shoot", JOY_AXIS_TRIGGER_RIGHT, 1.0)
    InputMap.action_set_deadzone("shoot", 0.35)

    _ensure_action("aim")
    _add_mouse_button("aim", MOUSE_BUTTON_RIGHT)
    _add_joy_motion("aim", JOY_AXIS_TRIGGER_LEFT, 1.0)
    InputMap.action_set_deadzone("aim", 0.35)

    _ensure_action("reload")
    _add_key("reload", KEY_R)
    _add_joy_button("reload", JOY_BUTTON_X)

    _ensure_action("sprint")
    _add_key("sprint", KEY_SHIFT)
    _add_joy_button("sprint", JOY_BUTTON_LEFT_STICK)

    _ensure_action("dodge")
    _add_key("dodge", KEY_SPACE)
    _add_joy_button("dodge", JOY_BUTTON_A)

    _ensure_action("pause")
    _add_key("pause", KEY_ESCAPE)
    _add_key("pause", KEY_P)
    _add_joy_button("pause", JOY_BUTTON_START)

    _ensure_action("weapon_1")
    _add_key("weapon_1", KEY_1)
    _ensure_action("weapon_2")
    _add_key("weapon_2", KEY_2)
    _ensure_action("weapon_3")
    _add_key("weapon_3", KEY_3)
    _ensure_action("weapon_4")
    _add_key("weapon_4", KEY_4)

    _ensure_action("next_weapon")
    _add_key("next_weapon", KEY_E)
    _add_mouse_button("next_weapon", MOUSE_BUTTON_WHEEL_DOWN)
    _add_joy_button("next_weapon", JOY_BUTTON_DPAD_RIGHT)

    _ensure_action("prev_weapon")
    _add_key("prev_weapon", KEY_Q)
    _add_mouse_button("prev_weapon", MOUSE_BUTTON_WHEEL_UP)
    _add_joy_button("prev_weapon", JOY_BUTTON_DPAD_LEFT)


func _ensure_action(action: String) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    InputMap.action_set_deadzone(action, 0.2)


func _add_key(action: String, keycode: Key) -> void:
    for existing in InputMap.action_get_events(action):
        if existing is InputEventKey:
            var key_event: InputEventKey = existing as InputEventKey
            if key_event.physical_keycode == keycode or key_event.keycode == keycode:
                return
    var event: InputEventKey = InputEventKey.new()
    event.device = -1
    event.physical_keycode = keycode
    InputMap.action_add_event(action, event)


func _add_mouse_button(action: String, button_index: MouseButton) -> void:
    for existing in InputMap.action_get_events(action):
        if existing is InputEventMouseButton:
            var mouse_event: InputEventMouseButton = existing as InputEventMouseButton
            if mouse_event.button_index == button_index:
                return
    var event: InputEventMouseButton = InputEventMouseButton.new()
    event.device = -1
    event.button_index = button_index
    if button_index == MOUSE_BUTTON_WHEEL_UP or button_index == MOUSE_BUTTON_WHEEL_DOWN:
        event.factor = 1.0
    InputMap.action_add_event(action, event)


func _add_joy_button(action: String, button_index: JoyButton) -> void:
    for existing in InputMap.action_get_events(action):
        if existing is InputEventJoypadButton:
            var joy_event: InputEventJoypadButton = existing as InputEventJoypadButton
            if joy_event.button_index == button_index:
                return
    var event: InputEventJoypadButton = InputEventJoypadButton.new()
    event.device = -1
    event.button_index = button_index
    InputMap.action_add_event(action, event)


func _add_joy_motion(action: String, axis: JoyAxis, axis_value: float) -> void:
    for existing in InputMap.action_get_events(action):
        if existing is InputEventJoypadMotion:
            var motion_event: InputEventJoypadMotion = existing as InputEventJoypadMotion
            if motion_event.axis == axis and signf(motion_event.axis_value) == signf(axis_value):
                return
    var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
    event.device = -1
    event.axis = axis
    event.axis_value = axis_value
    InputMap.action_add_event(action, event)


func _sanitize_setting(key: String, value):
    match key:
        "sensitivity":
            return clampf(float(value), 0.1, 3.0)
        "volume":
            return clampf(float(value), 0.0, 1.0)
        "ambience":
            return clampf(float(value), 0.0, 1.0)
        "fov":
            return clampf(float(value), 60.0, 110.0)
        "quality":
            return clampi(int(value), 0, 2)
        "invert_y":
            return bool(value)
        "shadows":
            return bool(value)
        _:
            return value


func _load_data() -> void:
    var config: ConfigFile = ConfigFile.new()
    var err: Error = config.load(SAVE_PATH)
    if err != OK:
        return
    records["high_score"] = maxi(int(config.get_value("records", "high_score", records["high_score"])), 0)
    records["longest_time"] = maxf(float(config.get_value("records", "longest_time", records["longest_time"])), 0.0)
    records["greatest_distance"] = maxf(float(config.get_value("records", "greatest_distance", records["greatest_distance"])), 0.0)
    records["total_kills"] = maxi(int(config.get_value("records", "total_kills", records["total_kills"])), 0)
    records["best_combo"] = maxi(int(config.get_value("records", "best_combo", records["best_combo"])), 0)
    records["total_runs"] = maxi(int(config.get_value("records", "total_runs", records["total_runs"])), 0)
    settings["sensitivity"] = _sanitize_setting("sensitivity", config.get_value("settings", "sensitivity", settings["sensitivity"]))
    settings["invert_y"] = bool(config.get_value("settings", "invert_y", settings["invert_y"]))
    settings["volume"] = _sanitize_setting("volume", config.get_value("settings", "volume", settings["volume"]))
    settings["ambience"] = _sanitize_setting("ambience", config.get_value("settings", "ambience", settings["ambience"]))
    settings["fov"] = _sanitize_setting("fov", config.get_value("settings", "fov", settings["fov"]))
    settings["shadows"] = bool(config.get_value("settings", "shadows", settings["shadows"]))
    settings["quality"] = _sanitize_setting("quality", config.get_value("settings", "quality", settings["quality"]))


func _save_data() -> void:
    var config: ConfigFile = ConfigFile.new()
    config.set_value("records", "high_score", int(records.get("high_score", 0)))
    config.set_value("records", "longest_time", float(records.get("longest_time", 0.0)))
    config.set_value("records", "greatest_distance", float(records.get("greatest_distance", 0.0)))
    config.set_value("records", "total_kills", int(records.get("total_kills", 0)))
    config.set_value("records", "best_combo", int(records.get("best_combo", 0)))
    config.set_value("records", "total_runs", int(records.get("total_runs", 0)))
    config.set_value("settings", "sensitivity", float(settings.get("sensitivity", 1.0)))
    config.set_value("settings", "invert_y", bool(settings.get("invert_y", false)))
    config.set_value("settings", "volume", float(settings.get("volume", 0.8)))
    config.set_value("settings", "ambience", float(settings.get("ambience", 0.7)))
    config.set_value("settings", "fov", float(settings.get("fov", 75.0)))
    config.set_value("settings", "shadows", bool(settings.get("shadows", true)))
    config.set_value("settings", "quality", int(settings.get("quality", 1)))
    var err: Error = config.save(SAVE_PATH)
    if err != OK:
        push_warning("GameState: could not save to %s (error %d)" % [SAVE_PATH, int(err)])
