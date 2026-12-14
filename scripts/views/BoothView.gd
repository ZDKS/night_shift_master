class_name BoothView
extends Control
## 2.5D 分层医院夜班保安室主界面（偏模拟恐怖监控质感）：
## - Layer 1：值班室主体背景（左墙 + 右上规整矩形窗框 + 下方带纵深透视的桌面）
## - Layer 2：右上窗框裁剪区内的医院走廊背景（支持正常开灯 / 断电灭灯状态切换）
## - Layer 3：窗外事件层（预留 NPC 靠窗互动、伪人剪影挂载点）
## - Layer 4：百叶窗组件层（支持平滑升降拉起/放下，拉开后露出窗台递物交互）
## - Layer 5：前景组件层（左侧斜置电脑入口 + 墙面电子台钟/配电盒 + 桌面档案夹/警报灯盒/咖啡杯）

signal enter_computer_requested
signal open_clue_manager_requested

# 未来生成贴图后直接放入以下路径即可自动替换占位图
const PATH_BOOTH_BG := "res://assets/ui/booth_v2_bg.jpg"
const PATH_CORRIDOR_ON := "res://assets/ui/booth_v2_corridor.jpg"
const PATH_CORRIDOR_OFF := "res://assets/ui/booth_v2_corridor_dark.jpg"
const PATH_BLINDS_TEX := "res://assets/ui/booth_v2_blinds.jpg"
const PATH_MONITOR_TEX := "res://assets/ui/booth_v2_monitor.png"

const CRT_SHADER := preload("res://assets/shaders/cctv_crt.gdshader")

var _blinds_open: bool = false
var _corridor_power_out: bool = false
var _supply_taken_this_night: bool = false

# 窗框裁剪区与内部图层
var _window_clip: Control
var _corridor_tex: TextureRect
var _corridor_placeholder: Control
var _corridor_dark_overlay: ColorRect
var _corridor_event_layer: Control
var _blinds_panel: Control
var _blinds_tex_rect: TextureRect
var _blinds_glow: Panel
var _blinds_hint: Label
var _sill_actions: HBoxContainer
var _blinds_tween: Tween

# 左侧斜置电脑入口
var _monitor_wrap: Control
var _monitor_glow: Panel
var _pc_wechat_lbl: Label
var _pc_cctv_lbl: Label
var _pc_clock_lbl: Label
var _monitor_hover_tween: Tween

# 融入场景的墙面/桌面拟物化设备
var _wall_clock_time: Label
var _wall_clock_night: Label
var _power_box_val: Label
var _power_box_bar: ProgressBar
var _power_led: ColorRect
var _alarm_leds: Array[ColorRect] = []
var _alarm_status_lbl: Label
var _coffee_status_lbl: Label
var _coffee_fill_bar: ProgressBar

# 桌面文件夹与弹窗
var _desk_feedback: RichTextLabel
var _archive_sub: Label
var _manual_modal: PanelContainer
var _badge_modal: PanelContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_layered_booth()

	EventBus.night_completed.connect(func(_n):
		_supply_taken_this_night = false
		_refresh_scene_devices()
	)
	EventBus.resources_updated.connect(_refresh_scene_devices)
	EventBus.shift_time_updated.connect(func(_m, formatted: String):
		if _wall_clock_time != null:
			_wall_clock_time.text = formatted
		if _pc_clock_lbl != null:
			_pc_clock_lbl.text = formatted
	)

	_apply_blinds_state(false)
	_refresh_scene_devices()

# ==============================================================================
# 外部接口（兼容 SecurityRoom.gd + 预留后期走廊/断电演出接口）
# ==============================================================================

func update_pc_notifications(wechat_unread: int, cctv_alerts: int) -> void:
	if _pc_wechat_lbl != null:
		if wechat_unread > 0:
			_pc_wechat_lbl.text = "● 微信 (%d 条新消息)" % wechat_unread
			_pc_wechat_lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 0.56, 1.0))
		else:
			_pc_wechat_lbl.text = "○ 微信 · 待机"
			_pc_wechat_lbl.add_theme_color_override("font_color", Color(0.58, 0.74, 0.74, 0.85))
	if _pc_cctv_lbl != null:
		if cctv_alerts > 0:
			_pc_cctv_lbl.text = "▲ 监控告警：%d 路异常" % cctv_alerts
			_pc_cctv_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36, 1.0))
		else:
			_pc_cctv_lbl.text = "▪ CCTV · 6路在线"
			_pc_cctv_lbl.add_theme_color_override("font_color", Color(0.54, 0.82, 0.80, 0.9))

func toggle_blinds_shortcut() -> void:
	_on_toggle_blinds()

## 切换窗外医院走廊断电状态（灯灭/应急红暗光）
func set_corridor_power_out(is_out: bool) -> void:
	_corridor_power_out = is_out
	if _corridor_dark_overlay != null:
		var tw := create_tween()
		tw.tween_property(_corridor_dark_overlay, "color",
			Color(0.06, 0.01, 0.01, 0.82) if is_out else Color(0.0, 0.0, 0.0, 0.0), 0.35)
	if is_out and ResourceLoader.exists(PATH_CORRIDOR_OFF):
		_corridor_tex.texture = load(PATH_CORRIDOR_OFF)
	elif not is_out and ResourceLoader.exists(PATH_CORRIDOR_ON):
		_corridor_tex.texture = load(PATH_CORRIDOR_ON)

