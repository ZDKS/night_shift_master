class_name BoothView
extends Control
## 无框全景 2.5D 保安室工作台（仿《请出示证件》空间构图）：
## - 左上 2/3：物理百叶窗与传递窗（悬停微微摇动 + 边缘高亮；拉开后在窗槽浮现工牌/热饮交互）
## - 左下 2/3：无缝衔接的实木桌面区（所有功能以实体「资料文件夹」平铺呈现，悬停微浮 + 边缘高亮）
## - 右下 1/3：摆放在桌右的实体电脑显示器（屏幕实时显示 Win10 缩略画面，悬停高亮脉冲，点击进入电脑）

signal enter_computer_requested
signal open_clue_manager_requested

const TEX_WIN_CLOSED: Texture2D = preload("res://assets/ui/bg_window_closed.jpg")
const TEX_WIN_OPEN: Texture2D = preload("res://assets/ui/bg_window_open.jpg")
const TEX_DESK_BG: Texture2D = preload("res://assets/ui/bg_physical_desk.jpg")
const WIN10_WP_SHADER := preload("res://assets/shaders/win10_wallpaper.gdshader")
const CRT_SHADER := preload("res://assets/shaders/cctv_crt.gdshader")

var _blinds_open: bool = false
var _supply_taken_this_night: bool = false
var _replied_family_this_night: bool = false

# 百叶窗交互控件
var _blinds_area: Control
var _blinds_tex: TextureRect
var _blinds_glow: Panel
var _blinds_hint: Label
var _sill_actions: HBoxContainer
var _blinds_sway_tween: Tween

# 桌面文件夹状态标签
var _desk_feedback: RichTextLabel
var _breaker_sub: Label
var _phone_sub: Label
var _archive_sub: Label
var _manual_modal: PanelContainer
var _badge_modal: PanelContainer

# 右下角实体显示器控件
var _monitor_wrap: Control
var _monitor_glow: Panel
var _pc_wechat_lbl: Label
var _pc_cctv_lbl: Label
var _pc_clock_lbl: Label
var _monitor_hover_tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_seamless_booth()

	EventBus.night_completed.connect(func(_n):
		_supply_taken_this_night = false
		_replied_family_this_night = false
		_refresh_folder_badges()
	)
	EventBus.resources_updated.connect(_refresh_folder_badges)
	EventBus.shift_time_updated.connect(func(_m, f):
		if _pc_clock_lbl != null:
			_pc_clock_lbl.text = f
	)
	_apply_blinds_state(false)
	_refresh_folder_badges()

func update_pc_notifications(wechat_unread: int, cctv_alerts: int) -> void:
	if _pc_wechat_lbl != null:
		if wechat_unread > 0:
			_pc_wechat_lbl.text = "💬 微信 (%d 条新消息)" % wechat_unread
			_pc_wechat_lbl.add_theme_color_override("font_color", Color(0.58, 0.96, 0.48, 1.0))
		else:
			_pc_wechat_lbl.text = "💬 微信 · 在线"
			_pc_wechat_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.96, 0.85))
	if _pc_cctv_lbl != null:
		if cctv_alerts > 0:
			_pc_cctv_lbl.text = "🔴 监控告警：%d 路异常" % cctv_alerts
			_pc_cctv_lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.42, 1.0))
		else:
			_pc_cctv_lbl.text = "📹 iVMS-4200 · 6路正常"
			_pc_cctv_lbl.add_theme_color_override("font_color", Color(0.76, 0.90, 0.98, 0.9))

func toggle_blinds_shortcut() -> void:
	_on_toggle_blinds()

func _build_seamless_booth() -> void:
	# 1. 全屏保安室暗调墙面与台面无缝底色
	var wall_bg := ColorRect.new()
	wall_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wall_bg.color = Color(0.055, 0.062, 0.070, 1.0)
	add_child(wall_bg)

	# 2. 下半部全宽无缝实木桌面背景（从 y=48% 延伸到底部 100%，左侧放文件夹，右侧摆电脑显示器）
	var desk_bg := TextureRect.new()
	desk_bg.anchor_left = 0.0
	desk_bg.anchor_top = 0.47
	desk_bg.anchor_right = 1.0
	desk_bg.anchor_bottom = 1.0
	desk_bg.texture = TEX_DESK_BG
	desk_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	desk_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(desk_bg)

	# 桌面柔和暖暗影过渡，让文件夹与显示器清晰突出
	var desk_shade := ColorRect.new()
	desk_shade.anchor_left = 0.0
	desk_shade.anchor_top = 0.47
	desk_shade.anchor_right = 1.0
	desk_shade.anchor_bottom = 1.0
	desk_shade.color = Color(0.04, 0.03, 0.02, 0.46)
	add_child(desk_shade)

	# 墙面与桌面衔接处的自然阴影线（无生硬方框，仅 6px 柔和过渡）
	var seam_shadow := ColorRect.new()
	seam_shadow.anchor_left = 0.0
	seam_shadow.anchor_top = 0.47
	seam_shadow.anchor_right = 1.0
	seam_shadow.anchor_bottom = 0.47
	seam_shadow.offset_top = -4
	seam_shadow.offset_bottom = 4
	seam_shadow.color = Color(0.01, 0.012, 0.015, 0.72)
	add_child(seam_shadow)

	# 3. 上方靠左 2/3：百叶窗与物理传递窗区
	_build_upper_left_blinds()

	# 4. 上方靠右 1/3：保安室墙面自然留白（挂墙电子铭牌/值班贴士，极低调）
	_build_upper_right_wall_detail()

	# 5. 下方靠左 2/3：桌面实体资料文件夹工作区
	_build_lower_left_desk_folders()

	# 6. 下方靠右 1/3：实体电脑显示器互动区
	_build_lower_right_monitor()

	# 7. 桌面展开检视弹窗（纸质红批条例 & 实体工牌）
	_build_manual_modal()
	_build_badge_modal()

