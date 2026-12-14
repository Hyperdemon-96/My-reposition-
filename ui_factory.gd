class_name UIFactory
extends RefCounted

## Shared military olive/amber UI theme.
## Buttons use FOCUS_NONE so Space (dodge) can never re-trigger a menu
## button during gameplay.

const COLOR_TEXT: Color = Color(0.92, 0.9, 0.82)
const COLOR_AMBER: Color = Color(0.85, 0.62, 0.2)
const COLOR_OLIVE: Color = Color(0.16, 0.18, 0.11, 0.95)
const COLOR_OLIVE_HOVER: Color = Color(0.24, 0.27, 0.15, 0.97)
const COLOR_OLIVE_PRESSED: Color = Color(0.42, 0.31, 0.1, 0.98)
const COLOR_OLIVE_DISABLED: Color = Color(0.1, 0.11, 0.08, 0.8)


static func label(text: String, size: int = 18, color: Color = Color(0.92, 0.9, 0.82), align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
    var result: Label = Label.new()
    result.text = text
    result.horizontal_alignment = align
    result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    result.add_theme_font_size_override("font_size", maxi(size, 1))
    result.add_theme_color_override("font_color", color)
    result.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
    result.add_theme_constant_override("shadow_offset_x", 1)
    result.add_theme_constant_override("shadow_offset_y", 1)
    result.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return result


static func button(text: String, min_size: Vector2 = Vector2(260, 48)) -> Button:
    var result: Button = Button.new()
    result.text = text
    result.custom_minimum_size = min_size
    result.focus_mode = Control.FOCUS_NONE
    result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    result.add_theme_font_size_override("font_size", 18)
    result.add_theme_color_override("font_color", COLOR_TEXT)
    result.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.68))
    result.add_theme_color_override("font_pressed_color", Color(1.0, 0.95, 0.82))
    result.add_theme_color_override("font_disabled_color", Color(0.55, 0.54, 0.48, 0.8))
    result.add_theme_color_override("font_focus_color", COLOR_TEXT)
    result.add_theme_stylebox_override("normal", _button_style(COLOR_OLIVE, Color(0.85, 0.62, 0.2, 0.55), 1))
    result.add_theme_stylebox_override("hover", _button_style(COLOR_OLIVE_HOVER, COLOR_AMBER, 2))
    result.add_theme_stylebox_override("pressed", _button_style(COLOR_OLIVE_PRESSED, Color(1.0, 0.78, 0.32), 2))
    result.add_theme_stylebox_override("disabled", _button_style(COLOR_OLIVE_DISABLED, Color(0.4, 0.38, 0.3, 0.4), 1))
    result.add_theme_stylebox_override("focus", _button_style(Color(0.0, 0.0, 0.0, 0.0), Color(1.0, 0.78, 0.32, 0.9), 2))
    result.pressed.connect(_play_click)
    return result


static func panel_style(bg: Color = Color(0.05, 0.06, 0.05, 0.88), border: Color = Color(0.85, 0.62, 0.2, 0.9)) -> StyleBoxFlat:
    var style: StyleBoxFlat = StyleBoxFlat.new()
    style.bg_color = bg
    style.border_color = border
    style.set_border_width_all(2)
    style.set_corner_radius_all(4)
    style.set_content_margin_all(18.0)
    style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
    style.shadow_size = 8
    style.shadow_offset = Vector2(0.0, 3.0)
    return style


static func make_panel(min_size: Vector2 = Vector2.ZERO) -> PanelContainer:
    var panel: PanelContainer = PanelContainer.new()
    panel.custom_minimum_size = min_size
    panel.add_theme_stylebox_override("panel", panel_style())
    return panel


static func spacer(height: float) -> Control:
    var control: Control = Control.new()
    control.custom_minimum_size = Vector2(0.0, maxf(height, 0.0))
    control.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return control


static func hsep() -> HSeparator:
    var separator: HSeparator = HSeparator.new()
    var line: StyleBoxLine = StyleBoxLine.new()
    line.color = Color(0.85, 0.62, 0.2, 0.45)
    line.thickness = 1
    line.grow_begin = 0.0
    line.grow_end = 0.0
    separator.add_theme_stylebox_override("separator", line)
    separator.add_theme_constant_override("separation", 8)
    separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return separator


static func _button_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
    var style: StyleBoxFlat = StyleBoxFlat.new()
    style.bg_color = bg
    style.border_color = border
    style.set_border_width_all(border_width)
    style.set_corner_radius_all(3)
    style.content_margin_left = 16.0
    style.content_margin_right = 16.0
    style.content_margin_top = 10.0
    style.content_margin_bottom = 10.0
    style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
    style.shadow_size = 4
    style.shadow_offset = Vector2(0.0, 2.0)
    return style


static func _play_click() -> void:
    var loop: MainLoop = Engine.get_main_loop()
    if loop is SceneTree:
        var tree: SceneTree = loop as SceneTree
        if tree.root != null:
            var audio_manager: Node = tree.root.get_node_or_null("AudioManager")
            if audio_manager != null and audio_manager.has_method("play"):
                audio_manager.call("play", "ui_click")