## 在窗外走廊事件层显示 NPC / 伪人贴图（后期剧情/异常直接调用）
func set_corridor_entity(tex: Texture2D, entity_hint: String = "") -> void:
	clear_corridor_entity()
	if tex == null or _corridor_event_layer == null:
		return
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corridor_event_layer.add_child(tr)
	if not entity_hint.is_empty() and _desk_feedback != null:
		_desk_feedback.text = "[color=#f87171]【窗外动静】[/color] %s" % entity_hint

func clear_corridor_entity() -> void:
	if _corridor_event_layer == null:
		return
	for c in _corridor_event_layer.get_children():
		c.queue_free()

# ==============================================================================
# 5 层主体构建
# ==============================================================================

func _build_layered_booth() -> void:
	# Layer 1：值班室主体背景（墙面 + 右上窗框 + 下方带纵深桌面）
	_build_layer1_room_background()

	# Layer 2~4：右上医院走廊窗口（严格矩形裁剪：走廊 -> 窗外事件 -> 百叶窗）
	_build_window_layers()

	# Layer 5A：墙面拟物化设备（左上电子台钟 + 中左配电盒）
	_build_wall_devices()

	# Layer 5B：左侧斜置电脑入口（占左宽 ~30%，偏左斜置透视）
	_build_left_slanted_monitor()

	# Layer 5C：右侧/中下桌面道具区（档案夹 + 警报指示灯盒 + 咖啡杯 + 底部反馈条）
	_build_desk_props()

	# 弹窗（纸质条例 & 工牌核验）
	_build_manual_modal()
	_build_badge_modal()

func _build_layer1_room_background() -> void:
	if ResourceLoader.exists(PATH_BOOTH_BG):
		var bg := TextureRect.new()
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.texture = load(PATH_BOOTH_BG)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		add_child(bg)
		return

	# --- 占位背景（模拟恐怖阴冷医院值班室质感，等贴图生成后自动替换） ---
	# 1. 上半部斑驳青灰医院墙面
	var wall := ColorRect.new()
	wall.anchor_left = 0.0
	wall.anchor_top = 0.0
	wall.anchor_right = 1.0
	wall.anchor_bottom = 0.56
	wall.color = Color(0.085, 0.105, 0.102, 1.0)
	add_child(wall)

	# 墙面踢脚/暗影过渡带
	var wall_stain := ColorRect.new()
	wall_stain.anchor_left = 0.0
	wall_stain.anchor_top = 0.48
	wall_stain.anchor_right = 1.0
	wall_stain.anchor_bottom = 0.56
	wall_stain.color = Color(0.04, 0.052, 0.050, 0.78)
	add_child(wall_stain)

	# 2. 下半部带纵深感的值班桌面（y=56%~100%）
	var desk_top := ColorRect.new()
	desk_top.anchor_left = 0.0
	desk_top.anchor_top = 0.56
	desk_top.anchor_right = 1.0
	desk_top.anchor_bottom = 1.0
	desk_top.color = Color(0.078, 0.068, 0.060, 1.0)
	add_child(desk_top)

	# 桌面远端台沿（增加 2.5D 纵深层次）
	var desk_edge := ColorRect.new()
	desk_edge.anchor_left = 0.0
	desk_edge.anchor_top = 0.56
	desk_edge.anchor_right = 1.0
	desk_edge.anchor_bottom = 0.56
	desk_edge.offset_top = -3
	desk_edge.offset_bottom = 5
	desk_edge.color = Color(0.14, 0.125, 0.11, 0.9)
	add_child(desk_edge)

	# 桌面冷绿环境反光（来自窗外荧光灯与左侧电脑）
	var desk_vignette := ColorRect.new()
	desk_vignette.anchor_left = 0.0
	desk_vignette.anchor_top = 0.56
	desk_vignette.anchor_right = 1.0
	desk_vignette.anchor_bottom = 1.0
	desk_vignette.color = Color(0.02, 0.04, 0.04, 0.32)
	add_child(desk_vignette)

