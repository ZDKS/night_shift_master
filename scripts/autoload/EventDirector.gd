extends Node
## 事件系统导演（基于 doc_01 & doc_03）：
## - 8 夜异常池抽取与防背板轮换
## - 三时段并发控制（第 1-2 夜单并发，第 3 夜起高压波允许双并发，剧情期间暂停投放）
## - 活跃异常超时漏报惩罚 & 三大类异常精准结算

var active_anomalies: Array[Dictionary] = []
var seen_template_ids: Dictionary = {} # 跨周目/跨夜防背板记录
var _night_queue: Array[Dictionary] = []
var _spawn_cooldown_minutes: float = 12.0
var _story_pause_active: bool = false

func start_night_schedule(night_num: int) -> void:
	active_anomalies.clear()
	_night_queue.clear()
	_story_pause_active = false
	_spawn_cooldown_minutes = 10.0

	TimeManager.reset_for_night()
	# 注册定点剧情/外部回复事件
	TimeManager.schedule_timed_event(120.0, "EXTERNAL_SUPPLY_0200", {
		"title": "【02:00 外部精力回复与上限扩充事件】",
		"text": "传递窗传来轻敲声：王思雨递来热饮与夜宵，手机同时弹出苏晚的关心消息。\n点击【确定】接下补给并回复消息（回复精力 +25，总精力上限 +15）。",
		"recover": 25.0,
		"max_bonus": 15.0
	})
	if night_num >= 2:
		TimeManager.schedule_timed_event(240.0, "NPC_CHECKIN_0400", {
			"title": "【04:00 黎明收束波 · 院内协同联络】",
			"text": "黎明前最后两小时即将开始。若核心同事好感度 ≥ 50，他们将协助分担部分监控巡检（降低后续精力衰减速率 20%）。",
			"drain_reduce": 0.20
		})

	# 注册当夜人物事件（来自 data/character_events.json）
	for ev in DataManager.get_events_for_night(night_num):
		var ev_id := str(ev.get("id", ""))
		if ev_id.is_empty() or GameState.completed_events.has(ev_id):
			continue
		TimeManager.schedule_timed_event(float(ev.get("trigger_minute", 120.0)), ev_id, {
			"is_character_event": true,
			"event_id": ev_id,
			"title": "【人物事件】%s" % str(ev.get("title", "")),
			"text": str(ev.get("description", ""))
		})

	_build_night_queue(night_num)
	EventBus.active_anomalies_changed.emit(active_anomalies)

func set_story_pause(paused: bool) -> void:
	_story_pause_active = paused

func tick(delta_game_minutes: float) -> void:
	if not GameState.is_shift_running or GameState.is_paused or _story_pause_active:
		return

	# 1. 更新活跃异常倒计时与超时漏报
	var expired: Array[Dictionary] = []
	for item in active_anomalies:
		item["remaining_minutes"] = float(item.get("remaining_minutes", 90.0)) - delta_game_minutes
		if item["remaining_minutes"] <= 0.0:
			expired.append(item)

	for exp_item in expired:
		active_anomalies.erase(exp_item)
		_handle_anomaly_timeout(exp_item)

	if not expired.is_empty():
		EventBus.active_anomalies_changed.emit(active_anomalies)

	# 2. 按波次与并发上限投放新异常
	if not TimeManager.is_random_spawn_allowed() or _night_queue.is_empty():
		return

	var max_concurrent := _get_max_concurrent()
	if active_anomalies.size() >= max_concurrent:
		return

	_spawn_cooldown_minutes -= delta_game_minutes
	if _spawn_cooldown_minutes <= 0.0:
		var next_item: Dictionary = _night_queue.pop_front()
		next_item["remaining_minutes"] = float(next_item.get("duration_minutes", 90.0))
		active_anomalies.append(next_item)
		seen_template_ids[next_item.get("id", "")] = true
		_spawn_cooldown_minutes = _get_next_spawn_interval()
		EventBus.active_anomalies_changed.emit(active_anomalies)

