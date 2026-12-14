extends Node3D
## DEAD MILE main menu. Procedural 3D backdrop (highway, HQ silhouette,
## mountain ring, aiming survivor, shambling infected) behind a CanvasLayer
## menu: New Game / Settings / Statistics / Exit.

const WORLD_SCENE_PATH := "res://scenes/world.tscn"
const VERSION_TEXT := "DEAD MILE v1.0"

const COLOR_BONE := Color(0.94, 0.91, 0.83)
const COLOR_AMBER := Color(0.95, 0.72, 0.28)
const COLOR_DIM := Color(0.72, 0.69, 0.6)
const COLOR_BLOOD := Color(0.78, 0.24, 0.18)

var _camera: Camera3D = null
var _player_model = null
var _enemy_models: Array = []
var _enemy_phases: Array = []
var _enemy_speeds: Array = []
var _beacon = null
var _beacon_material: StandardMaterial3D = null
var _env_data: Dictionary = {}
var _anim_time: float = 0.0

var _main_buttons: VBoxContainer = null
var _high_score_label: Label = null
var _settings_panel: SettingsPanel = null
var _stats_panel: PanelContainer = null
var _stat_value_labels: Dictionary = {}


func _ready() -> void:
    Engine.time_scale = 1.0
    randomize()
    GameState.ensure_input_actions()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    _build_backdrop()
    _build_ui()
    _refresh_records()
    AudioManager.start_wind()
    AudioManager.set_wind_level(0.35)


func _process(delta: float) -> void:
    _anim_time += delta
    if _camera != null and is_instance_valid(_camera):
        _camera.position = Vector3(
            sin(_anim_time * 0.11) * 1.7,
            2.15 + sin(_anim_time * 0.07) * 0.28,
            3.6
        )
        _camera.look_at(Vector3(0.0, 1.7, -20.0), Vector3.UP)
    if _player_model != null and is_instance_valid(_player_model):
        _player_model.update_pose(delta, 0.0, 1.0, false, 0.0, 0.0, 0.0)
    for i in range(_enemy_models.size()):
        var model = _enemy_models[i]
        if model == null or not is_instance_valid(model):
            continue
        var speed_factor: float = float(_enemy_speeds[i])
        _enemy_phases[i] = float(_enemy_phases[i]) + delta * speed_factor * 2.2
        model.update_animation(
            delta, float(_enemy_phases[i]), speed_factor, "chase", 0.0, 0.0, false
        )
    if _beacon_material != null:
        _beacon_material.emission_energy_multiplier = 1.7 + sin(_anim_time * 2.4) * 1.25
    elif _beacon != null and is_instance_valid(_beacon):
        var pulse: float = 1.0 + sin(_anim_time * 2.4) * 0.18
        _beacon.scale = Vector3(pulse, pulse, pulse)


# ------------------------------------------------------------------ backdrop