func _build_window_layers() -> void:
	# 外层细金属窗框（宽大近景观察窗：x=36%~96%, y=2%~76%，左侧边框可由斜置电脑遮挡）
	var frame := Panel.new()
	frame.anchor_left = 0.36
	frame.anchor_top = 0.02
	frame.anchor_right = 0.96
	frame.anchor_bottom = 0.76
	var f_st := StyleBoxFlat.new()
	f_st.bg_color = Color(0.015, 0.02, 0.022, 1.0)
	f_st.border_width_left = 2
	f_st.border_width_top = 2
	f_st.border_width_right = 2
	f_st.border_width_bottom = 4
	f_st.border_color = Color(0.10, 0.13, 0.14, 0.92)
	frame.add_theme_stylebox_override("panel", f_st)
	add_child(frame)

	# 严格裁剪的窗口内部区域
	_window_clip = Control.new()
	_window_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window_clip.offset_left = 2
	_window_clip.offset_top = 2
	_window_clip.offset_right = -2
	_window_clip.offset_bottom = -4
	_window_clip.clip_contents = true
	_window_clip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	frame.add_child(_window_clip)

	# --- Layer 2：医院走廊背景 ---
	_corridor_tex = TextureRect.new()
	_corridor_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_corridor_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_corridor_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_corridor_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_clip.add_child(_corridor_tex)

	if ResourceLoader.exists(PATH_CORRIDOR_ON):
		_corridor_tex.texture = load(PATH_CORRIDOR_ON)
	else:
		_build_corridor_placeholder()

	# 走廊断电暗影遮罩
	_corridor_dark_overlay = ColorRect.new()
	_corridor_dark_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_corridor_dark_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	_corridor_dark_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_clip.add_child(_corridor_dark_overlay)

	# --- Layer 3：窗外事件层（NPC / 伪人） ---
	_corridor_event_layer = Control.new()
	_corridor_event_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_corridor_event_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_clip.add_child(_corridor_event_layer)

	# 微微发冷的玻璃反光层
	var glass := ColorRect.new()
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.color = Color(0.35, 0.58, 0.56, 0.07)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_clip.add_child(glass)

	# --- Layer 4：可升降百叶窗组件 ---
	_blinds_panel = Control.new()
	_blinds_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blinds_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_clip.add_child(_blinds_panel)

	_blinds_tex_rect = TextureRect.new()
	_blinds_tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blinds_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blinds_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_blinds_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blinds_panel.add_child(_blinds_tex_rect)

	if ResourceLoader.exists(PATH_BLINDS_TEX):
		_blinds_tex_rect.texture = load(PATH_BLINDS_TEX)
	else:
		_blinds_tex_rect.texture = _create_placeholder_blinds_texture(512, 288)

	# 悬停高亮边框
	_blinds_glow = Panel.new()
	_blinds_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blinds_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g_st := StyleBoxFlat.new()
	g_st.bg_color = Color(0.28, 0.85, 0.80, 0.05)
	g_st.border_width_left = 3
	g_st.border_width_top = 3
	g_st.border_width_right = 3
	g_st.border_width_bottom = 3
	g_st.border_color = Color(0.38, 0.90, 0.84, 0.90)
	_blinds_glow.add_theme_stylebox_override("panel", g_st)
	_blinds_glow.modulate.a = 0.0
	_window_clip.add_child(_blinds_glow)

	# 悬停提示标签
	_blinds_hint = Label.new()
	_blinds_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_blinds_hint.offset_left = 14
	_blinds_hint.offset_top = 12
	_blinds_hint.text = "点击拉开百叶窗（查看医院走廊）"
	_blinds_hint.add_theme_font_size_override("font_size", 14)
	_blinds_hint.add_theme_color_override("font_color", Color(0.92, 0.98, 0.97, 1.0))
	var h_st := StyleBoxFlat.new()
	h_st.bg_color = Color(0.02, 0.05, 0.06, 0.80)
	h_st.set_corner_radius_all(4)
	h_st.content_margin_left = 10
	h_st.content_margin_right = 10
	h_st.content_margin_top = 4
	h_st.content_margin_bottom = 4
	_blinds_hint.add_theme_stylebox_override("normal", h_st)
	_blinds_hint.modulate.a = 0.0
	_blinds_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_clip.add_child(_blinds_hint)

	# 窗台递物交互按钮（仅拉开百叶窗后显示）
	_sill_actions = HBoxContainer.new()
	_sill_actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_sill_actions.offset_left = -360
	_sill_actions.offset_right = -12
	_sill_actions.offset_top = -46
	_sill_actions.offset_bottom = -8
	_sill_actions.alignment = BoxContainer.ALIGNMENT_END
	_sill_actions.add_theme_constant_override("separation", 10)
	_sill_actions.visible = false
	_window_clip.add_child(_sill_actions)

	var b_badge := _make_sill_chip("🪪 核验窗外工牌")
	b_badge.pressed.connect(_on_inspect_badge)
	_sill_actions.add_child(b_badge)

	var b_supply := _make_sill_chip("☕ 领取窗台热饮")
	b_supply.pressed.connect(_on_take_supply)
	_sill_actions.add_child(b_supply)

	_window_clip.mouse_entered.connect(func():
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_blinds_glow, "modulate:a", 1.0, 0.16)
		tw.tween_property(_blinds_hint, "modulate:a", 1.0, 0.16)
	)
	_window_clip.mouse_exited.connect(func():
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_blinds_glow, "modulate:a", 0.0, 0.18)
		tw.tween_property(_blinds_hint, "modulate:a", 0.0, 0.18)
	)
	_window_clip.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_on_toggle_blinds()
	)

func _build_corridor_placeholder() -> void:
	_corridor_placeholder = Control.new()
	_corridor_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_corridor_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_clip.add_child(_corridor_placeholder)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.095, 0.09, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corridor_placeholder.add_child(bg)

	# 顶部冷白荧光灯管
	var lamp := ColorRect.new()
	lamp.anchor_left = 0.25
	lamp.anchor_top = 0.06
	lamp.anchor_right = 0.75
	lamp.anchor_bottom = 0.11
	lamp.color = Color(0.68, 0.92, 0.86, 0.85)
	lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corridor_placeholder.add_child(lamp)

	var lbl := Label.new()
	lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	lbl.text = "[ 医院内部走廊 · 待替换生成贴图 ]\n（支持后续挂载 NPC 靠窗互动 / 伪人 / 断电灭灯）"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.54, 0.76, 0.72, 0.75))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corridor_placeholder.add_child(lbl)

