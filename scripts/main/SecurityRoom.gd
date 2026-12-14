extends Control
## 无框全景保安室工作台 + 拟真 Windows 10 电脑桌面主控制器（含右下角 Windows 滑入式通知弹窗）

@onready var night_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/NightLabel
@onready var clock_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/ClockBadge/ClockLabel
@onready var fatigue_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/FatigueLabel
@onready var energy_bar: ProgressBar = $MainLayout/TopHUD/HUDVBox/HUDRow/EnergyBar
@onready var resource_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/ResourceLabel
@onready var power_bar: ProgressBar = $MainLayout/TopHUD/HUDVBox/HUDRow/PowerBar
@onready var btn_advance_time: Button = $MainLayout/TopHUD/HUDVBox/HUDRow/BtnAdvanceTime
@onready var btn_test_night8: Button = $MainLayout/TopHUD/HUDVBox/HUDRow/BtnTestNight8
@onready var weights_label: Label = $MainLayout/TopHUD/HUDVBox/WeightsLabel

@onready var view_container: Control = $MainLayout/ViewContainer

@onready var win_notif: PanelContainer = $WinNotifPopup
@onready var notif_title: Label = $WinNotifPopup/NotifHBox/TextVBox/NotifTitle
@onready var notif_body: Label = $WinNotifPopup/NotifHBox/TextVBox/NotifBody
@onready var btn_close_notif: Button = $WinNotifPopup/NotifHBox/TextVBox/HeaderRow/BtnCloseNotif

@onready var overlay_panel: ColorRect = $OverlayPanel
@onready var overlay_title: Label = $OverlayPanel/Center/Card/Box/OverlayTitle
@onready var overlay_detail: Label = $OverlayPanel/Center/Card/Box/OverlayDetail
@onready var overlay_action_btn: Button = $OverlayPanel/Center/Card/Box/OverlayActionButton

const CLUE_MANAGER_SCENE := preload("res://scenes/ui/ClueEventManager.tscn")

var booth_view: BoothView
var windows_desktop: WindowsDesktop

var _in_computer: bool = false
var _is_game_over: bool = false
var _wave_label: String = "开场热身波 (00:00-01:30)"
var _manager_overlay: Control = null
var _notif_timer: float = 0.0
var _notif_tween: Tween

func _ready() -> void:
	# 1. 无框全景保安室工作台
	booth_view = BoothView.new()
	booth_view.enter_computer_requested.connect(_enter_computer)
	booth_view.open_clue_manager_requested.connect(_toggle_clue_manager)
	view_container.add_child(booth_view)

	# 2. 拟真 Windows 10 电脑桌面
	windows_desktop = WindowsDesktop.new()
	windows_desktop.visible = false
	windows_desktop.exit_computer_requested.connect(_exit_computer)
	windows_desktop.open_clue_manager_requested.connect(_toggle_clue_manager)
	windows_desktop.notifications_changed.connect(func(w_unread: int, c_alerts: int):
		booth_view.update_pc_notifications(w_unread, c_alerts)
	)
	view_container.add_child(windows_desktop)

	btn_advance_time.pressed.connect(func():
		TimeManager.fast_forward(30.0)
		EventDirector.tick(30.0)
	)
	btn_test_night8.pressed.connect(func(): GameState.jump_to_night_8_full_energy_test())
	overlay_action_btn.pressed.connect(_on_overlay_action)

	btn_close_notif.pressed.connect(_hide_win_notification)
	win_notif.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_hide_win_notification()
			_enter_computer()
			windows_desktop.open_app("wechat")
	)

	EventBus.resources_updated.connect(_refresh_hud)
	EventBus.shift_time_updated.connect(_on_time_updated)
	EventBus.wave_phase_changed.connect(_on_wave_phase_changed)
	EventBus.fatigue_tier_changed.connect(_on_fatigue_tier_changed)
	EventBus.hallucination_weights_updated.connect(_on_weights_updated)
	EventBus.story_event_triggered.connect(_on_story_event_triggered)
	EventBus.night_completed.connect(_on_night_completed)
	EventBus.game_over_triggered.connect(_on_game_over)

	EventDirector.start_night_schedule(GameState.current_night)
	_exit_computer()
	_refresh_hud()
	_on_weights_updated(GameState.weight_interference, GameState.weight_sensory, GameState.weight_cognitive)