func _build_upper_left_blinds() -> void:
	_blinds_area = Control.new()
	_blinds_area.anchor_left = 0.0
	_blinds_area.anchor_top = 0.0
	_blinds_area.anchor_right = 0.667
	_blinds_area.anchor_bottom = 0.47
	_blinds_area.clip_contents = true
	_blinds_area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_blinds_area)

	_blinds_tex = TextureRect.new()
	_blinds_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blinds_tex.offset_left = -12
	_blinds_tex.offset_right = 12
	_blinds_tex.offset_top = -8
	_blinds_tex.offset_bottom = 8
	_blinds_tex.texture = TEX_WIN_CLOSED
	_blinds_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blinds_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_blinds_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blinds_area.add_child(_blinds_tex)

	# 悬停时的柔和高亮边缘（默认完全透明不可见，无框感！）
	_blinds_glow = Panel.new()
	_blinds_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blinds_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g_st := StyleBoxFlat.new()
	g_st.bg_color = Color(0.32, 0.88, 0.84, 0.05)
	g_st.border_width_left = 3
	g_st.border_width_top = 3
	g_st.border_width_right = 3
	g_st.border_width_bottom = 3
	g_st.border_color = Color(0.42, 0.94, 0.90, 0.95)
	g_st.shadow_color = Color(0.30, 0.90, 0.85, 0.35)
	g_st.shadow_size = 14
	_blinds_glow.add_theme_stylebox_override("panel", g_st)
	_blinds_glow.modulate.a = 0.0
	_blinds_area.add_child(_blinds_glow)

	# 悬停浮现的极简文字提示（默认隐藏）
	_blinds_hint = Label.new()
	_blinds_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_blinds_hint.offset_left = 18
	_blinds_hint.offset_top = 14
	_blinds_hint.text = "点击拉开百叶窗"
	_blinds_hint.add_theme_font_size_override("font_size", 14)
	_blinds_hint.add_theme_color_override("font_color", Color(0.95, 1.0, 0.99, 1.0))
	var h_st := StyleBoxFlat.new()
	h_st.bg_color = Color(0.02, 0.05, 0.07, 0.78)
	h_st.set_corner_radius_all(4)
	h_st.content_margin_left = 10
	h_st.content_margin_right = 10
	h_st.content_margin_top = 5
	h_st.content_margin_bottom = 5
	_blinds_hint.add_theme_stylebox_override("normal", h_st)
	_blinds_hint.modulate.a = 0.0
	_blinds_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blinds_area.add_child(_blinds_hint)

	# 窗台不锈钢传递槽交互物（仅百叶窗拉开后浮现，平时不出现多余按钮！）
	_sill_actions = HBoxContainer.new()
	_sill_actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_sill_actions.offset_left = -350
	_sill_actions.offset_right = -18
	_sill_actions.offset_top = -50
	_sill_actions.offset_bottom = -10
	_sill_actions.alignment = BoxContainer.ALIGNMENT_END
	_sill_actions.add_theme_constant_override("separation", 12)
	_sill_actions.visible = false
	_blinds_area.add_child(_sill_actions)

	var b_badge := _make_sill_chip("🪪 核验窗外纸质工牌")
	b_badge.pressed.connect(_on_inspect_badge)
	_sill_actions.add_child(b_badge)

	var b_supply := _make_sill_chip("☕ 领取窗台热饮补给")
	b_supply.pressed.connect(_on_take_supply)
	_sill_actions.add_child(b_supply)

	# 鼠标悬停：百叶窗微微摇动 + 边缘高亮
	_blinds_area.mouse_entered.connect(_on_blinds_hover_enter)
	_blinds_area.mouse_exited.connect(_on_blinds_hover_exit)
	_blinds_area.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_on_toggle_blinds()
	)

