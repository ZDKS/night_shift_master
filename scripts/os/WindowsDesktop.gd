class_name WindowsDesktop
extends Control
## 高保真 Windows 10 办公电脑桌面（经典深海蓝壁纸、透明桌面图标、真实任务栏与开始菜单、微信/CCTV/HIS/BAS/CMD 多窗口）

signal exit_computer_requested
signal open_clue_manager_requested
signal notifications_changed(wechat_unread: int, cctv_alerts: int)

const WIN10_WALLPAPER_SHADER := preload("res://assets/shaders/win10_wallpaper.gdshader")

var _window_layer: Control
var _start_menu: PanelContainer
var _taskbar_apps_row: HBoxContainer
var _tray_time_lbl: Label
var _tray_date_lbl: Label
var _tray_power_lbl: Label

var _windows: Dictionary = {}        # app_id -> WinWindow
var _taskbar_btns: Dictionary = {}   # app_id -> Button
var _icon_badges: Dictionary = {}    # app_id -> Label

var app_wechat: AppWeChat
var app_cctv: AppCCTV
var app_his: AppHIS

var _btn_fire_door: CheckButton
var _btn_corridor_light: CheckButton
var _access_log: Label
var _sniffer_output: RichTextLabel

var _wechat_unread: int = 0
var _cctv_alerts: int = 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_desktop_shell()
	_create_all_windows()
	_build_start_menu()

	EventBus.active_anomalies_changed.connect(_on_anomalies_changed)
	EventBus.resources_updated.connect(_refresh_tray)
	EventBus.shift_time_updated.connect(func(_m, _f): _refresh_tray())

	_on_anomalies_changed(EventDirector.active_anomalies)
	_refresh_tray()
	open_app("cctv")