func _process(delta: float) -> void:
	if _notif_timer > 0.0:
		_notif_timer -= delta
		if _notif_timer <= 0.0:
			_hide_win_notification()

	if not GameState.is_shift_running or GameState.is_paused or overlay_panel.visible:
		return
	var prev_min := GameState.shift_minutes
	TimeManager.tick(delta)
	var elapsed := GameState.shift_minutes - prev_min
	if elapsed > 0.0:
		EventDirector.tick(elapsed)

func _unhandled_input(event: InputEvent) -> void:
	if overlay_panel.visible:
		return
	if event.is_action_pressed("view_desktop"):
		_enter_computer()
	elif event.is_action_pressed("view_window"):
		if _in_computer:
			_exit_computer()
		else:
			booth_view.toggle_blinds_shortcut()
	elif event.is_action_pressed("view_desk"):
		_exit_computer()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE and _in_computer:
			_exit_computer()
		elif event.physical_keycode == KEY_4:
			_toggle_clue_manager()

func _enter_computer() -> void:
	_in_computer = true
	GameState.current_view = GameState.ViewMode.OS_DESKTOP
	booth_view.visible = false
	windows_desktop.visible = true
	windows_desktop.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(windows_desktop, "modulate:a", 1.0, 0.16)
	EventBus.view_changed.emit(str(GameState.ViewMode.OS_DESKTOP))

func _exit_computer() -> void:
	_in_computer = false
	GameState.current_view = GameState.ViewMode.PHYSICAL_DESK
	windows_desktop.visible = false
	booth_view.visible = true
	EventBus.view_changed.emit(str(GameState.ViewMode.PHYSICAL_DESK))

func _toggle_clue_manager() -> void:
	if _manager_overlay != null and is_instance_valid(_manager_overlay):
		_manager_overlay.queue_free()
		_manager_overlay = null
		GameState.is_paused = false
		EventDirector.set_story_pause(false)
		return
	GameState.is_paused = true
	EventDirector.set_story_pause(true)
	_manager_overlay = CLUE_MANAGER_SCENE.instantiate()
	_manager_overlay.set("is_overlay_mode", true)
	_manager_overlay.connect("close_requested", _toggle_clue_manager)
	add_child(_manager_overlay)