func _make_sill_chip(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(156, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.95, 0.99, 0.99, 1.0))
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.14, 0.18, 0.88)
	st.border_width_left = 1
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.border_color = Color(0.38, 0.90, 0.86, 0.85)
	st.set_corner_radius_all(4)
	b.add_theme_stylebox_override("normal", st)
	return b

func _on_blinds_hover_enter() -> void:
	if _blinds_sway_tween != null and _blinds_sway_tween.is_valid():
		_blinds_sway_tween.kill()
	_blinds_sway_tween = create_tween()
	_blinds_sway_tween.set_parallel(true)
	_blinds_sway_tween.tween_property(_blinds_glow, "modulate:a", 1.0, 0.18)
	_blinds_sway_tween.tween_property(_blinds_hint, "modulate:a", 1.0, 0.18)
	# 百叶窗微微摇动反馈
	var sway := create_tween()
	sway.tween_property(_blinds_tex, "offset_left", -6.0, 0.08).set_trans(Tween.TRANS_SINE)
	sway.tween_property(_blinds_tex, "offset_left", -17.0, 0.11).set_trans(Tween.TRANS_SINE)
	sway.tween_property(_blinds_tex, "offset_left", -9.0, 0.09).set_trans(Tween.TRANS_SINE)
	sway.tween_property(_blinds_tex, "offset_left", -12.0, 0.08).set_trans(Tween.TRANS_SINE)

func _on_blinds_hover_exit() -> void:
	if _blinds_sway_tween != null and _blinds_sway_tween.is_valid():
		_blinds_sway_tween.kill()
	_blinds_sway_tween = create_tween()
	_blinds_sway_tween.set_parallel(true)
	_blinds_sway_tween.tween_property(_blinds_glow, "modulate:a", 0.0, 0.20)
	_blinds_sway_tween.tween_property(_blinds_hint, "modulate:a", 0.0, 0.20)

func _build_upper_right_wall_detail() -> void:
	# 右上 1/3 自然墙面（挂着一张低调的值班铭牌与应急提示贴纸，不加方框）
	var wall_area := MarginContainer.new()
	wall_area.anchor_left = 0.667
	wall_area.anchor_top = 0.0
	wall_area.anchor_right = 1.0
	wall_area.anchor_bottom = 0.47
	wall_area.add_theme_constant_override("margin_left", 28)
	wall_area.add_theme_constant_override("margin_right", 28)
	wall_area.add_theme_constant_override("margin_top", 28)
	wall_area.add_theme_constant_override("margin_bottom", 20)
	add_child(wall_area)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	wall_area.add_child(v)

	# 墙上医院值班室门牌
	var plaque := PanelContainer.new()
	var p_st := StyleBoxFlat.new()
	p_st.bg_color = Color(0.08, 0.10, 0.12, 0.85)
	p_st.border_width_left = 3
	p_st.border_color = Color(0.24, 0.62, 0.66, 0.75)
	p_st.content_margin_left = 14
	p_st.content_margin_right = 14
	p_st.content_margin_top = 10
	p_st.content_margin_bottom = 10
	plaque.add_theme_stylebox_override("panel", p_st)
	v.add_child(plaque)

	var pl_lbl := Label.new()
	pl_lbl.text = "市立中心医院 · 夜间安保值班室\n值守原则：电脑可被干扰，桌面实体永为真"
	pl_lbl.add_theme_font_size_override("font_size", 14)
	pl_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.86, 0.88))
	plaque.add_child(pl_lbl)

	# 贴在墙上的泛黄便利贴
	var sticky := Label.new()
	sticky.text = "📌 前任陈默留字：\n1. 移到百叶窗可开关查看走廊\n2. 桌面文件夹随时翻阅核对\n3. 点击右下方显示器进入电脑\n4. B2 异常别直接点 HIS 上报！"
	sticky.add_theme_font_size_override("font_size", 13)
	sticky.add_theme_color_override("font_color", Color(0.22, 0.18, 0.08, 0.95))
	var sn_st := StyleBoxFlat.new()
	sn_st.bg_color = Color(0.94, 0.86, 0.50, 0.92)
	sn_st.content_margin_left = 14
	sn_st.content_margin_right = 14
	sn_st.content_margin_top = 10
	sn_st.content_margin_bottom = 10
	sn_st.set_corner_radius_all(2)
	sn_st.shadow_color = Color(0, 0, 0, 0.45)
	sn_st.shadow_size = 10
	sticky.add_theme_stylebox_override("normal", sn_st)
	v.add_child(sticky)

