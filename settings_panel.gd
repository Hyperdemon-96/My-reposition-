class_name SettingsPanel
extends PanelContainer
## DEAD MILE settings. Edits GameState settings live; every change calls
## GameState.set_setting and emits `changed`. Back emits `closed`.

signal closed
signal changed

var _built: bool = false
var _is_open: bool = false

var _sensitivity_slider: HSlider = null
var _sensitivity_value: Label = null
var _invert_check: CheckBox = null
var _volume_slider: HSlider = null
var _volume_value: Label = null
var _ambience_slider: HSlider = null
var _ambience_value: Label = null
var _fov_slider: HSlider = null
var _fov_value: Label = null
var _shadows_check: CheckBox = null
var _quality_option: OptionButton = null
var _feedback_label: Label = null


func _ready() -> void:
    _ensure_built()
    visible = _is_open


func open_panel() -> void:
    _ensure_built()
    _refresh_from_settings()
    if _feedback_label != null:
        _feedback_label.text = ""
    _is_open = true
    visible = true
    if is_inside_tree():
        move_to_front()


func close_panel() -> void:
    _is_open = false
    visible = false
    closed.emit()


func _ensure_built() -> void:
    if _built:
        return
    _built = true
    custom_minimum_size = Vector2(520.0, 0.0)
    add_theme_stylebox_override("panel", UIFactory.panel_style())

    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 26)
    margin.add_theme_constant_override("margin_right", 26)
    margin.add_theme_constant_override("margin_top", 22)
    margin.add_theme_constant_override("margin_bottom", 22)
    add_child(margin)

    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 12)
    margin.add_child(vbox)

    var title: Label = UIFactory.label(
        "SETTINGS", 32, Color(0.95, 0.72, 0.28), HORIZONTAL_ALIGNMENT_CENTER
    )
    vbox.add_child(title)
    vbox.add_child(UIFactory.hsep())

    var sensitivity_row: Dictionary = _make_slider_row(vbox, "Mouse Sensitivity", 0.3, 2.5, 0.05)
    _sensitivity_slider = sensitivity_row["slider"]
    _sensitivity_value = sensitivity_row["value"]
    _sensitivity_slider.value_changed.connect(Callable(self, "_on_sensitivity_changed"))

    _invert_check = _make_check_row(vbox, "Invert Y", "Flip vertical mouse aim")
    _invert_check.toggled.connect(Callable(self, "_on_invert_y_toggled"))

    var volume_row: Dictionary = _make_slider_row(vbox, "Master Volume", 0.0, 1.0, 0.05)
    _volume_slider = volume_row["slider"]
    _volume_value = volume_row["value"]
    _volume_slider.value_changed.connect(Callable(self, "_on_volume_changed"))

    var ambience_row: Dictionary = _make_slider_row(vbox, "Ambience", 0.0, 1.0, 0.05)
    _ambience_slider = ambience_row["slider"]
    _ambience_value = ambience_row["value"]
    _ambience_slider.value_changed.connect(Callable(self, "_on_ambience_changed"))

    var fov_row: Dictionary = _make_slider_row(vbox, "Field of View", 65.0, 95.0, 1.0)
    _fov_slider = fov_row["slider"]
    _fov_value = fov_row["value"]
    _fov_slider.value_changed.connect(Callable(self, "_on_fov_changed"))

    _shadows_check = _make_check_row(vbox, "Shadows", "Directional shadow rendering")
    _shadows_check.toggled.connect(Callable(self, "_on_shadows_toggled"))

    var quality_row := HBoxContainer.new()
    quality_row.add_theme_constant_override("separation", 14)
    var quality_label: Label = UIFactory.label("Quality", 18)
    quality_label.custom_minimum_size = Vector2(190.0, 0.0)
    quality_row.add_child(quality_label)
    _quality_option = OptionButton.new()
    _quality_option.custom_minimum_size = Vector2(220.0, 40.0)
    _quality_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _quality_option.add_item("Low", 0)
    _quality_option.add_item("Medium", 1)
    _quality_option.add_item("High", 2)
    _quality_option.add_theme_color_override("font_color", Color(0.92, 0.9, 0.82))
    _quality_option.add_theme_font_size_override("font_size", 18)
    _quality_option.item_selected.connect(Callable(self, "_on_quality_selected"))
    quality_row.add_child(_quality_option)
    vbox.add_child(quality_row)

    vbox.add_child(UIFactory.hsep())

    var reset_button: Button = UIFactory.button("Reset Records", Vector2(300, 44))
    reset_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    reset_button.pressed.connect(Callable(self, "_on_reset_records_pressed"))
    vbox.add_child(reset_button)

    _feedback_label = UIFactory.label(
        "", 15, Color(0.95, 0.72, 0.28), HORIZONTAL_ALIGNMENT_CENTER
    )
    _feedback_label.custom_minimum_size = Vector2(0.0, 20.0)
    vbox.add_child(_feedback_label)

    var back_button: Button = UIFactory.button("Back", Vector2(300, 48))
    back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    back_button.pressed.connect(Callable(self, "close_panel"))
    vbox.add_child(back_button)

    _refresh_from_settings()


