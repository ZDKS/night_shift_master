class_name AppCCTV
extends VBoxContainer
## 仿海康 iVMS-4200 / 大华 DSS 专业监控客户端（深灰工业风 + 紧密 3x2 视频网格墙 + 单画面云台/处置栏）

signal open_his_for_anomaly(anomaly_id: String)

const CRT_SHADER := preload("res://assets/shaders/cctv_crt.gdshader")
const CAM_DEFS := [
	{"code": "CAM-01", "name": "住院部三楼走廊", "tex": preload("res://assets/cctv/cam_01.jpg")},
	{"code": "CAM-02", "name": "住院部三楼重症区", "tex": preload("res://assets/cctv/cam_02.jpg")},
	{"code": "CAM-03", "name": "1F 急诊玻璃连廊", "tex": preload("res://assets/cctv/cam_03.jpg")},
	{"code": "CAM-04", "name": "急诊入口通道", "tex": preload("res://assets/cctv/cam_04.jpg")},
	{"code": "CAM-05", "name": "住院部二楼走廊", "tex": preload("res://assets/cctv/cam_05.jpg")},
	{"code": "CAM-06", "name": "地下室 B2 货运电梯厅", "tex": preload("res://assets/cctv/cam_06.jpg")},
]

var _is_grid_mode: bool = true
var _focused_cam_code: String = "CAM-01"
var _blink_timer: float = 0.0

var _btn_grid: Button
var _btn_single: Button
var _status_label: Label
var _channel_vbox: VBoxContainer

var _grid_container: GridContainer
var _single_container: VBoxContainer
var _grid_cells: Dictionary = {}

# 单画面详查控件
var _single_title: Label
var _single_tex: TextureRect
var _single_mat: ShaderMaterial
var _single_osd_top: Label
var _single_osd_time: Label
var _single_phantom: ColorRect
var _single_desc: Label
var _bottom_log: Label
var _btn_ignore: Button
var _btn_archive: Button
var _btn_lockdown: Button
var _btn_goto_his: Button

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_build_ui()

	EventBus.active_anomalies_changed.connect(_on_anomalies_changed)
	EventBus.anomaly_logged.connect(func(_id, _act, msg):
		if _bottom_log != null:
			_bottom_log.text = "[%s] %s" % [GameState.get_formatted_time(), msg]
	)
	_on_anomalies_changed(EventDirector.active_anomalies)