func _build_desktop_shell() -> void:
	# 1. Windows 10 经典 Hero Blue 深海蓝光束壁纸
	var wp := ColorRect.new()
	wp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var wp_mat := ShaderMaterial.new()
	wp_mat.shader = WIN10_WALLPAPER_SHADER
	wp.material = wp_mat
	wp.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and _start_menu != null:
			_start_menu.visible = false
	)
	add_child(wp)

	# 2. 真实 Windows 桌面透明图标区（左侧一列）
	var icon_margin := MarginContainer.new()
	icon_margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	icon_margin.offset_right = 128
	icon_margin.offset_bottom = -48
	icon_margin.add_theme_constant_override("margin_left", 14)
	icon_margin.add_theme_constant_override("margin_top", 16)
	add_child(icon_margin)

	var icon_vbox := VBoxContainer.new()
	icon_vbox.add_theme_constant_override("separation", 12)
	icon_margin.add_child(icon_vbox)

	_add_desktop_icon(icon_vbox, "wechat", "💬", "微信", Color(0.03, 0.76, 0.38, 1.0), Color(1, 1, 1, 1))
	_add_desktop_icon(icon_vbox, "cctv", "📹", "iVMS-4200\n监控客户端", Color(0.09, 0.44, 0.84, 1.0), Color(1, 1, 1, 1))
	_add_desktop_icon(icon_vbox, "his", "✚", "医院 HIS\n管理系统", Color(0.96, 0.98, 1.0, 1.0), Color(0.84, 0.14, 0.18, 1.0))
	_add_desktop_icon(icon_vbox, "access", "⚡", "楼宇门禁\n配电中控", Color(0.92, 0.64, 0.10, 1.0), Color(1, 1, 1, 1))
	_add_desktop_icon(icon_vbox, "sniffer", "C:\\>", "NetSniffer\n_v1.4.exe", Color(0.08, 0.08, 0.08, 1.0), Color(0.86, 0.90, 0.86, 1.0))
	_add_desktop_icon(icon_vbox, "clues", "📁", "夜班档案\n与线索图谱", Color(0.96, 0.78, 0.24, 1.0), Color(0.32, 0.22, 0.04, 1.0))

	# 3. 浮动窗口层
	_window_layer = Control.new()
	_window_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window_layer.offset_bottom = -44
	_window_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_window_layer)

	# 4. 经典 44px Windows 10 底部任务栏 (#141619)
	var taskbar := PanelContainer.new()
	taskbar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	taskbar.offset_top = -44
	var tb_st := StyleBoxFlat.new()
	tb_st.bg_color = Color(0.078, 0.086, 0.098, 0.98)
	tb_st.border_width_top = 1
	tb_st.border_color = Color(0.20, 0.22, 0.25, 0.85)
	tb_st.content_margin_left = 0
	tb_st.content_margin_right = 10
	tb_st.content_margin_top = 0
	tb_st.content_margin_bottom = 0
	taskbar.add_theme_stylebox_override("panel", tb_st)
	add_child(taskbar)

	var tb_row := HBoxContainer.new()
	tb_row.add_theme_constant_override("separation", 4)
	taskbar.add_child(tb_row)

	# Windows 开始徽标按钮
	var btn_start := Button.new()
	btn_start.text = "⊞"
	btn_start.custom_minimum_size = Vector2(48, 44)
	btn_start.focus_mode = Control.FOCUS_NONE
	btn_start.add_theme_font_size_override("font_size", 20)
	btn_start.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	btn_start.add_theme_color_override("font_hover_color", Color(0.32, 0.76, 1.0, 1.0))
	var st_empty := StyleBoxFlat.new()
	st_empty.bg_color = Color(0, 0, 0, 0)
	var st_hov := StyleBoxFlat.new()
	st_hov.bg_color = Color(1, 1, 1, 0.12)
	btn_start.add_theme_stylebox_override("normal", st_empty)
	btn_start.add_theme_stylebox_override("hover", st_hov)
	btn_start.pressed.connect(func():
		if _start_menu != null:
			_start_menu.visible = not _start_menu.visible
			_start_menu.move_to_front()
	)
	tb_row.add_child(btn_start)

	# 经典 Windows 10 白色搜索框（装饰+代入感）
	var search_box := PanelContainer.new()
	search_box.custom_minimum_size = Vector2(220, 32)
	search_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb_st := StyleBoxFlat.new()
	sb_st.bg_color = Color(0.95, 0.96, 0.97, 0.96)
	sb_st.border_width_left = 1
	sb_st.border_width_top = 1
	sb_st.border_width_right = 1
	sb_st.border_width_bottom = 1
	sb_st.border_color = Color(0.75, 0.78, 0.82, 1.0)
	sb_st.content_margin_left = 10
	search_box.add_theme_stylebox_override("panel", sb_st)
	tb_row.add_child(search_box)

	var sb_lbl := Label.new()
	sb_lbl.text = "🔍  在这里输入你要搜索的内容"
	sb_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sb_lbl.add_theme_font_size_override("font_size", 12)
	sb_lbl.add_theme_color_override("font_color", Color(0.42, 0.44, 0.48, 1.0))
	search_box.add_child(sb_lbl)

	# 快捷离开电脑按钮
	var btn_leave := Button.new()
	btn_leave.text = "↩ 离开电脑 [ESC]"
	btn_leave.custom_minimum_size = Vector2(142, 34)
	btn_leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_leave.focus_mode = Control.FOCUS_NONE
	btn_leave.add_theme_font_size_override("font_size", 12)
	btn_leave.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 1.0))
	var lv_st := StyleBoxFlat.new()
	lv_st.bg_color = Color(0.08, 0.44, 0.78, 0.92)
	lv_st.set_corner_radius_all(3)
	btn_leave.add_theme_stylebox_override("normal", lv_st)
	btn_leave.pressed.connect(func(): exit_computer_requested.emit())
	tb_row.add_child(btn_leave)

	# 中间已打开应用标签栏
	_taskbar_apps_row = HBoxContainer.new()
	_taskbar_apps_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_taskbar_apps_row.add_theme_constant_override("separation", 4)
	tb_row.add_child(_taskbar_apps_row)

	# 右侧真实 Windows 10 系统托盘
	var tray := HBoxContainer.new()
	tray.add_theme_constant_override("separation", 10)
	tb_row.add_child(tray)

	_tray_power_lbl = Label.new()
	_tray_power_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tray_power_lbl.add_theme_font_size_override("font_size", 12)
	_tray_power_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.92, 0.92))
	_tray_power_lbl.text = "⚡20/100"
	tray.add_child(_tray_power_lbl)

	for ic in ["^", "🔊", "🌐", "中"]:
		var il := Label.new()
		il.text = ic
		il.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		il.add_theme_font_size_override("font_size", 12)
		il.add_theme_color_override("font_color", Color(0.88, 0.90, 0.92, 0.92))
		tray.add_child(il)

	var clock_v := VBoxContainer.new()
	clock_v.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_v.add_theme_constant_override("separation", 0)
	tray.add_child(clock_v)

	_tray_time_lbl = Label.new()
	_tray_time_lbl.text = "00:00"
	_tray_time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tray_time_lbl.add_theme_font_size_override("font_size", 12)
	_tray_time_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	clock_v.add_child(_tray_time_lbl)

	_tray_date_lbl = Label.new()
	_tray_date_lbl.text = "2026/12/14"
	_tray_date_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tray_date_lbl.add_theme_font_size_override("font_size", 11)
	_tray_date_lbl.add_theme_color_override("font_color", Color(0.82, 0.85, 0.88, 0.92))
	clock_v.add_child(_tray_date_lbl)

	var notif_ic := Label.new()
	notif_ic.text = "🗯"
	notif_ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notif_ic.add_theme_font_size_override("font_size", 14)
	notif_ic.add_theme_color_override("font_color", Color(0.88, 0.90, 0.92, 0.92))
	tray.add_child(notif_ic)