func _create_placeholder_blinds_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var slat_h := 16
	for y in range(h):
		var local_y := y % slat_h
		var col: Color
		if local_y == 0:
			col = Color(0.02, 0.03, 0.03, 1.0) # 缝隙暗线
		elif local_y == 1:
			col = Color(0.28, 0.44, 0.42, 1.0) # 透出的微弱冷绿走廊光
		else:
			var grad := 1.0 - float(local_y) / float(slat_h) * 0.28
			col = Color(0.22 * grad, 0.25 * grad, 0.245 * grad, 1.0)
		for x in range(w):
			# 两条竖向拉绳
			if absi(x - int(w * 0.18)) <= 1 or absi(x - int(w * 0.82)) <= 1:
				img.set_pixel(x, y, Color(0.10, 0.12, 0.12, 1.0))
			else:
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

# ==============================================================================
# Layer 5A：墙面拟物化设备（左上电子台钟 + 中左配电盒）
# ==============================================================================

func _build_wall_devices() -> void:
	# 1. 左上角：医院值班室 LED 电子挂钟（时间 + 夜数）
	var clock_box := PanelContainer.new()
	clock_box.anchor_left = 0.03
	clock_box.anchor_top = 0.05
	clock_box.anchor_right = 0.21
	clock_box.anchor_bottom = 0.19
	var c_st := StyleBoxFlat.new()
	c_st.bg_color = Color(0.03, 0.04, 0.045, 0.94)
	c_st.border_width_left = 2
	c_st.border_width_top = 2
	c_st.border_width_right = 2
	c_st.border_width_bottom = 2
	c_st.border_color = Color(0.18, 0.26, 0.26, 0.9)
	c_st.set_corner_radius_all(4)
	c_st.content_margin_left = 12
	c_st.content_margin_right = 12
	c_st.content_margin_top = 8
	c_st.content_margin_bottom = 8
	clock_box.add_theme_stylebox_override("panel", c_st)
	add_child(clock_box)

	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 2)
	clock_box.add_child(cv)

	_wall_clock_night = Label.new()
	_wall_clock_night.text = "NIGHT 01 · 医院值班室"
	_wall_clock_night.add_theme_font_size_override("font_size", 12)
	_wall_clock_night.add_theme_color_override("font_color", Color(0.45, 0.72, 0.68, 0.85))
	cv.add_child(_wall_clock_night)

	_wall_clock_time = Label.new()
	_wall_clock_time.text = "00:00"
	_wall_clock_time.add_theme_font_size_override("font_size", 32)
	_wall_clock_time.add_theme_color_override("font_color", Color(0.32, 0.94, 0.78, 1.0))
	cv.add_child(_wall_clock_time)

	# 2. 墙面中左：医院配电盒 / 电力负荷表
	var power_box := PanelContainer.new()
	power_box.anchor_left = 0.23
	power_box.anchor_top = 0.05
	power_box.anchor_right = 0.42
	power_box.anchor_bottom = 0.19
	var p_st := StyleBoxFlat.new()
	p_st.bg_color = Color(0.07, 0.085, 0.085, 0.94)
	p_st.border_width_left = 2
	p_st.border_width_top = 2
	p_st.border_width_right = 2
	p_st.border_width_bottom = 2
	p_st.border_color = Color(0.22, 0.26, 0.26, 0.95)
	p_st.set_corner_radius_all(3)
	p_st.content_margin_left = 12
	p_st.content_margin_right = 12
	p_st.content_margin_top = 8
	p_st.content_margin_bottom = 8
	power_box.add_theme_stylebox_override("panel", p_st)
	add_child(power_box)

	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 6)
	power_box.add_child(pv)

	var p_head := HBoxContainer.new()
	p_head.add_theme_constant_override("separation", 8)
	pv.add_child(p_head)

	_power_led = ColorRect.new()
	_power_led.custom_minimum_size = Vector2(10, 10)
	_power_led.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_power_led.color = Color(0.24, 0.88, 0.60, 1.0)
	p_head.add_child(_power_led)

	var p_title := Label.new()
	p_title.text = "配电箱 · 电力负荷"
	p_title.add_theme_font_size_override("font_size", 13)
	p_title.add_theme_color_override("font_color", Color(0.76, 0.84, 0.82, 0.92))
	p_head.add_child(p_title)

	_power_box_bar = ProgressBar.new()
	_power_box_bar.custom_minimum_size = Vector2(0, 12)
	_power_box_bar.max_value = 100.0
	_power_box_bar.value = 20.0
	_power_box_bar.show_percentage = false
	pv.add_child(_power_box_bar)

	_power_box_val = Label.new()
	_power_box_val.text = "LOAD: 20 / 100 kW"
	_power_box_val.add_theme_font_size_override("font_size", 12)
	_power_box_val.add_theme_color_override("font_color", Color(0.54, 0.78, 0.84, 0.9))
	pv.add_child(_power_box_val)

