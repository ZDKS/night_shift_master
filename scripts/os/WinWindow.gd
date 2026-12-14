class_name WinWindow
extends PanelContainer
## 拟真 Windows 10 窗口容器（支持拖拽、点击置顶、最小化、最大化/还原、关闭及多软件原生皮肤）

signal window_closed(app_id: String)
signal window_minimized(app_id: String)
signal window_focused(app_id: String)

var app_id: String = ""
var content_host: MarginContainer
var _title_label: Label
var _title_bar: PanelContainer
var _btn_max: Button

var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _is_maximized: bool = false
var _restore_pos: Vector2 = Vector2.ZERO
var _restore_size: Vector2 = Vector2.ZERO

## style_mode: "win_light" | "wechat" | "nvr_dark" | "cmd_black"
func setup(id: String, title_text: String, style_mode: String, init_size: Vector2, init_pos: Vector2) -> void:
	app_id = id
	custom_minimum_size = Vector2(420, 280)
	size = init_size
	position = init_pos
	_restore_pos = init_pos
	_restore_size = init_size

	var bg_col := Color(0.96, 0.96, 0.97, 1.0)
	var tb_bg := Color(1.0, 1.0, 1.0, 1.0)
	var tb_fg := Color(0.12, 0.13, 0.15, 1.0)
	var border_col := Color(0.52, 0.56, 0.62, 0.95)
	var btn_fg := Color(0.20, 0.22, 0.25, 1.0)
	var btn_hover_bg := Color(0.88, 0.89, 0.91, 1.0)
	var content_pad := 0

	match style_mode:
		"wechat":
			bg_col = Color(0.96, 0.96, 0.96, 1.0)
			tb_bg = Color(0.94, 0.94, 0.94, 1.0)
			tb_fg = Color(0.22, 0.22, 0.22, 1.0)
			border_col = Color(0.75, 0.75, 0.75, 1.0)
		"nvr_dark":
			bg_col = Color(0.11, 0.125, 0.145, 1.0)
			tb_bg = Color(0.145, 0.165, 0.195, 1.0)
			tb_fg = Color(0.90, 0.92, 0.95, 1.0)
			border_col = Color(0.24, 0.28, 0.34, 1.0)
			btn_fg = Color(0.84, 0.86, 0.90, 1.0)
			btn_hover_bg = Color(0.24, 0.27, 0.32, 1.0)
		"cmd_black":
			bg_col = Color(0.047, 0.047, 0.047, 1.0)
			tb_bg = Color(1.0, 1.0, 1.0, 1.0)
			tb_fg = Color(0.10, 0.10, 0.10, 1.0)
			border_col = Color(0.45, 0.48, 0.52, 1.0)
		_:
			# win_light (HIS / Windows 原生浅色窗口)
			content_pad = 0

	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = bg_col
	frame_style.border_width_left = 1
	frame_style.border_width_top = 1
	frame_style.border_width_right = 1
	frame_style.border_width_bottom = 1
	frame_style.border_color = border_col
	frame_style.shadow_color = Color(0, 0, 0, 0.42)
	frame_style.shadow_size = 18
	frame_style.shadow_offset = Vector2(0, 4)
	frame_style.content_margin_left = 0
	frame_style.content_margin_top = 0
	frame_style.content_margin_right = 0
	frame_style.content_margin_bottom = 0
	add_theme_stylebox_override("panel", frame_style)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 0)
	add_child(vbox)

	# Windows 10 原生 32px 标题栏
	_title_bar = PanelContainer.new()
	_title_bar.custom_minimum_size = Vector2(0, 32)
	var tb_style := StyleBoxFlat.new()
	tb_style.bg_color = tb_bg
	tb_style.border_width_bottom = 1
	tb_style.border_color = Color(border_col.r, border_col.g, border_col.b, 0.45)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 0
	tb_style.content_margin_top = 0
	tb_style.content_margin_bottom = 0
	_title_bar.add_theme_stylebox_override("panel", tb_style)
	_title_bar.gui_input.connect(_on_title_bar_gui_input)
	vbox.add_child(_title_bar)

	var tb_row := HBoxContainer.new()
	tb_row.add_theme_constant_override("separation", 0)
	_title_bar.add_child(tb_row)

	_title_label = Label.new()
	_title_label.text = title_text
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 13)
	_title_label.add_theme_color_override("font_color", tb_fg)
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tb_row.add_child(_title_label)

	# 最小化按钮
	var btn_min := _make_win_ctrl_btn("─", btn_fg, btn_hover_bg, btn_fg)
	btn_min.pressed.connect(func():
		visible = false
		window_minimized.emit(app_id)
	)
	tb_row.add_child(btn_min)

	# 最大化/还原按钮
	_btn_max = _make_win_ctrl_btn("□", btn_fg, btn_hover_bg, btn_fg)
	_btn_max.pressed.connect(_toggle_maximize)
	tb_row.add_child(_btn_max)

	# 关闭按钮（悬停经典 Windows 10 红底白叉 #e81123）
	var btn_close := _make_win_ctrl_btn("✕", btn_fg, Color(0.91, 0.067, 0.137, 1.0), Color(1, 1, 1, 1))
	btn_close.pressed.connect(func():
		visible = false
		window_closed.emit(app_id)
	)
	tb_row.add_child(btn_close)

	# 内容容器
	content_host = MarginContainer.new()
	content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_host.add_theme_constant_override("margin_left", content_pad)
	content_host.add_theme_constant_override("margin_right", content_pad)
	content_host.add_theme_constant_override("margin_top", content_pad)
	content_host.add_theme_constant_override("margin_bottom", content_pad)
	vbox.add_child(content_host)