func _build_ui() -> void:
	# 1. 顶部专业监控软件菜单栏 (#1e2126)
	var menu_bar := PanelContainer.new()
	menu_bar.custom_minimum_size = Vector2(0, 38)
	var mb_st := StyleBoxFlat.new()
	mb_st.bg_color = Color(0.118, 0.129, 0.149, 1.0)
	mb_st.border_width_bottom = 1
	mb_st.border_color = Color(0.22, 0.24, 0.28, 1.0)
	mb_st.content_margin_left = 12
	mb_st.content_margin_right = 12
	mb_st.content_margin_top = 4
	mb_st.content_margin_bottom = 4
	menu_bar.add_theme_stylebox_override("panel", mb_st)
	add_child(menu_bar)

	var m_row := HBoxContainer.new()
	m_row.add_theme_constant_override("separation", 14)
	menu_bar.add_child(m_row)

	var tab_live := Label.new()
	tab_live.text = "实时预览"
	tab_live.add_theme_font_size_override("font_size", 14)
	tab_live.add_theme_color_override("font_color", Color(0.18, 0.62, 1.0, 1.0))
	m_row.add_child(tab_live)

	for m_txt in ["录像回放", "告警中心", "设备管理"]:
		var ml := Label.new()
		ml.text = m_txt
		ml.add_theme_font_size_override("font_size", 13)
		ml.add_theme_color_override("font_color", Color(0.58, 0.62, 0.68, 0.9))
		m_row.add_child(ml)

	var sep := VSeparator.new()
	m_row.add_child(sep)

	_btn_grid = _make_nvr_btn("▦ 6画面分屏", true)
	_btn_grid.pressed.connect(func(): _set_mode(true))
	m_row.add_child(_btn_grid)

	_btn_single = _make_nvr_btn("▢ 单画面", false)
	_btn_single.pressed.connect(func(): _set_mode(false))
	m_row.add_child(_btn_single)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.45, 0.85, 0.56, 1.0))
	_status_label.text = "NVR-01 在线 (6/6 通道正常)"
	m_row.add_child(_status_label)

	# 2. 主工作区：左侧监控资源树 + 右侧黑色视频墙
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	add_child(body)

	# 左侧设备树面板 (#24282f)
	var tree_panel := PanelContainer.new()
	tree_panel.custom_minimum_size = Vector2(236, 0)
	var tp_st := StyleBoxFlat.new()
	tp_st.bg_color = Color(0.141, 0.157, 0.184, 1.0)
	tp_st.border_width_right = 1
	tp_st.border_color = Color(0.08, 0.09, 0.11, 1.0)
	tp_st.content_margin_left = 10
	tp_st.content_margin_right = 10
	tp_st.content_margin_top = 10
	tp_st.content_margin_bottom = 10
	tree_panel.add_theme_stylebox_override("panel", tp_st)
	body.add_child(tree_panel)

	var tree_v := VBoxContainer.new()
	tree_v.add_theme_constant_override("separation", 6)
	tree_panel.add_child(tree_v)

	var root_node_lbl := Label.new()
	root_node_lbl.text = "▾ 市立中心医院 (NVR-01)"
	root_node_lbl.add_theme_font_size_override("font_size", 13)
	root_node_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
	tree_v.add_child(root_node_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree_v.add_child(scroll)

	_channel_vbox = VBoxContainer.new()
	_channel_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_channel_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_channel_vbox)

	# 右侧黑色视频墙 (#090b0d)
	var wall_bg := PanelContainer.new()
	wall_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wall_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var wb_st := StyleBoxFlat.new()
	wb_st.bg_color = Color(0.035, 0.04, 0.05, 1.0)
	wb_st.content_margin_left = 3
	wb_st.content_margin_right = 3
	wb_st.content_margin_top = 3
	wb_st.content_margin_bottom = 3
	wall_bg.add_theme_stylebox_override("panel", wb_st)
	body.add_child(wall_bg)

	var right_stack := Control.new()
	right_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wall_bg.add_child(right_stack)

	# --- 6 路紧密监视网格 (3x2，2px 极细分隔缝) ---
	_grid_container = GridContainer.new()
	_grid_container.columns = 3
	_grid_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid_container.add_theme_constant_override("h_separation", 2)
	_grid_container.add_theme_constant_override("v_separation", 2)
	right_stack.add_child(_grid_container)

	for cam in CAM_DEFS:
		var code: String = cam["code"]
		var cell_panel := PanelContainer.new()
		cell_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cell_panel.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_focus_camera(code)
		)
		_grid_container.add_child(cell_panel)

		var clip := Control.new()
		clip.clip_contents = true
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell_panel.add_child(clip)

		var tex_rect := TextureRect.new()
		tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tex_rect.texture = cam["tex"]
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = CRT_SHADER
		mat.set_shader_parameter("scanline_intensity", 0.18)
		mat.set_shader_parameter("scanline_count", 160.0)
		mat.set_shader_parameter("noise_intensity", 0.06)
		mat.set_shader_parameter("interference_strength", 0.06)
		mat.set_shader_parameter("vignette_strength", 0.32)
		tex_rect.material = mat
		clip.add_child(tex_rect)

		# 真实监控左上角日期时间戳
		var osd_time := Label.new()
		osd_time.position = Vector2(8, 6)
		osd_time.add_theme_font_size_override("font_size", 11)
		osd_time.add_theme_color_override("font_color", Color(0.95, 0.96, 0.95, 0.92))
		osd_time.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
		osd_time.text = "2026-12-14  00:00:00"
		osd_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(osd_time)

		# 左下角经典通道名称水印
		var osd_name := Label.new()
		osd_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		osd_name.offset_left = 8
		osd_name.offset_top = -24
		osd_name.offset_right = 240
		osd_name.add_theme_font_size_override("font_size", 12)
		osd_name.add_theme_color_override("font_color", Color(0.94, 0.96, 0.96, 0.92))
		osd_name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
		osd_name.text = "%s  %s" % [code, cam["name"]]
		osd_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(osd_name)

		var alert_bar := Label.new()
		alert_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		alert_bar.offset_top = -26
		alert_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		alert_bar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		alert_bar.add_theme_font_size_override("font_size", 12)
		alert_bar.add_theme_color_override("font_color", Color(1, 1, 1, 1))
		var ab_st := StyleBoxFlat.new()
		ab_st.bg_color = Color(0.84, 0.14, 0.16, 0.92)
		alert_bar.add_theme_stylebox_override("normal", ab_st)
		alert_bar.visible = false
		alert_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(alert_bar)

		_grid_cells[code] = {
			"panel": cell_panel,
			"osd_time": osd_time,
			"alert_bar": alert_bar,
			"mat": mat
		}

	# --- 单画面详查视图 ---
	_single_container = VBoxContainer.new()
	_single_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_single_container.add_theme_constant_override("separation", 6)
	_single_container.visible = false
	right_stack.add_child(_single_container)

	_single_title = Label.new()
	_single_title.add_theme_font_size_override("font_size", 16)
	_single_title.add_theme_color_override("font_color", Color(0.95, 0.97, 0.99, 1.0))
	_single_container.add_child(_single_title)

	var single_clip := Control.new()
	single_clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	single_clip.clip_contents = true
	_single_container.add_child(single_clip)

	_single_tex = TextureRect.new()
	_single_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_single_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_single_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_single_mat = ShaderMaterial.new()
	_single_mat.shader = CRT_SHADER
	_single_mat.set_shader_parameter("scanline_intensity", 0.20)
	_single_mat.set_shader_parameter("scanline_count", 240.0)
	_single_tex.material = _single_mat
	single_clip.add_child(_single_tex)

	_single_phantom = ColorRect.new()
	_single_phantom.size = Vector2(58, 130)
	_single_phantom.color = Color(0.01, 0.01, 0.02, 0.85)
	_single_phantom.visible = false
	single_clip.add_child(_single_phantom)

	_single_osd_top = Label.new()
	_single_osd_top.position = Vector2(12, 10)
	_single_osd_top.add_theme_font_size_override("font_size", 14)
	_single_osd_top.add_theme_color_override("font_color", Color(0.98, 0.30, 0.30, 1.0))
	single_clip.add_child(_single_osd_top)

	_single_osd_time = Label.new()
	_single_osd_time.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_single_osd_time.offset_left = -240
	_single_osd_time.offset_right = -12
	_single_osd_time.offset_top = 10
	_single_osd_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_single_osd_time.add_theme_font_size_override("font_size", 13)
	_single_osd_time.add_theme_color_override("font_color", Color(0.92, 0.95, 0.94, 0.95))
	single_clip.add_child(_single_osd_time)

	_single_desc = Label.new()
	_single_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_single_desc.add_theme_font_size_override("font_size", 13)
	_single_desc.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
	_single_container.add_child(_single_desc)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	_single_container.add_child(act_row)

	_btn_ignore = _make_nvr_btn("放行 / 忽略", false)
	_btn_ignore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_ignore.pressed.connect(func(): _resolve_focused("ignore"))
	act_row.add_child(_btn_ignore)

	_btn_archive = _make_nvr_btn("暗中留底归档", false)
	_btn_archive.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_archive.pressed.connect(func(): _resolve_focused("archive"))
	act_row.add_child(_btn_archive)

	_btn_lockdown = _make_nvr_btn("锁死防火门警戒", false)
	_btn_lockdown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_lockdown.pressed.connect(func(): _resolve_focused("lockdown"))
	act_row.add_child(_btn_lockdown)

	_btn_goto_his = _make_nvr_btn("转交 HIS 正式上报", true)
	_btn_goto_his.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_goto_his.pressed.connect(func():
		var a := _get_anomaly_for_cam(_focused_cam_code)
		if not a.is_empty():
			open_his_for_anomaly.emit(str(a.get("id", "")))
	)
	act_row.add_child(_btn_goto_his)

	# 3. 底部状态日志条 (#1a1d22)
	var log_bar := PanelContainer.new()
	log_bar.custom_minimum_size = Vector2(0, 28)
	var lb_st := StyleBoxFlat.new()
	lb_st.bg_color = Color(0.10, 0.115, 0.135, 1.0)
	lb_st.border_width_top = 1
	lb_st.border_color = Color(0.20, 0.22, 0.26, 1.0)
	lb_st.content_margin_left = 10
	lb_st.content_margin_right = 10
	log_bar.add_theme_stylebox_override("panel", lb_st)
	add_child(log_bar)

	_bottom_log = Label.new()
	_bottom_log.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bottom_log.add_theme_font_size_override("font_size", 12)
	_bottom_log.add_theme_color_override("font_color", Color(0.68, 0.74, 0.80, 1.0))
	_bottom_log.text = "[00:00] 视频监控客户端就绪，双击或单击任意画面可放大详查。"
	log_bar.add_child(_bottom_log)