# ==============================================================================
# Layer 5B：左侧斜置电脑入口（占宽 ~30%，点击进入全屏 WindowsDesktop）
# ==============================================================================

func _build_left_slanted_monitor() -> void:
	_monitor_wrap = Control.new()
	_monitor_wrap.anchor_left = 0.015
	_monitor_wrap.anchor_top = 0.28
	_monitor_wrap.anchor_right = 0.315
	_monitor_wrap.anchor_bottom = 0.88
	_monitor_wrap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_monitor_wrap)

	if ResourceLoader.exists(PATH_MONITOR_TEX):
		var m_tex := TextureRect.new()
		m_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m_tex.texture = load(PATH_MONITOR_TEX)
		m_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		m_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		m_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_monitor_wrap.add_child(m_tex)
	else:
		_build_placeholder_monitor_body()

	# 悬停高亮边框
	_monitor_glow = Panel.new()
	_monitor_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_monitor_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mg := StyleBoxFlat.new()
	mg.bg_color = Color(0.24, 0.86, 0.78, 0.06)
	mg.border_width_left = 2
	mg.border_width_top = 2
	mg.border_width_right = 2
	mg.border_width_bottom = 2
	mg.border_color = Color(0.36, 0.94, 0.86, 0.90)
	mg.set_corner_radius_all(8)
	_monitor_glow.add_theme_stylebox_override("panel", mg)
	_monitor_glow.modulate.a = 0.0
	_monitor_wrap.add_child(_monitor_glow)

	_monitor_wrap.mouse_entered.connect(func():
		if _monitor_hover_tween != null and _monitor_hover_tween.is_valid():
			_monitor_hover_tween.kill()
		_monitor_hover_tween = create_tween().set_parallel(true)
		_monitor_hover_tween.tween_property(_monitor_glow, "modulate:a", 1.0, 0.16)
		_monitor_hover_tween.tween_property(_monitor_wrap, "scale", Vector2(1.02, 1.02), 0.16)
	)
	_monitor_wrap.mouse_exited.connect(func():
		if _monitor_hover_tween != null and _monitor_hover_tween.is_valid():
			_monitor_hover_tween.kill()
		_monitor_hover_tween = create_tween().set_parallel(true)
		_monitor_hover_tween.tween_property(_monitor_glow, "modulate:a", 0.0, 0.18)
		_monitor_hover_tween.tween_property(_monitor_wrap, "scale", Vector2.ONE, 0.18)
	)
	_monitor_wrap.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			enter_computer_requested.emit()
	)

func _build_placeholder_monitor_body() -> void:
	# 模拟复古 CRT 显示器机身（微微斜倾）
	var bezel := PanelContainer.new()
	bezel.anchor_left = 0.04
	bezel.anchor_top = 0.04
	bezel.anchor_right = 0.96
	bezel.anchor_bottom = 0.78
	bezel.rotation_degrees = -2.5
	bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_st := StyleBoxFlat.new()
	b_st.bg_color = Color(0.16, 0.175, 0.17, 1.0)
	b_st.border_width_left = 10
	b_st.border_width_top = 10
	b_st.border_width_right = 14
	b_st.border_width_bottom = 14
	b_st.border_color = Color(0.10, 0.115, 0.115, 1.0)
	b_st.set_corner_radius_all(8)
	b_st.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	b_st.shadow_size = 18
	bezel.add_theme_stylebox_override("panel", b_st)
	_monitor_wrap.add_child(bezel)

	# 屏幕内部
	var screen := PanelContainer.new()
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s_st := StyleBoxFlat.new()
	s_st.bg_color = Color(0.03, 0.09, 0.09, 1.0)
	s_st.content_margin_left = 14
	s_st.content_margin_right = 14
	s_st.content_margin_top = 12
	s_st.content_margin_bottom = 12
	screen.add_theme_stylebox_override("panel", s_st)
	bezel.add_child(screen)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(sv)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(top_row)

	var os_lbl := Label.new()
	os_lbl.text = "SEC-OS // 监控终端"
	os_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	os_lbl.add_theme_font_size_override("font_size", 13)
	os_lbl.add_theme_color_override("font_color", Color(0.36, 0.86, 0.78, 0.9))
	top_row.add_child(os_lbl)

	_pc_clock_lbl = Label.new()
	_pc_clock_lbl.text = "00:00"
	_pc_clock_lbl.add_theme_font_size_override("font_size", 13)
	_pc_clock_lbl.add_theme_color_override("font_color", Color(0.55, 0.88, 0.82, 0.9))
	top_row.add_child(_pc_clock_lbl)

	_pc_cctv_lbl = Label.new()
	_pc_cctv_lbl.text = "▪ CCTV · 6路在线"
	_pc_cctv_lbl.add_theme_font_size_override("font_size", 14)
	_pc_cctv_lbl.add_theme_color_override("font_color", Color(0.54, 0.82, 0.80, 0.9))
	sv.add_child(_pc_cctv_lbl)

	_pc_wechat_lbl = Label.new()
	_pc_wechat_lbl.text = "○ 微信 · 待机"
	_pc_wechat_lbl.add_theme_font_size_override("font_size", 14)
	_pc_wechat_lbl.add_theme_color_override("font_color", Color(0.58, 0.74, 0.74, 0.85))
	sv.add_child(_pc_wechat_lbl)

	var hint := Label.new()
	hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint.text = "[ 点击屏幕进入电脑操作 ]"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.72, 0.96, 0.90, 0.82))
	sv.add_child(hint)

	# 底座
	var stand := ColorRect.new()
	stand.anchor_left = 0.24
	stand.anchor_top = 0.78
	stand.anchor_right = 0.76
	stand.anchor_bottom = 0.89
	stand.color = Color(0.11, 0.12, 0.12, 1.0)
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_monitor_wrap.add_child(stand)