func _make_win_ctrl_btn(glyph: String, fg: Color, hover_bg: Color, hover_fg: Color) -> Button:
	var b := Button.new()
	b.text = glyph
	b.custom_minimum_size = Vector2(44, 32)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", hover_fg)
	b.add_theme_color_override("font_pressed_color", hover_fg)

	var st_norm := StyleBoxFlat.new()
	st_norm.bg_color = Color(0, 0, 0, 0)
	b.add_theme_stylebox_override("normal", st_norm)

	var st_hov := StyleBoxFlat.new()
	st_hov.bg_color = hover_bg
	b.add_theme_stylebox_override("hover", st_hov)

	var st_prs := StyleBoxFlat.new()
	st_prs.bg_color = Color(hover_bg.r * 0.85, hover_bg.g * 0.85, hover_bg.b * 0.85, 1.0)
	b.add_theme_stylebox_override("pressed", st_prs)
	return b

func _toggle_maximize() -> void:
	var parent_ctrl := get_parent() as Control
	if parent_ctrl == null:
		return
	if not _is_maximized:
		_restore_pos = position
		_restore_size = size
		position = Vector2.ZERO
		size = parent_ctrl.size
		_is_maximized = true
		_btn_max.text = "❐"
	else:
		position = _restore_pos
		size = _restore_size
		_is_maximized = false
		_btn_max.text = "□"

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		move_to_front()
		window_focused.emit(app_id)

func _on_title_bar_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			_toggle_maximize()
			return
		if event.pressed:
			move_to_front()
			window_focused.emit(app_id)
			if _is_maximized:
				return
			_dragging = true
			_drag_offset = get_global_mouse_position() - global_position
		else:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var parent_ctrl := get_parent() as Control
		var target_pos := get_global_mouse_position() - _drag_offset
		if parent_ctrl != null:
			var max_x := maxf(parent_ctrl.size.x - 140.0, 0.0)
			var max_y := maxf(parent_ctrl.size.y - 60.0, 0.0)
			target_pos.x = clampf(target_pos.x, -size.x + 140.0, max_x)
			target_pos.y = clampf(target_pos.y, 0.0, max_y)
		global_position = target_pos