func _build_start_menu() -> void:
	_start_menu = PanelContainer.new()
	_start_menu.visible = false
	_start_menu.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_start_menu.offset_left = 0
	_start_menu.offset_top = -384
	_start_menu.offset_right = 290
	_start_menu.offset_bottom = -44
	var sm_st := StyleBoxFlat.new()
	sm_st.bg_color = Color(0.11, 0.125, 0.145, 0.98)
	sm_st.border_width_top = 1
	sm_st.border_width_right = 1
	sm_st.border_color = Color(0.28, 0.32, 0.38, 1.0)
	sm_st.shadow_color = Color(0, 0, 0, 0.55)
	sm_st.shadow_size = 16
	sm_st.content_margin_left = 14
	sm_st.content_margin_right = 14
	sm_st.content_margin_top = 14
	sm_st.content_margin_bottom = 14
	_start_menu.add_theme_stylebox_override("panel", sm_st)
	add_child(_start_menu)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_start_menu.add_child(v)

	var u_lbl := Label.new()
	u_lbl.text = "👤  林深（保安室工作站 01）"
	u_lbl.add_theme_font_size_override("font_size", 14)
	u_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 1.0))
	v.add_child(u_lbl)

	v.add_child(HSeparator.new())

	for item in [
		["💬  微信 (WeChat)", "wechat"],
		["📹  iVMS-4200 监控客户端", "cctv"],
		["✚   医院内部管理系统 HIS", "his"],
		["⚡  楼宇门禁配电中控", "access"],
		["C:\\> NetSniffer_v1.4.exe", "sniffer"],
		["📁  夜班线索与人物图谱", "clues"]
	]:
		var b := Button.new()
		b.text = item[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 34)
		b.focus_mode = Control.FOCUS_NONE
		var aid: String = item[1]
		b.pressed.connect(func():
			_start_menu.visible = false
			if aid == "clues":
				open_clue_manager_requested.emit()
			else:
				open_app(aid)
		)
		v.add_child(b)

	v.add_child(HSeparator.new())

	var btn_power := Button.new()
	btn_power.text = "⏻  离开电脑（返回保安室工作台）"
	btn_power.custom_minimum_size = Vector2(0, 38)
	btn_power.pressed.connect(func():
		_start_menu.visible = false
		exit_computer_requested.emit()
	)
	v.add_child(btn_power)