func _build_backdrop() -> void:
    var quality: int = int(GameState.get_setting("quality", 1))
    var shadows: bool = bool(GameState.get_setting("shadows", true))
    _env_data = EnvironmentBuilder.build(self, quality)
    EnvironmentBuilder.apply_quality(_env_data, quality, shadows)

    # Desert floor and the highway running away to the HQ (-Z).
    MeshFactory.box(
        self, Vector3(0.0, -0.06, -45.0), Vector3(260.0, 0.12, 260.0),
        Color(0.72, 0.54, 0.34), Vector3.ZERO, 0.0, false
    )
    MeshFactory.box(
        self, Vector3(0.0, 0.01, -45.0), Vector3(9.0, 0.05, 190.0),
        Color(0.16, 0.155, 0.15), Vector3.ZERO, 0.0, false
    )
    var dash_z: float = 8.0
    while dash_z > -118.0:
        MeshFactory.box(
            self, Vector3(0.0, 0.045, dash_z), Vector3(0.18, 0.02, 2.4),
            Color(0.78, 0.65, 0.3), Vector3.ZERO, 0.0, false
        )
        dash_z -= 6.0
    # Road edge lines.
    MeshFactory.box(
        self, Vector3(-4.25, 0.04, -45.0), Vector3(0.14, 0.02, 190.0),
        Color(0.8, 0.78, 0.7), Vector3.ZERO, 0.0, false
    )
    MeshFactory.box(
        self, Vector3(4.25, 0.04, -45.0), Vector3(0.14, 0.02, 190.0),
        Color(0.8, 0.78, 0.7), Vector3.ZERO, 0.0, false
    )

    _scatter_roadside_props()

    var hq = PropFactory.build_hq()
    if hq != null:
        hq.position = Vector3(0.0, 0.0, -130.0)
        add_child(hq)
        _beacon = hq.find_child("HQBeacon", true, false)
        if _beacon != null and _beacon is MeshInstance3D:
            var mat = _beacon.material_override
            if mat == null:
                mat = _beacon.get_surface_override_material(0)
            if mat == null and _beacon.mesh != null and _beacon.mesh.get_surface_count() > 0:
                mat = _beacon.mesh.surface_get_material(0)
            if mat is StandardMaterial3D:
                # Contract: the beacon material is unique, safe to pulse.
                _beacon_material = mat

    var ring = PropFactory.build_mountain_ring()
    if ring != null:
        ring.position = Vector3(0.0, 0.0, -25.0)
        ring.scale = Vector3(0.45, 0.65, 0.45)
        add_child(ring)

    _player_model = PlayerModel.new()
    _player_model.position = Vector3(-3.3, 0.0, -7.6)
    _player_model.rotation.y = deg_to_rad(-21.0) # angled in toward the road
    add_child(_player_model)
    _player_model.build()
    _player_model.set_weapon(0)

    _add_enemy_model("walker", Vector3(3.1, 0.0, -16.5), 168.0, 0.55)
    _add_enemy_model("runner", Vector3(4.6, 0.0, -21.5), 196.0, 1.0)
    _add_enemy_model("stalker", Vector3(1.4, 0.0, -26.0), 181.0, 0.4)

    _camera = Camera3D.new()
    _camera.position = Vector3(0.0, 2.15, 3.6)
    _camera.fov = 68.0
    _camera.near = 0.08
    _camera.far = 600.0
    add_child(_camera)
    _camera.look_at(Vector3(0.0, 1.7, -20.0), Vector3.UP)
    _camera.current = true


func _add_enemy_model(enemy_type: String, pos: Vector3, facing_deg: float, speed_factor: float) -> void:
    var model = EnemyModel.new()
    model.position = pos
    model.rotation.y = deg_to_rad(facing_deg)
    add_child(model)
    model.build(enemy_type)
    _enemy_models.append(model)
    _enemy_phases.append(randf() * TAU)
    _enemy_speeds.append(speed_factor)