# ==============================================================================
# Layer 5C：右侧/中下桌面道具（档案夹 + 警报指示灯盒 + 咖啡杯 + 反馈条）
# ==============================================================================

func _build_desk_props() -> void:
	var desk_area := Control.new()
	desk_area.anchor_left = 0.33
	desk_area.anchor_top = 0.72
	desk_area.anchor_right = 0.98
	desk_area.anchor_bottom = 0.98
	add_child(desk_area)

	# 1. 散放的「线索与人物档案夹」（中下偏左）
	var folder := PanelContainer.new()
	folder.anchor_left = 0.03
	folder.anchor_top = 0.10
	folder.anchor_right = 0.38
	folder.anchor_bottom = 0.68
	folder.rotation_degrees = -4.5
	folder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var f_st := StyleBoxFlat.new()
	f_st.bg_color = Color(0.68, 0.58, 0.42, 0.96)
	f_st.border_width_left = 2
	f_st.border_width_top = 6
	f_st.border_width_right = 2
	f_st.border_width_bottom = 2
	f_st.border_color = Color(0.46, 0.36, 0.24, 1.0)
	f_st.set_corner_radius_all(3)
	f_st.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	f_st.shadow_size = 14
	f_st.content_margin_left = 14
	f_st.content_margin_right = 14
	f_st.content_margin_top = 12
	f_st.content_margin_bottom = 12
	folder.add_theme_stylebox_override("panel", f_st)
	desk_area.add_child(folder)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 6)
	fv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	folder.add_child(fv)

	var ft := Label.new()
	ft.text = "📁 线索与人物档案夹"
	ft.add_theme_font_size_override("font_size", 17)
	ft.add_theme_color_override("font_color", Color(0.16, 0.12, 0.08, 1.0))
	fv.add_child(ft)

	_archive_sub = Label.new()
	_archive_sub.text = "点击翻阅线索与人物图谱"
	_archive_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_archive_sub.add_theme_font_size_override("font_size", 13)
	_archive_sub.add_theme_color_override("font_color", Color(0.24, 0.18, 0.12, 0.92))
	fv.add_child(_archive_sub)

	folder.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			open_clue_manager_requested.emit()
	)

	# 2. 纸质值守条例入口（中右偏上）
	var manual_btn := Button.new()
	manual_btn.anchor_left = 0.42
	manual_btn.anchor_top = 0.10
	manual_btn.anchor_right = 0.68
	manual_btn.anchor_bottom = 0.36
	manual_btn.text = "📖 纸质夜班值守条例\n（红笔批注基准）"
	manual_btn.focus_mode = Control.FOCUS_NONE
	manual_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	manual_btn.pressed.connect(func(): _manual_modal.visible = true)
	desk_area.add_child(manual_btn)

	# 3. 桌面小型安保警报指示灯盒（误报 / 警戒度 / 防线）
	var alarm_box := PanelContainer.new()
	alarm_box.anchor_left = 0.42
	alarm_box.anchor_top = 0.40
	alarm_box.anchor_right = 0.68
	alarm_box.anchor_bottom = 0.72
	var a_st := StyleBoxFlat.new()
	a_st.bg_color = Color(0.05, 0.06, 0.065, 0.95)
	a_st.border_width_left = 2
	a_st.border_width_top = 2
	a_st.border_width_right = 2
	a_st.border_width_bottom = 2
	a_st.border_color = Color(0.20, 0.24, 0.25, 1.0)
	a_st.set_corner_radius_all(4)
	a_st.content_margin_left = 10
	a_st.content_margin_right = 10
	a_st.content_margin_top = 8
	a_st.content_margin_bottom = 8
	alarm_box.add_theme_stylebox_override("panel", a_st)
	desk_area.add_child(alarm_box)

	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 6)
	alarm_box.add_child(av)

	var led_row := HBoxContainer.new()
	led_row.add_theme_constant_override("separation", 8)
	av.add_child(led_row)

	var led_title := Label.new()
	led_title.text = "误报灯:"
	led_title.add_theme_font_size_override("font_size", 12)
	led_title.add_theme_color_override("font_color", Color(0.72, 0.78, 0.78, 0.9))
	led_row.add_child(led_title)

	_alarm_leds.clear()
	for i in range(3):
		var led := ColorRect.new()
		led.custom_minimum_size = Vector2(14, 14)
		led.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		led.color = Color(0.18, 0.20, 0.20, 1.0)
		led_row.add_child(led)
		_alarm_leds.append(led)

	_alarm_status_lbl = Label.new()
	_alarm_status_lbl.text = "警戒 0% | 防线 100%"
	_alarm_status_lbl.add_theme_font_size_override("font_size", 12)
	_alarm_status_lbl.add_theme_color_override("font_color", Color(0.62, 0.84, 0.80, 0.92))
	av.add_child(_alarm_status_lbl)

	# 4. 右侧：夜班咖啡杯 / 精力状态
	var coffee_box := PanelContainer.new()
	coffee_box.anchor_left = 0.72
	coffee_box.anchor_top = 0.14
	coffee_box.anchor_right = 0.98
	coffee_box.anchor_bottom = 0.72
	var cf_st := StyleBoxFlat.new()
	cf_st.bg_color = Color(0.06, 0.065, 0.062, 0.92)
	cf_st.border_width_left = 2
	cf_st.border_width_top = 2
	cf_st.border_width_right = 2
	cf_st.border_width_bottom = 2
	cf_st.border_color = Color(0.24, 0.28, 0.26, 0.9)
	cf_st.set_corner_radius_all(4)
	cf_st.content_margin_left = 12
	cf_st.content_margin_right = 12
	cf_st.content_margin_top = 10
	cf_st.content_margin_bottom = 10
	coffee_box.add_theme_stylebox_override("panel", cf_st)
	desk_area.add_child(coffee_box)

	var cfv := VBoxContainer.new()
	cfv.alignment = BoxContainer.ALIGNMENT_CENTER
	cfv.add_theme_constant_override("separation", 8)
	coffee_box.add_child(cfv)

	var cf_icon := Label.new()
	cf_icon.text = "☕ 精力 / 咖啡状态"
	cf_icon.add_theme_font_size_override("font_size", 14)
	cf_icon.add_theme_color_override("font_color", Color(0.88, 0.84, 0.72, 0.95))
	cfv.add_child(cf_icon)

	_coffee_fill_bar = ProgressBar.new()
	_coffee_fill_bar.custom_minimum_size = Vector2(0, 14)
	_coffee_fill_bar.max_value = 100.0
	_coffee_fill_bar.value = 100.0
	_coffee_fill_bar.show_percentage = false
	cfv.add_child(_coffee_fill_bar)

	_coffee_status_lbl = Label.new()
	_coffee_status_lbl.text = "【清醒】100/100"
	_coffee_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coffee_status_lbl.add_theme_font_size_override("font_size", 12)
	_coffee_status_lbl.add_theme_color_override("font_color", Color(0.50, 0.90, 0.74, 0.95))
	cfv.add_child(_coffee_status_lbl)

	# 5. 底部极简桌面反馈条
	_desk_feedback = RichTextLabel.new()
	_desk_feedback.anchor_left = 0.03
	_desk_feedback.anchor_top = 0.78
	_desk_feedback.anchor_right = 0.98
	_desk_feedback.anchor_bottom = 0.96
	_desk_feedback.bbcode_enabled = true
	_desk_feedback.add_theme_font_size_override("normal_font_size", 14)
	var fb_st := StyleBoxFlat.new()
	fb_st.bg_color = Color(0.02, 0.03, 0.032, 0.78)
	fb_st.set_corner_radius_all(4)
	fb_st.content_margin_left = 12
	fb_st.content_margin_right = 12
	fb_st.content_margin_top = 8
	fb_st.content_margin_bottom = 8
	_desk_feedback.add_theme_stylebox_override("normal", fb_st)
	_desk_feedback.text = "值班室荧光灯发出微弱嗡鸣。左侧斜放着监控电脑，右上方百叶窗紧闭着。"
	desk_area.add_child(_desk_feedback)