func _add_desktop_icon(parent: Control, app_id: String, glyph: String, label_text: String, icon_bg: Color, icon_fg: Color) -> void:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(96, 88)
	parent.add_child(holder)

	var btn := Button.new()
	btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.focus_mode = Control.FOCUS_NONE
	var st_norm := StyleBoxFlat.new()
	st_norm.bg_color = Color(0, 0, 0, 0)
	var st_hov := StyleBoxFlat.new()
	st_hov.bg_color = Color(1.0, 1.0, 1.0, 0.16)
	st_hov.border_width_left = 1
	st_hov.border_width_top = 1
	st_hov.border_width_right = 1
	st_hov.border_width_bottom = 1
	st_hov.border_color = Color(0.70, 0.88, 1.0, 0.55)
	st_hov.set_corner_radius_all(3)
	btn.add_theme_stylebox_override("normal", st_norm)
	btn.add_theme_stylebox_override("hover", st_hov)
	btn.add_theme_stylebox_override("pressed", st_hov)
	btn.pressed.connect(func():
		if _start_menu != null:
			_start_menu.visible = false
		if app_id == "clues":
			open_clue_manager_requested.emit()
		else:
			open_app(app_id)
	)
	holder.add_child(btn)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(vb)

	var icon_box := PanelContainer.new()
	icon_box.custom_minimum_size = Vector2(44, 42)
	icon_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ib_st := StyleBoxFlat.new()
	ib_st.bg_color = icon_bg
	ib_st.set_corner_radius_all(8)
	ib_st.shadow_color = Color(0, 0, 0, 0.35)
	ib_st.shadow_size = 5
	icon_box.add_theme_stylebox_override("panel", ib_st)
	vb.add_child(icon_box)

	var gl := Label.new()
	gl.text = glyph
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gl.add_theme_font_size_override("font_size", 18 if glyph.length() > 2 else 21)
	gl.add_theme_color_override("font_color", icon_fg)
	gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(gl)

	var lb := Label.new()
	lb.text = label_text
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.add_theme_font_size_override("font_size", 12)
	lb.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.98))
	lb.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	lb.add_theme_constant_override("shadow_offset_x", 1)
	lb.add_theme_constant_override("shadow_offset_y", 1)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lb)

	# 右上角红点角标
	var red_badge := Label.new()
	red_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	red_badge.offset_left = -28
	red_badge.offset_top = 2
	red_badge.offset_right = -6
	red_badge.offset_bottom = 22
	red_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	red_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	red_badge.add_theme_font_size_override("font_size", 11)
	red_badge.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	var rb_st := StyleBoxFlat.new()
	rb_st.bg_color = Color(0.94, 0.18, 0.20, 1.0)
	rb_st.set_corner_radius_all(9)
	red_badge.add_theme_stylebox_override("normal", rb_st)
	red_badge.visible = false
	red_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(red_badge)
	_icon_badges[app_id] = red_badge