func _build_lower_left_desk_folders() -> void:
	# 下方靠左 2/3：实木桌面区，仅保留「线索与人物档案夹」，以贴图风格散乱摆放在桌上
	var desk_area := Control.new()
	desk_area.anchor_left = 0.0
	desk_area.anchor_top = 0.47
	desk_area.anchor_right = 0.667
	desk_area.anchor_bottom = 1.0
	add_child(desk_area)

	# 散落在桌面上的「线索与人物档案夹」（贴图风格 + 自然斜放角度）
	var f_arch := _create_textured_desk_folder(
		desk_area,
		Vector2(95.0, 44.0),
		Vector2(290.0, 210.0),
		-7.5,
		"机密归档 · 图谱",
		"线索与人物档案夹",
		"已留底 %d 条 | 已上报 %d 条\n点击打开线索·人物图谱" % [GameState.archived_anomalies.size(), GameState.reported_anomalies.size()],
		func(): open_clue_manager_requested.emit()
	)
	_archive_sub = f_arch["sub"]

	# 底部极简透明纸条反馈（无硬边框）
	_desk_feedback = RichTextLabel.new()
	_desk_feedback.anchor_left = 0.0
	_desk_feedback.anchor_top = 1.0
	_desk_feedback.anchor_right = 1.0
	_desk_feedback.anchor_bottom = 1.0
	_desk_feedback.offset_left = 28.0
	_desk_feedback.offset_right = -22.0
	_desk_feedback.offset_top = -56.0
	_desk_feedback.offset_bottom = -14.0
	_desk_feedback.bbcode_enabled = true
	_desk_feedback.add_theme_font_size_override("normal_font_size", 14)
	var fb_st := StyleBoxFlat.new()
	fb_st.bg_color = Color(0.02, 0.025, 0.03, 0.68)
	fb_st.set_corner_radius_all(4)
	fb_st.content_margin_left = 12
	fb_st.content_margin_right = 12
	fb_st.content_margin_top = 8
	fb_st.content_margin_bottom = 8
	_desk_feedback.add_theme_stylebox_override("normal", fb_st)
	_desk_feedback.text = "暖黄台灯照亮了实木桌面。桌面上散放着线索与人物档案夹，点击即可翻阅。"
	desk_area.add_child(_desk_feedback)

func _create_folder_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var tab_h := 26
	var tab_w := int(w * 0.44)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4096

	# 绘制带纸张纹理与边缘磨损的牛皮纸文件夹贴图
	for y in range(h):
		for x in range(w):
			var in_tab := (y < tab_h and x >= 10 and x < 10 + tab_w)
			var in_body := (y >= tab_h - 4 and y < h - 8 and x >= 6 and x < w - 8)
			if not in_tab and not in_body:
				# 柔和投影
				var shadow_body := (y >= tab_h and y < h - 2 and x >= 10 and x < w - 2)
				if shadow_body:
					img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.28))
				continue

			var grain := rng.randf_range(-0.035, 0.035)
			var base := Color(0.82, 0.72, 0.54, 1.0) if in_body else Color(0.74, 0.63, 0.45, 1.0)
			# 折痕与边缘暗角
			var edge_dist := mini(mini(x - 6, w - 9 - x), mini(y - (tab_h - 4), h - 9 - y))
			var edge_dark := -0.08 if edge_dist < 3 else 0.0
			var crease := -0.05 if (in_body and absi(y - (tab_h + 12)) <= 1) else 0.0

			var r := clampf(base.r + grain + edge_dark + crease, 0.0, 1.0)
			var g := clampf(base.g + grain + edge_dark + crease, 0.0, 1.0)
			var b := clampf(base.b + grain + edge_dark + crease, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, 1.0))

	# 红色「机密」印章框线
	var sx := w - 82
	var sy := tab_h + 16
	var sw := 58
	var sh := 24
	var stamp_col := Color(0.72, 0.14, 0.14, 0.78)
	for x in range(sx, sx + sw):
		img.set_pixel(x, sy, stamp_col)
		img.set_pixel(x, sy + sh, stamp_col)
	for y in range(sy, sy + sh + 1):
		img.set_pixel(sx, y, stamp_col)
		img.set_pixel(sx + sw - 1, y, stamp_col)

	return ImageTexture.create_from_image(img)