# ==============================================================================
# 交互与状态同步
# ==============================================================================

func _make_sill_chip(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(148, 34)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.95, 0.99, 0.99, 1.0))
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.04, 0.12, 0.14, 0.90)
	st.border_width_left = 1
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.border_color = Color(0.34, 0.86, 0.80, 0.85)
	st.set_corner_radius_all(4)
	b.add_theme_stylebox_override("normal", st)
	return b

func _apply_blinds_state(animate: bool = true) -> void:
	_blinds_hint.text = "点击拉下百叶窗" if _blinds_open else "点击拉开百叶窗（查看医院走廊）"
	_sill_actions.visible = _blinds_open
	var target_bottom := 0.12 if _blinds_open else 1.0
	if _blinds_tween != null and _blinds_tween.is_valid():
		_blinds_tween.kill()
	if animate:
		_blinds_tween = create_tween()
		_blinds_tween.tween_property(_blinds_panel, "anchor_bottom", target_bottom, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_blinds_panel.anchor_bottom = target_bottom

func _on_toggle_blinds() -> void:
	_blinds_open = not _blinds_open
	_apply_blinds_state(true)
	if _blinds_open:
		_desk_feedback.text = "[color=#67e8f9]【百叶窗已拉起】[/color] 医院走廊的冷光透进窗口，可观察走廊动静或点击窗台核验工牌/领取热饮。"
	else:
		_desk_feedback.text = "[color=#94a3b8]【百叶窗已放下】[/color] 物理遮蔽生效，阻隔走廊视线。"

func _on_inspect_badge() -> void:
	if not _blinds_open:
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
	_desk_feedback.text = "[color=#4ade80]【热饮夜宵补给】[/color] 精力恢复 +20，永久精力上限提升至 %.0f。" % GameState.energy_max

func _refresh_scene_devices() -> void:
	if _wall_clock_night != null:
		_wall_clock_night.text = "NIGHT %02d · 医院值班室" % GameState.current_night
	if _wall_clock_time != null:
		_wall_clock_time.text = GameState.get_formatted_time()

	if _power_box_bar != null:
		_power_box_bar.max_value = maxf(float(GameState.power_limit), 1.0)
		_power_box_bar.value = clampf(float(GameState.power_load), 0.0, _power_box_bar.max_value)
		var high_load := float(GameState.power_load) / _power_box_bar.max_value >= 0.80
		_power_led.color = Color(0.98, 0.30, 0.28, 1.0) if high_load else Color(0.24, 0.88, 0.60, 1.0)
		_power_box_val.text = "LOAD: %d / %d kW" % [GameState.power_load, GameState.power_limit]

	for i in range(_alarm_leds.size()):
		_alarm_leds[i].color = Color(0.96, 0.24, 0.24, 1.0) if i < GameState.mistake_count else Color(0.18, 0.20, 0.20, 1.0)
	if _alarm_status_lbl != null:
		_alarm_status_lbl.text = "警戒 %d%% | 防线 %d%%" % [GameState.dean_alert_level, GameState.defense_integrity]

	if _coffee_fill_bar != null:
		_coffee_fill_bar.max_value = maxf(GameState.energy_max, 1.0)
		_coffee_fill_bar.value = clampf(GameState.energy_current, 0.0, _coffee_fill_bar.max_value)
		_coffee_status_lbl.text = "%s\n%.0f / %.0f" % [GameState.get_fatigue_label(), GameState.energy_current, GameState.energy_max]

	if _archive_sub != null:
		_archive_sub.text = "已留底 %d 条 | 已上报 %d 条\n点击打开线索·人物图谱" % [GameState.archived_anomalies.size(), GameState.reported_anomalies.size()]

# ==============================================================================
# 弹窗（纸质条例 & 工牌核验）
# ==============================================================================

func _build_manual_modal() -> void:
	_manual_modal = PanelContainer.new()
	_manual_modal.visible = false
	_manual_modal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_manual_modal.custom_minimum_size = Vector2(720, 460)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.93, 0.89, 0.78, 0.98)
	st.border_width_left = 4
	st.border_width_top = 4
	st.border_width_right = 4
	st.border_width_bottom = 4
	st.border_color = Color(0.42, 0.34, 0.22, 1.0)
	st.set_corner_radius_all(4)
	st.content_margin_left = 24
	st.content_margin_right = 24
	st.content_margin_top = 18
	st.content_margin_bottom = 18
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
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(0.18, 0.14, 0.10, 1.0))
	h.add_child(t)

	var close_b := Button.new()
	close_b.text = "合上 ✕"
	close_b.pressed.connect(func(): _manual_modal.visible = false)
	h.add_child(close_b)

	var body := RichTextLabel.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.bbcode_enabled = true
	body.add_theme_font_size_override("normal_font_size", 16)
	body.add_theme_color_override("default_color", Color(0.16, 0.12, 0.08, 1.0))
	body.text = "1. 夜班时间为 00:00 至 06:00，所有电子异常须与 HIS 病历及正式文件交叉核对。\n\n2. [color=#b91c1c][b]【红笔批注】电脑屏幕出现文字重影或被篡改时，一切以本纸质条例与物理桌面实体为最终基准！[/b][/color]\n\n3. 发现普通医疗危重异常请通过 HIS 正式上报；[color=#b91c1c][b]【红笔批注】B2 地下室相关异常千万别盲目上报给院长，先留底归档！[/b][/color]\n\n4. 遇到工牌底色非浅蓝、无凹凸钢印，或 CCTV 双机位同时出现同一名医护，切勿开门，立即锁死防火门！"
	v.add_child(body)