func _create_all_windows() -> void:
	# 1. iVMS-4200 监控客户端（深灰工业风）
	var w_cctv := _register_window("cctv", "📹 iVMS-4200 安防监控客户端 — 市立中心医院 NVR-01", "nvr_dark", Vector2(1280, 740), Vector2(148, 22))
	app_cctv = AppCCTV.new()
	app_cctv.open_his_for_anomaly.connect(func(aid: String):
		open_app("his")
		app_his.focus_anomaly(aid)
	)
	w_cctv.content_host.add_child(app_cctv)

	# 2. PC 微信（经典三栏浅灰白 + #95ec69 绿气泡）
	var w_wechat := _register_window("wechat", "微信", "wechat", Vector2(880, 620), Vector2(240, 60))
	app_wechat = AppWeChat.new()
	app_wechat.unread_count_changed.connect(func(cnt: int):
		_wechat_unread = cnt
		_update_badges()
	)
	w_wechat.content_host.add_child(app_wechat)

	# 3. 医院 HIS 内部管理系统（纯白底 + 医疗蓝顶栏）
	var w_his := _register_window("his", "市立中心医院信息管理系统 HIS v3.2", "win_light", Vector2(1080, 680), Vector2(190, 42))
	app_his = AppHIS.new()
	w_his.content_host.add_child(app_his)

	# 4. 楼宇门禁配电中控（白底 Windows 办公工具窗）
	var w_access := _register_window("access", "楼宇自控 BAS — 门禁与应急配电中控", "win_light", Vector2(540, 320), Vector2(400, 160))
	var acc_pad := MarginContainer.new()
	acc_pad.add_theme_constant_override("margin_left", 18)
	acc_pad.add_theme_constant_override("margin_right", 18)
	acc_pad.add_theme_constant_override("margin_top", 16)
	acc_pad.add_theme_constant_override("margin_bottom", 16)
	w_access.content_host.add_child(acc_pad)

	var acc_box := VBoxContainer.new()
	acc_box.add_theme_constant_override("separation", 14)
	acc_pad.add_child(acc_box)

	var acc_info := Label.new()
	acc_info.text = "医院楼宇自控开关：远程锁死防火门与强光照明会增加实时配电负载，请勿超过本夜电力上限。"
	acc_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	acc_info.add_theme_color_override("font_color", Color(0.18, 0.22, 0.28, 1.0))
	acc_box.add_child(acc_info)

	_btn_fire_door = CheckButton.new()
	_btn_fire_door.text = "锁死 B1 / 一楼 防火门（+25 电力负载）"
	_btn_fire_door.add_theme_color_override("font_color", Color(0.10, 0.12, 0.16, 1.0))
	_btn_fire_door.toggled.connect(func(on): _toggle_power_device(_btn_fire_door, on, 25, "防火门"))
	acc_box.add_child(_btn_fire_door)

	_btn_corridor_light = CheckButton.new()
	_btn_corridor_light.text = "开启急诊通道应急强光（+15 电力负载）"
	_btn_corridor_light.add_theme_color_override("font_color", Color(0.10, 0.12, 0.16, 1.0))
	_btn_corridor_light.toggled.connect(func(on): _toggle_power_device(_btn_corridor_light, on, 15, "急诊通道应急强光"))
	acc_box.add_child(_btn_corridor_light)

	_access_log = Label.new()
	_access_log.text = "当前状态：门禁与配电线路运行正常。"
	_access_log.add_theme_color_override("font_color", Color(0.08, 0.48, 0.26, 1.0))
	acc_box.add_child(_access_log)

	# 5. NetSniffer_v1.4（真实 Windows CMD 命令提示符黑框）
	var w_sniff := _register_window("sniffer", "C:\\Users\\ChenMo\\Tools\\NetSniffer_v1.4.exe", "cmd_black", Vector2(720, 460), Vector2(320, 110))
	var sn_pad := MarginContainer.new()
	sn_pad.add_theme_constant_override("margin_left", 12)
	sn_pad.add_theme_constant_override("margin_right", 12)
	sn_pad.add_theme_constant_override("margin_top", 10)
	sn_pad.add_theme_constant_override("margin_bottom", 10)
	w_sniff.content_host.add_child(sn_pad)

	var sn_box := VBoxContainer.new()
	sn_box.add_theme_constant_override("separation", 8)
	sn_pad.add_child(sn_box)

	var btn_sniff := Button.new()
	btn_sniff.text = "执行命令：NetSniffer_v1.4.exe --scan-encrypted"
	btn_sniff.custom_minimum_size = Vector2(340, 32)
	btn_sniff.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn_sniff.pressed.connect(_on_sniff_pressed)
	sn_box.add_child(btn_sniff)

	_sniffer_output = RichTextLabel.new()
	_sniffer_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sniffer_output.add_theme_font_size_override("normal_font_size", 14)
	_sniffer_output.add_theme_color_override("default_color", Color(0.84, 0.86, 0.84, 1.0))
	var cmd_st := StyleBoxFlat.new()
	cmd_st.bg_color = Color(0.047, 0.047, 0.047, 1.0)
	_sniffer_output.add_theme_stylebox_override("normal", cmd_st)
	_sniffer_output.text = "Microsoft Windows [版本 10.0.19045.4529]\n(c) Microsoft Corporation。保留所有权利。\n\nC:\\Users\\ChenMo\\Tools> NetSniffer_v1.4.exe --ready\n[INFO] 正在监听院内局域网加密流量，点击上方按钮执行扫描..."
	sn_box.add_child(_sniffer_output)

func _register_window(app_id: String, title_text: String, style_mode: String, sz: Vector2, pos: Vector2) -> WinWindow:
	var w := WinWindow.new()
	w.setup(app_id, title_text, style_mode, sz, pos)
	w.visible = false
	w.window_closed.connect(func(_id): _refresh_taskbar())
	w.window_minimized.connect(func(_id): _refresh_taskbar())
	w.window_focused.connect(func(_id): _refresh_taskbar())
	_window_layer.add_child(w)
	_windows[app_id] = w

	var short_names := {
		"cctv": "📹 iVMS 监控",
		"wechat": "💬 微信",
		"his": "✚ 医院 HIS",
		"access": "⚡ 门禁配电",
		"sniffer": "C:\\> NetSniffer"
	}
	var tb_btn := Button.new()
	tb_btn.text = short_names.get(app_id, title_text)
	tb_btn.custom_minimum_size = Vector2(138, 44)
	tb_btn.focus_mode = Control.FOCUS_NONE
	tb_btn.add_theme_font_size_override("font_size", 13)
	tb_btn.pressed.connect(func():
		if _start_menu != null:
			_start_menu.visible = false
		if w.visible:
			w.move_to_front()
		else:
			open_app(app_id)
	)
	_taskbar_apps_row.add_child(tb_btn)
	_taskbar_btns[app_id] = tb_btn
	return w