func _show_win_notification(title_str: String, body_str: String) -> void:
	notif_title.text = title_str
	notif_body.text = body_str
	win_notif.visible = true
	_notif_timer = 9.0

	if _notif_tween != null and _notif_tween.is_valid():
		_notif_tween.kill()
	# 从右侧屏幕外滑入到右下角任务栏上方
	win_notif.offset_left = 20.0
	win_notif.offset_right = 382.0
	win_notif.modulate.a = 0.0
	_notif_tween = create_tween()
	_notif_tween.set_parallel(true)
	_notif_tween.tween_property(win_notif, "offset_left", -376.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_notif_tween.tween_property(win_notif, "offset_right", -14.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_notif_tween.tween_property(win_notif, "modulate:a", 1.0, 0.20)

func _hide_win_notification() -> void:
	_notif_timer = 0.0
	if not win_notif.visible:
		return
	if _notif_tween != null and _notif_tween.is_valid():
		_notif_tween.kill()
	_notif_tween = create_tween()
	_notif_tween.set_parallel(true)
	_notif_tween.tween_property(win_notif, "offset_left", 20.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_notif_tween.tween_property(win_notif, "offset_right", 382.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_notif_tween.tween_property(win_notif, "modulate:a", 0.0, 0.18)
	_notif_tween.chain().tween_callback(func(): win_notif.visible = false)

func _refresh_hud() -> void:
	var cfg := DataManager.get_night_config(GameState.current_night)
	night_label.text = "第 %d 夜 | %s | %s" % [GameState.current_night, cfg.get("stage_name", ""), _wave_label]
	clock_label.text = "%s / 06:00" % GameState.get_formatted_time()
	fatigue_label.text = GameState.get_fatigue_label()

	energy_bar.max_value = maxf(GameState.energy_max, 1.0)
	energy_bar.value = clampf(GameState.energy_current, 0.0, energy_bar.max_value)
	var energy_ratio := energy_bar.value / energy_bar.max_value
	if energy_ratio < 0.30:
		fatigue_label.add_theme_color_override("font_color", Color(0.96, 0.36, 0.36, 1.0))
		energy_bar.modulate = Color(0.98, 0.38, 0.36, 1.0)
	elif energy_ratio < 0.60:
		fatigue_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.34, 1.0))
		energy_bar.modulate = Color(0.96, 0.80, 0.36, 1.0)
	else:
		fatigue_label.add_theme_color_override("font_color", Color(0.42, 0.92, 0.74, 1.0))
		energy_bar.modulate = Color(0.32, 0.88, 0.78, 1.0)

	power_bar.max_value = maxf(float(GameState.power_limit), 1.0)
	power_bar.value = clampf(float(GameState.power_load), 0.0, power_bar.max_value)
	if float(GameState.power_load) / power_bar.max_value >= 0.80:
		power_bar.modulate = Color(0.98, 0.42, 0.32, 1.0)
	else:
		power_bar.modulate = Color(0.36, 0.78, 0.96, 1.0)

	resource_label.text = "电力: %d/%d | 误报: %d/%d | 警戒度: %d%% | 防线: %d%%" % [
		GameState.power_load, GameState.power_limit,
		GameState.mistake_count, GameState.max_mistakes,
		GameState.dean_alert_level, GameState.defense_integrity
	]

func _on_time_updated(_minutes: int, formatted: String) -> void:
	clock_label.text = "%s / 06:00" % formatted

func _on_wave_phase_changed(_phase_name: String, phase_label: String) -> void:
	_wave_label = phase_label
	_refresh_hud()

func _on_fatigue_tier_changed(_new_tier: String, label_text: String) -> void:
	fatigue_label.text = label_text

func _on_weights_updated(interference: float, sensory: float, cognitive: float) -> void:
	weights_label.text = "三元实时权重  >>  系统干扰: %.0f%%   |   感官恐怖幻觉: %.0f%%   |   认知判断幻觉: %.0f%%" % [
		interference * 100.0, sensory * 100.0, cognitive * 100.0
	]
	if maxf(interference, maxf(sensory, cognitive)) >= 0.45:
		weights_label.add_theme_color_override("font_color", Color(0.96, 0.56, 0.42, 0.96))
	else:
		weights_label.add_theme_color_override("font_color", Color(0.58, 0.78, 0.88, 0.92))

func _on_story_event_triggered(event_data: Dictionary) -> void:
	windows_desktop.receive_story_event(event_data)
	var payload: Dictionary = event_data.get("payload", {})
	var title_str := str(payload.get("title", "新微信消息"))
	var body_str := str(payload.get("text", "点击此通知打开微信查看并回复"))
	if bool(payload.get("is_character_event", false)):
		var ev := DataManager.get_character_event(str(payload.get("event_id", "")))
		if not ev.is_empty():
			title_str = str(ev.get("title", "同事发来消息"))
			body_str = str(ev.get("description", "点击立即打开微信查看并回复"))
	_show_win_notification(title_str, body_str)

func _on_night_completed(night_num: int) -> void:
	_is_game_over = false
	overlay_panel.visible = true
	if night_num >= GameState.MAX_NIGHTS:
		overlay_title.text = "第 8 夜结束：终局收束"
		overlay_detail.text = "已完成全部 8 个夜班（最终精力上限 %.0f）。后续将根据线索与 NPC 状态分流至 9 类主线结局。" % GameState.energy_max
		overlay_action_btn.text = "返回主菜单"
	else:
		overlay_title.text = "第 %d 夜值守完成（06:00）" % night_num
		overlay_detail.text = "天亮了。已留底异常 %d 条，已上报异常 %d 条，当前精力上限 %.0f。" % [
			GameState.archived_anomalies.size(),
			GameState.reported_anomalies.size(),
			GameState.energy_max
		]
		overlay_action_btn.text = "进入第 %d 夜" % (night_num + 1)

func _on_game_over(_reason: String, title: String, detail: String) -> void:
	_is_game_over = true
	overlay_panel.visible = true
	overlay_title.text = title
	overlay_detail.text = detail
	overlay_action_btn.text = "返回主菜单"

func _on_overlay_action() -> void:
	overlay_panel.visible = false
	if _is_game_over or GameState.current_night >= GameState.MAX_NIGHTS:
		get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	else:
		GameState.start_night(GameState.current_night + 1)
		EventDirector.start_night_schedule(GameState.current_night)
		_refresh_hud()