func _make_nvr_btn(txt: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(108, 30)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.95, 0.97, 0.99, 1.0))
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.44, 0.84, 1.0) if primary else Color(0.20, 0.23, 0.27, 1.0)
	st.border_width_left = 1
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.border_color = Color(0.22, 0.58, 0.96, 1.0) if primary else Color(0.30, 0.34, 0.40, 1.0)
	st.set_corner_radius_all(3)
	b.add_theme_stylebox_override("normal", st)
	return b

func _set_mode(grid: bool) -> void:
	_is_grid_mode = grid
	_grid_container.visible = grid
	_single_container.visible = not grid
	if not grid:
		_refresh_single_view()

func _focus_camera(cam_code: String) -> void:
	_focused_cam_code = cam_code
	_set_mode(false)

func _get_anomaly_for_cam(cam_code: String) -> Dictionary:
	for a in EventDirector.active_anomalies:
		if str(a.get("camera_id", "")).begins_with(cam_code):
			return a
	return {}

func _resolve_focused(action: String) -> void:
	var a := _get_anomaly_for_cam(_focused_cam_code)
	if a.is_empty():
		return
	EventDirector.resolve_anomaly(str(a.get("id", "")), action)

func _on_anomalies_changed(active_list: Array) -> void:
	for ch in _channel_vbox.get_children():
		ch.queue_free()

	if active_list.size() > 0:
		_status_label.text = "⚠ 实时告警：%d 路异常（点击红框查看）" % active_list.size()
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36, 1.0))
	else:
		_status_label.text = "NVR-01 在线 (6/6 通道正常)"
		_status_label.add_theme_color_override("font_color", Color(0.45, 0.85, 0.56, 1.0))

	for cam in CAM_DEFS:
		var code: String = cam["code"]
		var a := _get_anomaly_for_cam(code)
		var has_alert := not a.is_empty()

		var ch_btn := Button.new()
		ch_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ch_btn.custom_minimum_size = Vector2(0, 32)
		ch_btn.focus_mode = Control.FOCUS_NONE
		ch_btn.add_theme_font_size_override("font_size", 12)
		if has_alert:
			ch_btn.text = "  🔴 %s %s (%dm)" % [code, str(a.get("title", "")), int(a.get("remaining_minutes", 0))]
			ch_btn.add_theme_color_override("font_color", Color(1.0, 0.56, 0.56, 1.0))
		else:
			ch_btn.text = "  📹 %s %s" % [code, cam["name"]]
			ch_btn.add_theme_color_override("font_color", Color(0.78, 0.82, 0.88, 1.0))
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(0.28, 0.12, 0.14, 0.85) if has_alert else Color(0.16, 0.18, 0.21, 0.9)
		cs.set_corner_radius_all(3)
		ch_btn.add_theme_stylebox_override("normal", cs)
		var cap_code := code
		ch_btn.pressed.connect(func(): _focus_camera(cap_code))
		_channel_vbox.add_child(ch_btn)

		var cell: Dictionary = _grid_cells[code]
		var panel: PanelContainer = cell["panel"]
		var alert_bar: Label = cell["alert_bar"]
		var mat: ShaderMaterial = cell["mat"]

		var p_st := StyleBoxFlat.new()
		p_st.bg_color = Color(0, 0, 0, 1)
		if has_alert:
			p_st.border_width_left = 2
			p_st.border_width_top = 2
			p_st.border_width_right = 2
			p_st.border_width_bottom = 2
			p_st.border_color = Color(0.96, 0.22, 0.24, 1.0)
			alert_bar.visible = true
			alert_bar.text = "⚠ 异常告警：%s (剩余%dm)" % [str(a.get("title", "")), int(a.get("remaining_minutes", 0))]
			mat.set_shader_parameter("interference_strength", 0.52 if str(a.get("category", "")) == "mimic" else 0.14)
		else:
			p_st.border_width_left = 1
			p_st.border_width_top = 1
			p_st.border_width_right = 1
			p_st.border_width_bottom = 1
			p_st.border_color = Color(0.16, 0.18, 0.22, 1.0)
			alert_bar.visible = false
			mat.set_shader_parameter("interference_strength", 0.06 + GameState.weight_interference * 0.3)
		panel.add_theme_stylebox_override("panel", p_st)

	if not _is_grid_mode:
		_refresh_single_view()

