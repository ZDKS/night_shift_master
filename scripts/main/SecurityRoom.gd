extends Control
## 2.5D 转椅三视角主控制器（接入 TimeManager 三时段波次 + EventDirector 异常与剧情事件调度）

@onready var night_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/NightLabel
@onready var clock_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/ClockLabel
@onready var fatigue_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/FatigueLabel
@onready var resource_label: Label = $MainLayout/TopHUD/HUDVBox/HUDRow/ResourceLabel
@onready var weights_label: Label = $MainLayout/TopHUD/HUDVBox/WeightsLabel

@onready var view_desktop: Control = $MainLayout/ViewContainer/OSDesktop
@onready var view_window: Control = $MainLayout/ViewContainer/PassThroughWindow
@onready var view_desk: Control = $MainLayout/ViewContainer/PhysicalDesk

@onready var btn_desktop: Button = $MainLayout/BottomViewBar/NavRow/BtnDesktop
@onready var btn_window: Button = $MainLayout/BottomViewBar/NavRow/BtnWindow
@onready var btn_desk: Button = $MainLayout/BottomViewBar/NavRow/BtnDesk
@onready var btn_advance_time: Button = $MainLayout/BottomViewBar/NavRow/BtnAdvanceTime
@onready var btn_test_night8: Button = $MainLayout/BottomViewBar/NavRow/BtnTestNight8

@onready var overlay_panel: ColorRect = $OverlayPanel
@onready var overlay_title: Label = $OverlayPanel/Center/Box/OverlayTitle
@onready var overlay_detail: Label = $OverlayPanel/Center/Box/OverlayDetail
@onready var overlay_action_btn: Button = $OverlayPanel/Center/Box/OverlayActionButton

var _is_game_over: bool = false
var _wave_label: String = "开场热身波 (00:00-01:30)"

func _ready() -> void:
	btn_desktop.pressed.connect(func(): switch_view(GameState.ViewMode.OS_DESKTOP))
	btn_window.pressed.connect(func(): switch_view(GameState.ViewMode.PASS_THROUGH_WINDOW))
	btn_desk.pressed.connect(func(): switch_view(GameState.ViewMode.PHYSICAL_DESK))
	btn_advance_time.pressed.connect(func():
		TimeManager.fast_forward(30.0)
		EventDirector.tick(30.0)
	)
	btn_test_night8.pressed.connect(func(): GameState.jump_to_night_8_full_energy_test())
	overlay_action_btn.pressed.connect(_on_overlay_action)

	EventBus.resources_updated.connect(_refresh_hud)
	EventBus.shift_time_updated.connect(_on_time_updated)
	EventBus.wave_phase_changed.connect(_on_wave_phase_changed)
	EventBus.fatigue_tier_changed.connect(_on_fatigue_tier_changed)
	EventBus.hallucination_weights_updated.connect(_on_weights_updated)
	EventBus.story_event_triggered.connect(_on_story_event_triggered)
	EventBus.night_completed.connect(_on_night_completed)
	EventBus.game_over_triggered.connect(_on_game_over)

	EventDirector.start_night_schedule(GameState.current_night)
	switch_view(GameState.ViewMode.OS_DESKTOP)
	_refresh_hud()
	_on_weights_updated(GameState.weight_interference, GameState.weight_sensory, GameState.weight_cognitive)

func _process(delta: float) -> void:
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
		switch_view(GameState.ViewMode.OS_DESKTOP)
	elif event.is_action_pressed("view_window"):
		switch_view(GameState.ViewMode.PASS_THROUGH_WINDOW)
	elif event.is_action_pressed("view_desk"):
		switch_view(GameState.ViewMode.PHYSICAL_DESK)

func switch_view(mode: GameState.ViewMode) -> void:
	GameState.current_view = mode
	view_desktop.visible = (mode == GameState.ViewMode.OS_DESKTOP)
	view_window.visible = (mode == GameState.ViewMode.PASS_THROUGH_WINDOW)
	view_desk.visible = (mode == GameState.ViewMode.PHYSICAL_DESK)
	EventBus.view_changed.emit(str(mode))

func _refresh_hud() -> void:
	var cfg := DataManager.get_night_config(GameState.current_night)
	night_label.text = "第 %d 夜 | %s | %s" % [GameState.current_night, cfg.get("stage_name", ""), _wave_label]
	clock_label.text = "%s / 06:00" % GameState.get_formatted_time()
	fatigue_label.text = GameState.get_fatigue_label()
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
	weights_label.text = "三元实时权重 -> 系统干扰: %.0f%% | 感官恐怖幻觉: %.0f%% | 认知判断幻觉: %.0f%%" % [
		interference * 100.0, sensory * 100.0, cognitive * 100.0
	]

func _on_story_event_triggered(event_data: Dictionary) -> void:
	var payload: Dictionary = event_data.get("payload", {})
	GameState.is_paused = true
	EventDirector.set_story_pause(true)

	var d := ConfirmationDialog.new()
	d.title = payload.get("title", "【夜班事件】")
	d.dialog_text = payload.get("text", "")
	d.confirmed.connect(func():
		var rec := float(payload.get("recover", 0.0))
		var bonus := float(payload.get("max_bonus", 0.0))
		var reduce := float(payload.get("drain_reduce", 0.0))
		if rec > 0.0 or bonus > 0.0 or reduce > 0.0:
			GameState.apply_external_energy_reward(rec, bonus, reduce)
		GameState.is_paused = false
		EventDirector.set_story_pause(false)
		d.queue_free()
	)
	d.canceled.connect(func():
		GameState.is_paused = false
		EventDirector.set_story_pause(false)
		d.queue_free()
	)
	add_child(d)
	d.popup_centered()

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