func _scatter_roadside_props() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = 1337
    for i in range(26):
        var side: float = -1.0 if i % 2 == 0 else 1.0
        var x: float = side * rng.randf_range(7.0, 34.0)
        var z: float = rng.randf_range(-95.0, 6.0)
        var roll: float = rng.randf()
        if roll < 0.45:
            var rock_scale: float = rng.randf_range(0.35, 1.15)
            MeshFactory.sphere(
                self, Vector3(x, rock_scale * 0.4, z), 1.0,
                Vector3(rock_scale, rock_scale * 0.65, rock_scale * 0.85),
                Color(0.5, 0.42, 0.34),
                Vector3(0.0, rng.randf_range(0.0, TAU), 0.0), 0.0, true
            )
        elif roll < 0.75:
            var cactus_height: float = rng.randf_range(1.4, 2.6)
            MeshFactory.capsule(
                self, Vector3(x, cactus_height * 0.5, z), 0.22, cactus_height,
                Color(0.24, 0.42, 0.26)
            )
            MeshFactory.capsule(
                self, Vector3(x + 0.42, cactus_height * 0.62, z), 0.14, 0.8,
                Color(0.24, 0.42, 0.26)
            )
        else:
            MeshFactory.box(
                self, Vector3(x, 0.32, z), Vector3(1.5, 0.64, 0.7),
                Color(0.55, 0.48, 0.34),
                Vector3(0.0, rng.randf_range(0.0, TAU), 0.0), 0.0, true
            )
    # A wrecked car hulk on the shoulder, mid-frame right.
    var wreck := Node3D.new()
    wreck.position = Vector3(6.4, 0.0, -13.0)
    wreck.rotation.y = deg_to_rad(24.0)
    add_child(wreck)
    MeshFactory.box(wreck, Vector3(0, 0.55, 0), Vector3(1.8, 0.62, 4.2), Color(0.42, 0.3, 0.22))
    MeshFactory.box(wreck, Vector3(0, 1.08, -0.2), Vector3(1.6, 0.5, 2.0), Color(0.36, 0.26, 0.2))


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 5
    add_child(layer)

    var title: Label = UIFactory.label(
        "DEAD MILE", 88, COLOR_BONE, HORIZONTAL_ALIGNMENT_CENTER
    )
    title.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.95))
    title.add_theme_constant_override("outline_size", 14)
    _place(title, 0.5, 0, 0.5, 0, -420, 34, 420, 138)
    title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(title)

    var subtitle: Label = UIFactory.label(
        "SURVIVE.  KILL.  KEEP MOVING.", 22, COLOR_AMBER, HORIZONTAL_ALIGNMENT_CENTER
    )
    subtitle.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.9))
    subtitle.add_theme_constant_override("outline_size", 6)
    _place(subtitle, 0.5, 0, 0.5, 0, -420, 140, 420, 172)
    subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(subtitle)

    _high_score_label = UIFactory.label(
        "", 18, COLOR_BONE, HORIZONTAL_ALIGNMENT_CENTER
    )
    _high_score_label.add_theme_color_override(
        "font_outline_color", Color(0.05, 0.03, 0.02, 0.9)
    )
    _high_score_label.add_theme_constant_override("outline_size", 5)
    _place(_high_score_label, 0.5, 0, 0.5, 0, -420, 178, 420, 206)
    _high_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(_high_score_label)

    _main_buttons = VBoxContainer.new()
    _main_buttons.add_theme_constant_override("separation", 14)
    _place(_main_buttons, 0.5, 0.5, 0.5, 0.5, -160, -52, 160, 212)
    layer.add_child(_main_buttons)
    _main_buttons.add_child(_make_menu_button("New Game", "_on_new_game_pressed"))
    _main_buttons.add_child(_make_menu_button("Settings", "_on_settings_pressed"))
    _main_buttons.add_child(_make_menu_button("Statistics", "_on_statistics_pressed"))
    _main_buttons.add_child(_make_menu_button("Exit", "_on_exit_pressed"))

    _build_stats_panel(layer)

    _settings_panel = SettingsPanel.new()
    _place(_settings_panel, 0.5, 0.5, 0.5, 0.5, -280, -332, 280, 332)
    _settings_panel.visible = false
    _settings_panel.closed.connect(Callable(self, "_on_settings_closed"))
    _settings_panel.changed.connect(Callable(self, "_on_settings_changed"))
    layer.add_child(_settings_panel)

    var footer: Label = UIFactory.label(
        "WASD MOVE · MOUSE AIM · LMB FIRE · RMB AIM · SHIFT SPRINT · SPACE DODGE · R RELOAD · 1-4 WEAPONS",
        14, COLOR_DIM, HORIZONTAL_ALIGNMENT_CENTER
    )
    footer.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.9))
    footer.add_theme_constant_override("outline_size", 5)
    _place(footer, 0.5, 1, 0.5, 1, -520, -58, 520, -34)
    footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(footer)

    var version: Label = UIFactory.label(
        VERSION_TEXT, 13, COLOR_DIM, HORIZONTAL_ALIGNMENT_RIGHT
    )
    _place(version, 1, 1, 1, 1, -220, -32, -16, -10)
    version.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(version)


func _build_stats_panel(layer: CanvasLayer) -> void:
    _stats_panel = UIFactory.make_panel(Vector2(500, 0))
    _place(_stats_panel, 0.5, 0.5, 0.5, 0.5, -260, -252, 260, 252)
    _stats_panel.visible = false
    layer.add_child(_stats_panel)

    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 30)
    margin.add_theme_constant_override("margin_right", 30)
    margin.add_theme_constant_override("margin_top", 24)
    margin.add_theme_constant_override("margin_bottom", 24)
    _stats_panel.add_child(margin)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 12)
    margin.add_child(vbox)

    var title: Label = UIFactory.label(
        "STATISTICS", 32, COLOR_AMBER, HORIZONTAL_ALIGNMENT_CENTER
    )
    vbox.add_child(title)
    vbox.add_child(UIFactory.hsep())

    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 40)
    grid.add_theme_constant_override("v_separation", 10)
    vbox.add_child(grid)
    _add_stat_row(grid, "high_score", "HIGH SCORE")
    _add_stat_row(grid, "longest_time", "LONGEST SURVIVAL")
    _add_stat_row(grid, "greatest_distance", "GREATEST DISTANCE")
    _add_stat_row(grid, "total_kills", "TOTAL KILLS")
    _add_stat_row(grid, "best_combo", "BEST COMBO")
    _add_stat_row(grid, "total_runs", "TOTAL RUNS")

    vbox.add_child(UIFactory.hsep())
    var back: Button = UIFactory.button("Back", Vector2(300, 48))
    back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    back.pressed.connect(Callable(self, "_on_stats_back_pressed"))
    vbox.add_child(back)