func _refresh_single_view() -> void:
	var cam_info: Dictionary = CAM_DEFS[0]
	for c in CAM_DEFS:
		if c["code"] == _focused_cam_code:
			cam_info = c
			break
	_single_tex.texture = cam_info["tex"]
	var a := _get_anomaly_for_cam(_focused_cam_code)
	if a.is_empty():
		_single_title.text = "%s %s — 实时画面正常" % [cam_info["code"], cam_info["name"]]
		_single_desc.text = "该通道暂无异常告警。点击顶部【▦ 6画面分屏】可返回全景监控墙。"
		_single_mat.set_shader_parameter("interference_strength", 0.06 + GameState.weight_interference * 0.35)
		_btn_ignore.disabled = true
		_btn_archive.disabled = true
		_btn_lockdown.disabled = true
		_btn_goto_his.disabled = true
	else:
		var is_mimic := str(a.get("category", "")) == "mimic"
		_single_title.text = "🔴 %s — %s" % [str(a.get("camera_id", "")), str(a.get("title", ""))]
		_single_desc.text = "工单编号：%s  |  类型：%s  |  剩余时限：%.0f 分钟\n现场描述：%s" % [
			str(a.get("id", "")), str(a.get("category", "")),
			float(a.get("remaining_minutes", 0.0)), str(a.get("description", ""))
		]
		_single_mat.set_shader_parameter("interference_strength", 0.56 if is_mimic else 0.14 + GameState.weight_interference * 0.35)
		_btn_ignore.disabled = false
		_btn_archive.disabled = false
		_btn_lockdown.disabled = false
		_btn_goto_his.disabled = false

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_blink_timer += delta
	var t_str := GameState.get_formatted_time()
	var dot := "●" if fmod(_blink_timer, 1.2) < 0.7 else "○"
	for code in _grid_cells:
		_grid_cells[code]["osd_time"].text = "2026-12-14  %s:00" % t_str
	if not _is_grid_mode:
		_single_osd_top.text = "%s REC  %s" % [dot, _focused_cam_code]
		_single_osd_time.text = "2026-12-14  %s:00" % t_str
		if GameState.weight_sensory > 0.22 and randf() < GameState.weight_sensory * 0.04:
			_single_phantom.visible = true
			_single_phantom.position = Vector2(randf_range(20.0, maxf(_single_tex.size.x - 80.0, 120.0)), randf_range(30.0, maxf(_single_tex.size.y - 140.0, 80.0)))
		elif randf() < 0.15:
			_single_phantom.visible = false