func _make_slider_row(parent: VBoxContainer, title_text: String, min_value: float, max_value: float, step: float) -> Dictionary:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 14)
    var name_label: Label = UIFactory.label(title_text, 18)
    name_label.custom_minimum_size = Vector2(190.0, 0.0)
    name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    row.add_child(name_label)

    var slider := HSlider.new()
    slider.min_value = min_value
    slider.max_value = max_value
    slider.step = step
    slider.custom_minimum_size = Vector2(200.0, 32.0)
    slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    row.add_child(slider)

    var value_label: Label = UIFactory.label("", 17, Color(0.95, 0.72, 0.28), HORIZONTAL_ALIGNMENT_RIGHT)
    value_label.custom_minimum_size = Vector2(64.0, 0.0)
    value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    row.add_child(value_label)

    parent.add_child(row)
    return {"slider": slider, "value": value_label}


func _make_check_row(parent: VBoxContainer, title_text: String, hint_text: String) -> CheckBox:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 14)
    var name_label: Label = UIFactory.label(title_text, 18)
    name_label.custom_minimum_size = Vector2(190.0, 0.0)
    name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    row.add_child(name_label)

    var check := CheckBox.new()
    check.text = hint_text
    check.add_theme_color_override("font_color", Color(0.78, 0.76, 0.68))
    check.add_theme_color_override("font_hover_color", Color(0.95, 0.72, 0.28))
    check.add_theme_color_override("font_pressed_color", Color(0.95, 0.72, 0.28))
    check.add_theme_font_size_override("font_size", 15)
    check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(check)

    parent.add_child(row)
    return check


func _refresh_from_settings() -> void:
    if not _built:
        return
    var sensitivity: float = clampf(float(GameState.get_setting("sensitivity", 1.0)), 0.3, 2.5)
    var volume: float = clampf(float(GameState.get_setting("volume", 0.8)), 0.0, 1.0)
    var ambience: float = clampf(float(GameState.get_setting("ambience", 0.7)), 0.0, 1.0)
    var fov: float = clampf(float(GameState.get_setting("fov", 75.0)), 65.0, 95.0)
    var quality: int = clampi(int(GameState.get_setting("quality", 1)), 0, 2)

    _sensitivity_slider.set_value_no_signal(sensitivity)
    _sensitivity_value.text = "%.2f" % sensitivity
    _invert_check.set_pressed_no_signal(bool(GameState.get_setting("invert_y", false)))
    _volume_slider.set_value_no_signal(volume)
    _volume_value.text = "%d%%" % int(round(volume * 100.0))
    _ambience_slider.set_value_no_signal(ambience)
    _ambience_value.text = "%d%%" % int(round(ambience * 100.0))
    _fov_slider.set_value_no_signal(fov)
    _fov_value.text = "%d" % int(round(fov))
    _shadows_check.set_pressed_no_signal(bool(GameState.get_setting("shadows", true)))
    _quality_option.select(quality)


func _on_sensitivity_changed(value: float) -> void:
    _sensitivity_value.text = "%.2f" % value
    GameState.set_setting("sensitivity", value)
    changed.emit()


func _on_invert_y_toggled(pressed: bool) -> void:
    GameState.set_setting("invert_y", pressed)
    changed.emit()


func _on_volume_changed(value: float) -> void:
    _volume_value.text = "%d%%" % int(round(value * 100.0))
    GameState.set_setting("volume", value)
    changed.emit()


func _on_ambience_changed(value: float) -> void:
    _ambience_value.text = "%d%%" % int(round(value * 100.0))
    GameState.set_setting("ambience", value)
    changed.emit()


func _on_fov_changed(value: float) -> void:
    _fov_value.text = "%d" % int(round(value))
    GameState.set_setting("fov", value)
    changed.emit()


func _on_shadows_toggled(pressed: bool) -> void:
    GameState.set_setting("shadows", pressed)
    changed.emit()


func _on_quality_selected(index: int) -> void:
    GameState.set_setting("quality", clampi(index, 0, 2))
    changed.emit()


func _on_reset_records_pressed() -> void:
    GameState.reset_records()
    _feedback_label.text = "Records cleared. A clean mile."
    changed.emit()