func open_app(app_id: String) -> void:
	if not _windows.has(app_id):
		return
	var w: WinWindow = _windows[app_id]
	w.visible = true
	w.move_to_front()
	_refresh_taskbar()

func receive_story_event(event_data: Dictionary) -> void:
	if app_wechat != null:
		app_wechat.receive_story_event(event_data)

func _on_anomalies_changed(active_list: Array) -> void:
	_cctv_alerts = active_list.size()
	_update_badges()
	_refresh_tray()

func _update_badges() -> void:
	if _icon_badges.has("wechat"):
		_icon_badges["wechat"].visible = _wechat_unread > 0
		_icon_badges["wechat"].text = str(_wechat_unread)
	if _icon_badges.has("cctv"):
		_icon_badges["cctv"].visible = _cctv_alerts > 0
		_icon_badges["cctv"].text = str(_cctv_alerts)
	if _taskbar_btns.has("wechat"):
		_taskbar_btns["wechat"].text = "💬 微信 (%d)" % _wechat_unread if _wechat_unread > 0 else "💬 微信"
	if _taskbar_btns.has("cctv"):
		_taskbar_btns["cctv"].text = "📹 监控 (%d告警)" % _cctv_alerts if _cctv_alerts > 0 else "📹 iVMS 监控"
	_refresh_taskbar()
	notifications_changed.emit(_wechat_unread, _cctv_alerts)

func _refresh_taskbar() -> void:
	for aid in _taskbar_btns:
		var btn: Button = _taskbar_btns[aid]
		var w: WinWindow = _windows[aid]
		var st := StyleBoxFlat.new()
		if aid == "wechat" and _wechat_unread > 0 and not w.visible:
			# 经典 Windows 任务栏新消息橙色高亮闪烁感
			st.bg_color = Color(0.84, 0.42, 0.08, 0.92)
			st.border_width_bottom = 3
			st.border_color = Color(1.0, 0.72, 0.24, 1.0)
		elif w.visible:
			st.bg_color = Color(1.0, 1.0, 1.0, 0.14)
			st.border_width_bottom = 3
			st.border_color = Color(0.24, 0.68, 1.0, 1.0)
		else:
			st.bg_color = Color(0, 0, 0, 0)
			st.border_width_bottom = 0
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_color_override("font_color", Color(1, 1, 1, 1) if w.visible or (aid == "wechat" and _wechat_unread > 0) else Color(0.75, 0.78, 0.82, 0.9))

func _refresh_tray() -> void:
	if _tray_time_lbl != null:
		_tray_time_lbl.text = GameState.get_formatted_time()
	if _tray_power_lbl != null:
		_tray_power_lbl.text = "⚡%d/%d" % [GameState.power_load, GameState.power_limit]

func _toggle_power_device(btn: CheckButton, enabled: bool, load_cost: int, device_name: String) -> void:
	var delta := load_cost if enabled else -load_cost
	if not GameState.adjust_power_load(delta):
		btn.set_pressed_no_signal(false)
		_access_log.text = "配电过载警告：无法开启 %s！" % device_name
		_access_log.add_theme_color_override("font_color", Color(0.84, 0.18, 0.18, 1.0))
		return
	_access_log.text = "%s 已%s。" % [device_name, "开启" if enabled else "关闭"]
	_access_log.add_theme_color_override("font_color", Color(0.08, 0.48, 0.26, 1.0))
	_refresh_tray()

func _on_sniff_pressed() -> void:
	var unlocked_id := GameState.unlock_next_clue_in_tier("A1")
	if unlocked_id.is_empty():
		unlocked_id = GameState.unlock_next_clue_in_tier("A2")
	if unlocked_id.is_empty():
		_sniffer_output.append_text("\nC:\\Users\\ChenMo\\Tools> [DONE] 当前阶段 A1/A2 加密残片已全部归档。")
	else:
		var cl := DataManager.get_clue(unlocked_id)
		_sniffer_output.append_text("\nC:\\Users\\ChenMo\\Tools> [CAPTURED] 解锁加密线索 [%s] %s" % [unlocked_id, str(cl.get("title", ""))])