func _create_textured_desk_folder(parent: Control, pos: Vector2, sz: Vector2, rot_deg: float, tab_text: String, title_text: String, sub_text: String, on_click: Callable) -> Dictionary:
	var slot := Control.new()
	slot.position = pos
	slot.size = sz
	slot.pivot_offset = sz * 0.5
	slot.rotation_degrees = rot_deg
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(slot)

	var tex_rect := TextureRect.new()
	tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tex_rect.texture = _create_folder_texture(int(sz.x), int(sz.y))
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(tex_rect)

	# 标签页文字
	var tab_lbl := Label.new()
	tab_lbl.position = Vector2(18, 4)
	tab_lbl.text = tab_text
	tab_lbl.add_theme_font_size_override("font_size", 11)
	tab_lbl.add_theme_color_override("font_color", Color(0.18, 0.12, 0.08, 0.92))
	tab_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(tab_lbl)

	# 印章文字
	var stamp_lbl := Label.new()
	stamp_lbl.position = Vector2(sz.x - 76, 44)
	stamp_lbl.text = "机密"
	stamp_lbl.add_theme_font_size_override("font_size", 12)
	stamp_lbl.add_theme_color_override("font_color", Color(0.72, 0.14, 0.14, 0.85))
	stamp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(stamp_lbl)

	# 封面标题与副标题
	var title_l := Label.new()
	title_l.position = Vector2(22, 52)
	title_l.size = Vector2(sz.x - 44, 30)
	title_l.text = title_text
	title_l.add_theme_font_size_override("font_size", 18)
	title_l.add_theme_color_override("font_color", Color(0.16, 0.11, 0.08, 1.0))
	title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(title_l)

	var sub_l := Label.new()
	sub_l.position = Vector2(22, 92)
	sub_l.size = Vector2(sz.x - 44, 90)
	sub_l.text = sub_text
	sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_l.add_theme_font_size_override("font_size", 13)
	sub_l.add_theme_color_override("font_color", Color(0.24, 0.18, 0.13, 0.88))
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(sub_l)

	var base_y := pos.y
	slot.mouse_entered.connect(func():
		var tw := create_tween()
		tw.tween_property(slot, "position:y", base_y - 8.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(slot, "scale", Vector2(1.03, 1.03), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tex_rect.modulate = Color(1.08, 1.06, 1.02, 1.0)
	)
	slot.mouse_exited.connect(func():
		var tw := create_tween()
		tw.tween_property(slot, "position:y", base_y, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(slot, "scale", Vector2(1.0, 1.0), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tex_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
	)
	slot.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			on_click.call()
	)

	return {"folder": slot, "sub": sub_l}

func _build_lower_right_monitor() -> void:
	# 下方靠右 1/3：摆放在桌面右侧的实体显示器互动区（无外部方框）
	var area := MarginContainer.new()
	area.anchor_left = 0.667
	area.anchor_top = 0.44
	area.anchor_right = 1.0
	area.anchor_bottom = 1.0
	area.add_theme_constant_override("margin_left", 16)
	area.add_theme_constant_override("margin_right", 24)
	area.add_theme_constant_override("margin_top", 10)
	area.add_theme_constant_override("margin_bottom", 14)
	add_child(area)

	_monitor_wrap = Control.new()
	_monitor_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_monitor_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_monitor_wrap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	area.add_child(_monitor_wrap)

	var mon_v := VBoxContainer.new()
	mon_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mon_v.add_theme_constant_override("separation", 0)
	mon_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_monitor_wrap.add_child(mon_v)

	# 1. 显示器塑料外壳机身
	var bezel := PanelContainer.new()
	bezel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bz_st := StyleBoxFlat.new()
	bz_st.bg_color = Color(0.11, 0.12, 0.135, 1.0)
	bz_st.border_width_left = 3
	bz_st.border_width_top = 3
	bz_st.border_width_right = 3
	bz_st.border_width_bottom = 4
	bz_st.border_color = Color(0.22, 0.25, 0.29, 1.0)
	bz_st.set_corner_radius_all(8)
	bz_st.shadow_color = Color(0, 0, 0, 0.65)
	bz_st.shadow_size = 18
	bz_st.content_margin_left = 12
	bz_st.content_margin_right = 12
	bz_st.content_margin_top = 12
	bz_st.content_margin_bottom = 10
	bezel.add_theme_stylebox_override("panel", bz_st)
	mon_v.add_child(bezel)

	var bz_v := VBoxContainer.new()
	bz_v.add_theme_constant_override("separation", 6)
	bz_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bezel.add_child(bz_v)

	# 显示器屏幕（实时显示 Windows 10 蓝海桌面微缩界面）
	var screen := Control.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.clip_contents = true
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bz_v.add_child(screen)

	var mini_wp := ColorRect.new()
	mini_wp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var wp_mat := ShaderMaterial.new()
	wp_mat.shader = WIN10_WP_SHADER
	mini_wp.material = wp_mat
	mini_wp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(mini_wp)

	# 屏幕微缩内容：左上桌面小图标 + 实时监控与微信提醒 + 底部迷你 Win10 任务栏
	var sc_margin := MarginContainer.new()
	sc_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc_margin.offset_bottom = -24
	sc_margin.add_theme_constant_override("margin_left", 14)
	sc_margin.add_theme_constant_override("margin_right", 14)
	sc_margin.add_theme_constant_override("margin_top", 12)
	sc_margin.add_theme_constant_override("margin_bottom", 8)
	sc_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(sc_margin)

	var sc_v := VBoxContainer.new()
	sc_v.add_theme_constant_override("separation", 8)
	sc_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc_margin.add_child(sc_v)

	var mini_icons := Label.new()
	mini_icons.text = "💬 微信     📹 监控     ✚ HIS     ⚡ 门禁"
	mini_icons.add_theme_font_size_override("font_size", 12)
	mini_icons.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.92))
	mini_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc_v.add_child(mini_icons)

	# 居中迷你实时状态卡片
	var status_card := PanelContainer.new()
	status_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	status_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stc := StyleBoxFlat.new()
	stc.bg_color = Color(0.05, 0.08, 0.12, 0.72)
	stc.set_corner_radius_all(4)
	stc.content_margin_left = 12
	stc.content_margin_right = 12
	stc.content_margin_top = 8
	stc.content_margin_bottom = 8
	status_card.add_theme_stylebox_override("panel", stc)
	sc_v.add_child(status_card)

	var stc_v := VBoxContainer.new()
	stc_v.alignment = BoxContainer.ALIGNMENT_CENTER
	stc_v.add_theme_constant_override("separation", 6)
	stc_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_card.add_child(stc_v)

	_pc_cctv_lbl = Label.new()
	_pc_cctv_lbl.text = "📹 iVMS-4200 · 6路正常"
	_pc_cctv_lbl.add_theme_font_size_override("font_size", 14)
	_pc_cctv_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stc_v.add_child(_pc_cctv_lbl)

	_pc_wechat_lbl = Label.new()
	_pc_wechat_lbl.text = "💬 微信 · 在线"
	_pc_wechat_lbl.add_theme_font_size_override("font_size", 14)
	_pc_wechat_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stc_v.add_child(_pc_wechat_lbl)

	var enter_tip := Label.new()
	enter_tip.text = "点击显示器进入 Windows 屏幕  [1]"
	enter_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enter_tip.add_theme_font_size_override("font_size", 12)
	enter_tip.add_theme_color_override("font_color", Color(0.62, 0.88, 1.0, 0.92))
	enter_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc_v.add_child(enter_tip)

	# 迷你 Win10 任务栏
	var mini_tb := PanelContainer.new()
	mini_tb.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	mini_tb.offset_top = -24
	mini_tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mtb_st := StyleBoxFlat.new()
	mtb_st.bg_color = Color(0.08, 0.09, 0.10, 0.96)
	mtb_st.content_margin_left = 8
	mtb_st.content_margin_right = 8
	mini_tb.add_theme_stylebox_override("panel", mtb_st)
	screen.add_child(mini_tb)

	var mtb_row := HBoxContainer.new()
	mtb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_tb.add_child(mtb_row)

	var m_start := Label.new()
	m_start.text = "⊞  Windows 10"
	m_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_start.add_theme_font_size_override("font_size", 11)
	m_start.add_theme_color_override("font_color", Color(0.86, 0.92, 0.96, 0.9))
	m_start.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mtb_row.add_child(m_start)

	_pc_clock_lbl = Label.new()
	_pc_clock_lbl.text = "00:00"
	_pc_clock_lbl.add_theme_font_size_override("font_size", 11)
	_pc_clock_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 0.95))
	_pc_clock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mtb_row.add_child(_pc_clock_lbl)

	# 显示器底框品牌与电源绿灯
	var chin := HBoxContainer.new()
	chin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bz_v.add_child(chin)

	var brand := Label.new()
	brand.text = "HOSP-DISPLAY"
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brand.add_theme_font_size_override("font_size", 10)
	brand.add_theme_color_override("font_color", Color(0.50, 0.54, 0.58, 0.8))
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chin.add_child(brand)

	var pwr := Label.new()
	pwr.text = "●"
	pwr.add_theme_font_size_override("font_size", 11)
	pwr.add_theme_color_override("font_color", Color(0.24, 0.95, 0.44, 1.0))
	pwr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chin.add_child(pwr)

	# 2. 显示器金属颈部与底座
	var neck_center := CenterContainer.new()
	neck_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mon_v.add_child(neck_center)

	var stand_v := VBoxContainer.new()
	stand_v.add_theme_constant_override("separation", 0)
	stand_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	neck_center.add_child(stand_v)

	var neck := ColorRect.new()
	neck.custom_minimum_size = Vector2(56, 22)
	neck.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	neck.color = Color(0.14, 0.15, 0.17, 1.0)
	neck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand_v.add_child(neck)

	var base := Panel.new()
	base.custom_minimum_size = Vector2(180, 12)
	base.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var base_st := StyleBoxFlat.new()
	base_st.bg_color = Color(0.16, 0.18, 0.20, 1.0)
	base_st.corner_radius_top_left = 6
	base_st.corner_radius_top_right = 6
	base_st.shadow_color = Color(0, 0, 0, 0.6)
	base_st.shadow_size = 8
	base.add_theme_stylebox_override("panel", base_st)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand_v.add_child(base)

	# 悬停高亮发光边缘层（默认透明）
	_monitor_glow = Panel.new()
	_monitor_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_monitor_glow.offset_bottom = -34
	_monitor_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mg_st := StyleBoxFlat.new()
	mg_st.bg_color = Color(0.24, 0.72, 1.0, 0.06)
	mg_st.border_width_left = 3
	mg_st.border_width_top = 3
	mg_st.border_width_right = 3
	mg_st.border_width_bottom = 3
	mg_st.border_color = Color(0.36, 0.84, 1.0, 0.96)
	mg_st.set_corner_radius_all(8)
	mg_st.shadow_color = Color(0.24, 0.78, 1.0, 0.45)
	mg_st.shadow_size = 20
	_monitor_glow.add_theme_stylebox_override("panel", mg_st)
	_monitor_glow.modulate.a = 0.0
	_monitor_wrap.add_child(_monitor_glow)

	_monitor_wrap.mouse_entered.connect(func():
		if _monitor_hover_tween != null and _monitor_hover_tween.is_valid():
			_monitor_hover_tween.kill()
		_monitor_hover_tween = create_tween()
		_monitor_hover_tween.set_parallel(true)
		_monitor_hover_tween.tween_property(_monitor_glow, "modulate:a", 1.0, 0.16)
		_monitor_hover_tween.tween_property(mon_v, "offset_top", -5.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_monitor_hover_tween.tween_property(mon_v, "offset_bottom", -5.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	_monitor_wrap.mouse_exited.connect(func():
		if _monitor_hover_tween != null and _monitor_hover_tween.is_valid():
			_monitor_hover_tween.kill()
		_monitor_hover_tween = create_tween()
		_monitor_hover_tween.set_parallel(true)
		_monitor_hover_tween.tween_property(_monitor_glow, "modulate:a", 0.0, 0.18)
		_monitor_hover_tween.tween_property(mon_v, "offset_top", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_monitor_hover_tween.tween_property(mon_v, "offset_bottom", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	_monitor_wrap.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			enter_computer_requested.emit()
	)

func _build_manual_modal() -> void:
	_manual_modal = PanelContainer.new()
	_manual_modal.visible = false
	_manual_modal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_manual_modal.custom_minimum_size = Vector2(720, 480)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.94, 0.90, 0.80, 0.98)
	st.border_width_left = 6
	st.border_width_top = 2
	st.border_width_right = 2
	st.border_width_bottom = 3
	st.border_color = Color(0.55, 0.38, 0.22, 1.0)
	st.set_corner_radius_all(4)
	st.shadow_color = Color(0, 0, 0, 0.72)
	st.shadow_size = 24
	st.content_margin_left = 28
	st.content_margin_right = 28
	st.content_margin_top = 22
	st.content_margin_bottom = 22
	_manual_modal.add_theme_stylebox_override("panel", st)
	add_child(_manual_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_manual_modal.add_child(v)

	var h := HBoxContainer.new()
	v.add_child(h)

	var t := Label.new()
	t.text = "《纸质版夜班值守条例》（含前任红笔批注）"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color(0.18, 0.14, 0.10, 1.0))
	h.add_child(t)

	var close_b := Button.new()
	close_b.text = "合上卷宗 ✕"
	close_b.pressed.connect(func(): _manual_modal.visible = false)
	h.add_child(close_b)

	var body := RichTextLabel.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.bbcode_enabled = true
	body.add_theme_font_size_override("normal_font_size", 17)
	body.add_theme_color_override("default_color", Color(0.16, 0.12, 0.08, 1.0))
	var b_st := StyleBoxFlat.new()
	b_st.bg_color = Color(0.97, 0.94, 0.86, 0.85)
	b_st.content_margin_left = 14
	b_st.content_margin_right = 14
	b_st.content_margin_top = 12
	b_st.content_margin_bottom = 12
	body.add_theme_stylebox_override("normal", b_st)
	body.text = "1. 夜班时间为 00:00 至 06:00，所有电子异常须与 HIS 病历及正式文件交叉核对。\n\n2. [color=#b91c1c][b]【红笔批注】电脑屏幕出现文字重影或被篡改时，一切以本纸质条例与物理桌面实体为最终基准！[/b][/color]\n\n3. 发现普通医疗危重异常请通过 HIS 正式上报；[color=#b91c1c][b]【红笔批注】B2 地下室相关异常千万别盲目上报给院长，先留底归档！[/b][/color]\n\n4. 遇到工牌底色非浅蓝、无凹凸钢印，或 CCTV 双机位同时出现同一名医护，切勿开门，立即锁死防火门！"
	v.add_child(body)

func _build_badge_modal() -> void:
	_badge_modal = PanelContainer.new()
	_badge_modal.visible = false
	_badge_modal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_badge_modal.custom_minimum_size = Vector2(540, 320)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.92, 0.94, 0.96, 0.98)
	st.border_width_left = 3
	st.border_width_top = 8
	st.border_width_right = 3
	st.border_width_bottom = 3
	st.border_color = Color(0.16, 0.44, 0.68, 1.0)
	st.set_corner_radius_all(8)
	st.shadow_color = Color(0, 0, 0, 0.72)
	st.shadow_size = 24
	st.content_margin_left = 24
	st.content_margin_right = 24
	st.content_margin_top = 18
	st.content_margin_bottom = 18
	_badge_modal.add_theme_stylebox_override("panel", st)
	add_child(_badge_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_badge_modal.add_child(v)

	var h := HBoxContainer.new()
	v.add_child(h)

	var t := Label.new()
	t.text = "市立中心医院 · 实体纸质工作牌核验"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("font_size", 19)
	t.add_theme_color_override("font_color", Color(0.10, 0.24, 0.40, 1.0))
	h.add_child(t)

	var close_b := Button.new()
	close_b.text = "放回档案袋 ✕"
	close_b.pressed.connect(func(): _badge_modal.visible = false)
	h.add_child(close_b)

	var card_row := HBoxContainer.new()
	card_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_row.add_theme_constant_override("separation", 18)
	v.add_child(card_row)

	var photo := PanelContainer.new()
	photo.custom_minimum_size = Vector2(130, 165)
	var p_st := StyleBoxFlat.new()
	p_st.bg_color = Color(0.62, 0.84, 0.96, 1.0)
	p_st.border_width_left = 2
	p_st.border_width_top = 2
	p_st.border_width_right = 2
	p_st.border_width_bottom = 2
	p_st.border_color = Color(0.32, 0.48, 0.62, 1.0)
	photo.add_theme_stylebox_override("panel", p_st)
	card_row.add_child(photo)

	var p_lbl := Label.new()
	p_lbl.text = "👤\n浅蓝底色\n[钢印清晰]"
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p_lbl.add_theme_font_size_override("font_size", 16)
	p_lbl.add_theme_color_override("font_color", Color(0.10, 0.22, 0.34, 1.0))
	photo.add_child(p_lbl)

	var detail := Label.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 15)
	detail.add_theme_color_override("font_color", Color(0.14, 0.18, 0.22, 1.0))
	detail.text = "姓名：王思雨（示例核验）\n科室：急诊科 / 1F 配药室\n工号：HOSP-0419\n\n物理检视结论：\n• 照片底色：标准浅蓝（合规）\n• 右下角凹凸钢印：清晰无伪造\n• 实体核验永不受认知幻觉干扰"
	card_row.add_child(detail)

func _apply_blinds_state(animate: bool = true) -> void:
	_blinds_tex.texture = TEX_WIN_OPEN if _blinds_open else TEX_WIN_CLOSED
	_blinds_hint.text = "点击拉下百叶窗" if _blinds_open else "点击拉开百叶窗"
	_sill_actions.visible = _blinds_open
	if animate:
		_blinds_tex.modulate = Color(0.55, 0.65, 0.68, 1.0)
		var tw := create_tween()
		tw.tween_property(_blinds_tex, "modulate", Color(1, 1, 1, 1), 0.22)

func _on_toggle_blinds() -> void:
	_blinds_open = not _blinds_open
	_apply_blinds_state(true)
	if _blinds_open:
		_desk_feedback.text = "[color=#67e8f9]【百叶窗已拉开】[/color] 走廊微弱的冷光照进窗口，可点击窗槽核验纸质工牌或领取热饮补给。"
	else:
		_desk_feedback.text = "[color=#94a3b8]【百叶窗已拉下】[/color] 物理遮蔽生效，阻隔窗外偷窥风险。"

func _on_inspect_badge() -> void:
	if not _blinds_open:
		_desk_feedback.text = "[color=#facc15]【提示】[/color] 请先点击上方百叶窗拉开窗口，再核验传递窗外的纸质工作牌。"
		return
	_badge_modal.visible = true
	_desk_feedback.text = "[color=#4ade80]【纸质工牌核验】[/color] 照片底色为标准浅蓝，凹凸钢印清晰，未发现伪造痕迹。"

func _on_take_supply() -> void:
	if not _blinds_open:
		return
	if _supply_taken_this_night:
		_desk_feedback.text = "[color=#94a3b8]【热饮补给】[/color] 本夜的传递窗夜宵补给已领取。"
		return
	_supply_taken_this_night = true
	GameState.apply_external_energy_reward(20.0, 10.0)
	_desk_feedback.text = "[color=#4ade80]【热饮夜宵补给】[/color] 喝下温热的饮品，精力恢复 +20，永久精力上限提升至 %.0f。" % GameState.energy_max

func _refresh_folder_badges() -> void:
	if _breaker_sub != null:
		_breaker_sub.text = "机械表盘实测：%d / %d\n点击检查保险丝状态" % [GameState.power_load, GameState.power_limit]
	if _phone_sub != null:
		_phone_sub.text = "✓ 本夜亲友消息已回复" if _replied_family_this_night else "🔵 1 条院外亲友未读（+15精力）"
	if _archive_sub != null:
		_archive_sub.text = "已留底 %d 条 | 已上报 %d 条\n点击打开线索·人物图谱" % [GameState.archived_anomalies.size(), GameState.reported_anomalies.size()]