func resolve_anomaly(anomaly_id: String, action_id: String) -> String:
	var target_idx := -1
	for i in range(active_anomalies.size()):
		if active_anomalies[i].get("id", "") == anomaly_id:
			target_idx = i
			break
	if target_idx == -1:
		return "该异常已结束或不存在。"

	var item: Dictionary = active_anomalies[target_idx]
	active_anomalies.remove_at(target_idx)

	var cat: String = item.get("category", "normal_hazard")
	var correct: String = item.get("correct_action", "report")
	var title: String = item.get("title", "")
	var result_text := ""

	if cat == "normal_benign":
		if action_id == correct:
			result_text = "[判定正确] 已放行合法日常项：%s。" % title
		else:
			GameState.record_mistake()
			result_text = "[误报警告] %s 属于合法日常干扰项！误报次数 +1。" % title
	elif cat == "normal_hazard":
		if action_id == correct:
			GameState.reported_anomalies.append(anomaly_id)
			result_text = "[上报成功] 已及时处置真实隐患：%s。" % title
		else:
			GameState.record_mistake()
			result_text = "[漏报失职] 放任真实隐患 %s 未上报！误报/失职次数 +1。" % title
	elif cat == "mimic":
		if action_id == "lockdown":
			GameState.archived_anomalies.append(anomaly_id)
			var unlocked_b := GameState.unlock_next_clue_in_tier("B1")
			var b_label := unlocked_b if unlocked_b != "" else "B1"
			result_text = "[成功封锁] 阻断伪人异常 %s 渗透，已记录伪人特征线索 [%s]。" % [title, b_label]
		elif action_id == "archive":
			GameState.archived_anomalies.append(anomaly_id)
			result_text = "[观察留底] 已记录伪人异常 %s 的行为规律。" % title
		else:
			GameState.damage_defense(25)
			result_text = "[防线受损] 未及时封锁伪人异常 %s，监控室防线 -25%%！" % title
	elif cat == "underground_lab":
		if action_id == "archive":
			GameState.archived_anomalies.append(anomaly_id)
			var unlocked_a := GameState.unlock_next_clue_in_tier("A1")
			var a_label := unlocked_a if unlocked_a != "" else "A1"
			result_text = "[暗中留底] 已加密保存地下实验证据 %s，解锁线索 [%s]。" % [title, a_label]
		else:
			GameState.reported_anomalies.append(anomaly_id)
			var alert_delta := int(item.get("alert_delta_on_report", 25))
			GameState.add_dean_alert(alert_delta)
			result_text = "[越级上报] 上报 %s 触及院方敏感神经，院长警戒度 +%d%%！" % [title, alert_delta]

	EventBus.anomaly_logged.emit(anomaly_id, action_id, result_text)
	EventBus.active_anomalies_changed.emit(active_anomalies)
	return result_text

func _handle_anomaly_timeout(item: Dictionary) -> void:
	var cat: String = item.get("category", "normal_hazard")
	var title: String = item.get("title", "")
	var msg := ""
	if cat == "normal_hazard":
		GameState.record_mistake()
		msg = "[超时漏报] 真实隐患 %s 超时未处理，记失职 1 次！" % title
	elif cat == "mimic":
		GameState.damage_defense(20)
		msg = "[防线告急] 伪人异常 %s 超时未封锁，防线完整度 -20%%！" % title
	else:
		msg = "[超时结束] 事件 %s 已自行消退。" % title
	EventBus.anomaly_logged.emit(item.get("id", ""), "timeout", msg)

func _build_night_queue(night_num: int) -> void:
	var pool: Array = DataManager.anomalies.duplicate(true)
	if pool.is_empty():
		return
	# 优先从未见过的模板抽取（防背板）
	var unseen: Array = []
	var seen: Array = []
	for a in pool:
		if seen_template_ids.has(a.get("id", "")):
			seen.append(a)
		else:
			unseen.append(a)
	unseen.shuffle()
	seen.shuffle()
	var ordered: Array = unseen + seen

	var cfg := DataManager.get_night_config(night_num)
	var target_count := mini(int(cfg.get("anomaly_min", 5)), ordered.size())
	for i in range(target_count):
		_night_queue.append(ordered[i].duplicate(true))

func _get_max_concurrent() -> int:
	if GameState.current_night >= 3 and TimeManager.current_phase == TimeManager.WavePhase.CORE_PRESSURE:
		return 2
	return 1

func _get_next_spawn_interval() -> float:
	match TimeManager.current_phase:
		TimeManager.WavePhase.WARMUP:
			return 35.0
		TimeManager.WavePhase.CORE_PRESSURE:
			return 22.0
		_:
			return 28.0