func _add_stat_row(grid: GridContainer, key: String, title_text: String) -> void:
    var name_label: Label = UIFactory.label(title_text, 17, COLOR_DIM)
    name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    grid.add_child(name_label)
    var value_label: Label = UIFactory.label("-", 20, COLOR_BONE, HORIZONTAL_ALIGNMENT_RIGHT)
    grid.add_child(value_label)
    _stat_value_labels[key] = value_label


func _make_menu_button(text: String, method: String) -> Button:
    var button: Button = UIFactory.button(text, Vector2(320, 54))
    button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    button.pressed.connect(Callable(self, method))
    return button


func _place(control: Control, anchor_l: float, anchor_t: float, anchor_r: float, anchor_b: float, off_l: float, off_t: float, off_r: float, off_b: float) -> void:
    control.anchor_left = anchor_l
    control.anchor_top = anchor_t
    control.anchor_right = anchor_r
    control.anchor_bottom = anchor_b
    control.offset_left = off_l
    control.offset_top = off_t
    control.offset_right = off_r
    control.offset_bottom = off_b


# ------------------------------------------------------------------ records

func _refresh_records() -> void:
    var records: Dictionary = GameState.records
    var high_score: int = int(records.get("high_score", 0))
    if _high_score_label != null:
        if high_score > 0:
            _high_score_label.text = "HIGH SCORE  %s" % _format_number(high_score)
        else:
            _high_score_label.text = "NO RUNS YET — THE MILE AWAITS"
    _set_stat("high_score", _format_number(high_score))
    _set_stat("longest_time", _format_time(float(records.get("longest_time", 0.0))))
    _set_stat("greatest_distance", _format_distance(float(records.get("greatest_distance", 0.0))))
    _set_stat("total_kills", _format_number(int(records.get("total_kills", 0))))
    _set_stat("best_combo", "%d" % int(records.get("best_combo", 0)))
    _set_stat("total_runs", _format_number(int(records.get("total_runs", 0))))


func _set_stat(key: String, text: String) -> void:
    var label = _stat_value_labels.get(key)
    if label != null and is_instance_valid(label):
        label.text = text


# ------------------------------------------------------------------ callbacks

func _on_new_game_pressed() -> void:
    AudioManager.stop_wind()
    get_tree().change_scene_to_file(WORLD_SCENE_PATH)


func _on_settings_pressed() -> void:
    _main_buttons.visible = false
    _stats_panel.visible = false
    _settings_panel.open_panel()
    _settings_panel.move_to_front()


func _on_settings_changed() -> void:
    var quality: int = clampi(int(GameState.get_setting("quality", 1)), 0, 2)
    var shadows: bool = bool(GameState.get_setting("shadows", true))
    EnvironmentBuilder.apply_quality(_env_data, quality, shadows)
    var viewport: Viewport = get_viewport()
    if viewport != null:
        viewport.msaa_3d = Viewport.MSAA_DISABLED if quality == 0 else Viewport.MSAA_2X
    _refresh_records()


func _on_settings_closed() -> void:
    _main_buttons.visible = true
    _refresh_records()


func _on_statistics_pressed() -> void:
    _refresh_records()
    if _settings_panel.visible:
        _settings_panel.close_panel() # emits closed; re-hide buttons after
    _main_buttons.visible = false
    _stats_panel.visible = true
    _stats_panel.move_to_front()


func _on_stats_back_pressed() -> void:
    _stats_panel.visible = false
    _main_buttons.visible = true


func _on_exit_pressed() -> void:
    get_tree().quit()


# ------------------------------------------------------------------ formatting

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