func _build_badge_modal() -> void:
	_badge_modal = PanelContainer.new()
	_badge_modal.visible = false
	_badge_modal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_badge_modal.custom_minimum_size = Vector2(520, 300)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.92, 0.94, 0.96, 0.98)
	st.border_width_left = 3
	st.border_width_top = 8
	st.border_width_right = 3
	st.border_width_bottom = 3
	st.border_color = Color(0.16, 0.44, 0.68, 1.0)
	st.set_corner_radius_all(8)
	st.content_margin_left = 22
	st.content_margin_right = 22
	st.content_margin_top = 16
	st.content_margin_bottom = 16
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
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", Color(0.10, 0.24, 0.40, 1.0))
	h.add_child(t)

	var close_b := Button.new()
	close_b.text = "放回 ✕"
	close_b.pressed.connect(func(): _badge_modal.visible = false)
	h.add_child(close_b)

	var detail := Label.new()
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 15)
	detail.add_theme_color_override("font_color", Color(0.14, 0.18, 0.22, 1.0))
	detail.text = "姓名：王思雨（示例核验）\n科室：急诊科 / 1F 配药室\n工号：HOSP-0419\n\n物理检视结论：\n• 照片底色：标准浅蓝（合规）\n• 右下角凹凸钢印：清晰无伪造\n• 实体核验永不受认知幻觉干扰"
	v.add_child(detail)
