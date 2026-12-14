extends Node
## 核心游戏状态管理（v2.0）：
## - 8 夜三阶段进度 + 00:00~06:00 虚拟时钟
## - 粗颗粒度精力状态机（随时间自然衰减 + 外部补给回复与上限扩充，取消单次操作扣点）
## - 三元干扰与幻觉融合权重（系统干扰 / 感官恐怖幻觉 / 认知判断幻觉）+ 第 8 夜终局压制保底

enum ViewMode {
	OS_DESKTOP,
	PASS_THROUGH_WINDOW,
	PHYSICAL_DESK
}

enum FatigueTier {
	CLEAR,
	TIRED,
	HAZY,
	CRITICAL
}

const MAX_NIGHTS := 8
const SHIFT_DURATION_MINUTES := 360.0 # 00:00 -> 06:00
const AFFINITY_REFUSAL_THRESHOLD := 25 # <25 触发危机拒绝沟通/建议

const FATIGUE_LABELS := {
	FatigueTier.CLEAR: "【清醒】精神尚可",
	FatigueTier.TIRED: "【疲惫】有些困倦",
	FatigueTier.HAZY: "【恍惚】意识恍惚",
	FatigueTier.CRITICAL: "【濒临极限】快撑不住了"
}

var protagonist_name: String = "林深"
var current_night: int = 1
var current_view: ViewMode = ViewMode.OS_DESKTOP
var shift_minutes: float = 0.0
var is_shift_running: bool = false
var is_paused: bool = false

# --- v2.0 精力核心变量（后台浮点 + 前台 4 档粗颗粒度） ---
var energy_max: float = 100.0
var energy_current: float = 100.0
var base_drain_per_minute: float = 0.22 # 约 6 小时自然消耗 80 点
var drain_multiplier: float = 1.0 # 盟友分担减负系数（最低 0.4）
var current_fatigue_tier: FatigueTier = FatigueTier.CLEAR

# --- v2.0 三元干扰与幻觉实时输出权重 (0.0 ~ 1.0) ---
var weight_interference: float = 0.0 # 系统干扰（60Hz 雪花、卡顿、底噪）
var weight_sensory: float = 0.0      # 感官恐怖幻觉（残影、窥视、幻听）
var weight_cognitive: float = 0.0    # 认知判断幻觉（病历/通讯瞬时跳字错觉）

# --- 电力、风险与剧情路线变量 ---
var power_load: int = 20
var power_limit: int = 100
var mistake_count: int = 0
var max_mistakes: int = 3
var dean_alert_level: int = 0 # 地下实验警戒度 0..100
var defense_integrity: int = 100 # 监控室防线完整度 0..100
var inst_stance: int = 0
var lure_suscept: bool = false
var lychee_turn: bool = false
var lab_exposed_early: bool = false

# --- 运行时数据副本 ---
var unlocked_clues: Dictionary = {}   # clue_id -> true
var npc_states: Dictionary = {}       # npc_id -> Dictionary
var completed_events: Dictionary = {} # event_id -> choice_id
var story_flags: Dictionary = {}      # flag_name -> Variant
var archived_anomalies: Array[String] = []
var reported_anomalies: Array[String] = []

func _ready() -> void:
	reset_new_game()

func reset_new_game() -> void:
	current_night = 1
	energy_max = 100.0
	drain_multiplier = 1.0
	dean_alert_level = 0
	inst_stance = 0
	lure_suscept = false
	lychee_turn = false
	lab_exposed_early = false
	unlocked_clues.clear()
	npc_states.clear()
	completed_events.clear()
	story_flags.clear()
	for clue in DataManager.clues:
		if bool(clue.get("unlocked", false)):
			unlocked_clues[str(clue.get("id", ""))] = true
	for npc in DataManager.npcs:
		var copy: Dictionary = npc.duplicate(true)
		copy["affinity"] = int(copy.get("initial_affinity", copy.get("affinity", 50)))
		npc_states[str(copy["id"])] = copy
	start_night(1)

func sync_from_data_manager() -> void:
	var valid_npc_ids: Dictionary = {}
	for npc in DataManager.npcs:
		var nid := str(npc.get("id", ""))
		if nid.is_empty():
			continue
		valid_npc_ids[nid] = true
		if not npc_states.has(nid):
			npc_states[nid] = npc.duplicate(true)
		else:
			var existing: Dictionary = npc_states[nid]
			for k in npc.keys():
				if k != "affinity" and k != "promoted" and k != "replaced" and k != "alive":
					existing[k] = npc[k]
	for old_id in npc_states.keys():
		if not valid_npc_ids.has(old_id):
			npc_states.erase(old_id)

func start_night(night_num: int) -> void:
	current_night = clampi(night_num, 1, MAX_NIGHTS)
	var cfg := DataManager.get_night_config(current_night)
	power_limit = int(cfg.get("power_limit", 100))
	power_load = 20
	mistake_count = 0
	defense_integrity = 100
	shift_minutes = 0.0
	energy_current = energy_max
	archived_anomalies.clear()
	reported_anomalies.clear()
	is_shift_running = true
	is_paused = false
	_recalculate_fatigue_and_weights(true)
	EventBus.resources_updated.emit()
	EventBus.shift_time_updated.emit(int(shift_minutes), get_formatted_time())

func get_stage() -> int:
	if current_night <= 2:
		return 1
	elif current_night <= 5:
		return 2
	return 3

func get_formatted_time() -> String:
	var total_min := int(shift_minutes)
	var h := floori(total_min / 60.0)
	var m := total_min % 60
	return "%02d:%02d" % [h, m]

func get_fatigue_label() -> String:
	return FATIGUE_LABELS.get(current_fatigue_tier, "【清醒】精神尚可")

func tick_energy_and_hallucination(delta_game_minutes: float) -> void:
	if not is_shift_running or is_paused:
		return
	shift_minutes = minf(shift_minutes + delta_game_minutes, SHIFT_DURATION_MINUTES)
	energy_current = clampf(
		energy_current - delta_game_minutes * base_drain_per_minute * drain_multiplier,
		0.0,
		energy_max
	)
	_recalculate_fatigue_and_weights()
	EventBus.shift_time_updated.emit(int(shift_minutes), get_formatted_time())
	EventBus.resources_updated.emit()
	if shift_minutes >= SHIFT_DURATION_MINUTES:
		is_shift_running = false
		EventBus.night_completed.emit(current_night)

func advance_time(minutes: float) -> void:
	tick_energy_and_hallucination(minutes)

func apply_external_energy_reward(recover_amount: float, max_bonus: float = 0.0, drain_reduce: float = 0.0) -> void:
	if max_bonus > 0.0:
		energy_max += max_bonus
	if drain_reduce > 0.0:
		drain_multiplier = maxf(0.4, drain_multiplier - drain_reduce)
	energy_current = clampf(energy_current + recover_amount, 0.0, energy_max)
	_recalculate_fatigue_and_weights()
	EventBus.resources_updated.emit()

func jump_to_night_8_full_energy_test() -> void:
	current_night = 8
	energy_current = energy_max
	_recalculate_fatigue_and_weights(true)
	EventBus.resources_updated.emit()

func _recalculate_fatigue_and_weights(force_emit: bool = false) -> void:
	var ratio: float = energy_current / maxf(1.0, energy_max)

	var new_tier: FatigueTier
	if ratio >= 0.70:
		new_tier = FatigueTier.CLEAR
	elif ratio >= 0.40:
		new_tier = FatigueTier.TIRED
	elif ratio >= 0.15:
		new_tier = FatigueTier.HAZY
	else:
		new_tier = FatigueTier.CRITICAL

	# 第 8 夜终局压制保底：即使满精力，也强制至少进入 HAZY（03:00 后强制进入 CRITICAL）
	if current_night == 8:
		if shift_minutes >= 180.0:
			new_tier = FatigueTier.CRITICAL
		elif new_tier < FatigueTier.HAZY:
			new_tier = FatigueTier.HAZY

	if new_tier != current_fatigue_tier or force_emit:
		current_fatigue_tier = new_tier
		EventBus.fatigue_tier_changed.emit(FatigueTier.keys()[new_tier], FATIGUE_LABELS[new_tier])

	var night_factor: float = clampf((current_night - 1) / 7.0, 0.1, 1.0)
	var fatigue_factor: float = clampf(1.0 - ratio, 0.0, 1.0)
	var total_pressure: float = clampf(night_factor * 0.55 + fatigue_factor * 0.65, 0.05, 1.0)
	if current_night == 8:
		total_pressure = maxf(total_pressure, 0.75)

	var split: Vector3 = _get_current_route_split()
	weight_interference = total_pressure * split.x
	weight_sensory = total_pressure * split.y
	weight_cognitive = total_pressure * split.z

	if current_fatigue_tier == FatigueTier.CLEAR:
		weight_cognitive = 0.0
		weight_sensory *= 0.2
	elif current_fatigue_tier == FatigueTier.TIRED:
		weight_cognitive *= 0.15

	EventBus.hallucination_weights_updated.emit(weight_interference, weight_sensory, weight_cognitive)

func _get_current_route_split() -> Vector3:
	if lure_suscept:
		return Vector3(0.20, 0.30, 0.50) # 蛊声幻影
	if inst_stance >= 30:
		return Vector3(0.50, 0.35, 0.15) # 与虎谋皮 / 顺水推舟
	if lab_exposed_early and lychee_turn:
		return Vector3(0.35, 0.35, 0.30) # 破晓生还
	if has_clue_tier("A3") and not has_clue_tier("B3"):
		return Vector3(0.35, 0.20, 0.45) # 明诛暗纵 / 替罪入局
	if has_clue_tier("B3"):
		return Vector3(0.60, 0.30, 0.10) # 孤岛沦陷 / 人间蒸发
	return Vector3(0.20, 0.45, 0.35)     # 安稳下班

func adjust_power_load(delta: int) -> bool:
	var next_load := power_load + delta
	if next_load > power_limit:
		return false
	power_load = maxi(0, next_load)
	EventBus.resources_updated.emit()
	return true

func record_mistake() -> void:
	mistake_count += 1
	EventBus.resources_updated.emit()
	if mistake_count >= max_mistakes:
		is_shift_running = false
		EventBus.game_over_triggered.emit(
			"FIRED_BY_DEAN",
			"结局触发：被院长辞退",
			"频繁误报与违规操作超出夜班容错上限，你被医院立即解雇。"
		)

func add_dean_alert(delta: int, has_leverage: bool = false) -> void:
	dean_alert_level = clampi(dean_alert_level + delta, 0, 100)
	EventBus.resources_updated.emit()
	if dean_alert_level >= 100 and not has_leverage:
		is_shift_running = false
		EventBus.game_over_triggered.emit(
			"DISPOSED_BY_DEAN",
			"结局触发：被院长处理",
			"你在缺乏自保筹码的情况下过度上报地下实验异常，监控室的门从外部被反锁……"
		)

func damage_defense(amount: int) -> void:
	defense_integrity = clampi(defense_integrity - amount, 0, 100)
	EventBus.resources_updated.emit()
	if defense_integrity <= 0:
		is_shift_running = false
		EventBus.game_over_triggered.emit(
			"REPLACED_BY_MIMIC",
			"结局触发：被伪人替换",
			"防线失守。次日清晨交接班时，坐在监控室里的“林深”露出了毫无破绽的微笑。"
		)

func unlock_clue(clue_id: String) -> void:
	if not unlocked_clues.has(clue_id):
		unlocked_clues[clue_id] = true
		EventBus.clue_unlocked.emit(clue_id)

func set_clue_unlocked(clue_id: String, is_unlocked: bool) -> void:
	if is_unlocked:
		unlock_clue(clue_id)
	else:
		if unlocked_clues.has(clue_id):
			unlocked_clues.erase(clue_id)
			EventBus.clue_unlocked.emit(clue_id)

func unlock_next_clue_in_tier(tier: String) -> String:
	for clue in DataManager.clues:
		if str(clue.get("tier", "")) == tier:
			var cid := str(clue.get("id", ""))
			if not unlocked_clues.has(cid):
				unlock_clue(cid)
				return cid
	return ""

func has_clue_tier(tier: String) -> bool:
	if unlocked_clues.has(tier):
		return true
	for cid in unlocked_clues.keys():
		if str(cid).begins_with(tier + "-"):
			return true
	return false

func get_clue_count_by_tier(tier: String) -> int:
	var count := 0
	for clue in DataManager.clues:
		if str(clue.get("tier", "")) == tier and unlocked_clues.has(str(clue.get("id", ""))):
			count += 1
	return count

func get_npc_affinity_grade(affinity: int) -> String:
	if affinity < 25:
		return "【排斥 / 戒备】"
	elif affinity < 50:
		return "【疏离 / 观望】"
	elif affinity < 80:
		return "【信任 / 默契】"
	return "【生死托付】"

func change_npc_affinity(npc_id: String, delta: int) -> void:
	if not npc_states.has(npc_id):
		return
	var current := int(npc_states[npc_id].get("affinity", 50))
	var updated := clampi(current + delta, 0, 100)
	npc_states[npc_id]["affinity"] = updated
	if bool(npc_states[npc_id].get("promotable", false)):
		var threshold := int(npc_states[npc_id].get("promotion_threshold", 70))
		if updated >= threshold:
			npc_states[npc_id]["promoted"] = true
	EventBus.npc_affinity_changed.emit(npc_id, updated)
	EventBus.npc_state_changed.emit(npc_id)

func set_npc_field(npc_id: String, field: String, value: Variant) -> void:
	if not npc_states.has(npc_id):
		return
	npc_states[npc_id][field] = value
	if field == "affinity":
		var aff := clampi(int(value), 0, 100)
		npc_states[npc_id]["affinity"] = aff
		if bool(npc_states[npc_id].get("promotable", false)):
			var threshold := int(npc_states[npc_id].get("promotion_threshold", 70))
			if aff >= threshold:
				npc_states[npc_id]["promoted"] = true
		EventBus.npc_affinity_changed.emit(npc_id, aff)
	EventBus.npc_state_changed.emit(npc_id)

func is_npc_refusing_crisis_help(npc_id: String) -> bool:
	if not npc_states.has(npc_id):
		return false
	return int(npc_states[npc_id].get("affinity", 50)) < AFFINITY_REFUSAL_THRESHOLD

func apply_character_event_choice(event_id: String, choice_id: String) -> String:
	var ev := DataManager.get_character_event(event_id)
	if ev.is_empty():
		return "未找到人物事件：%s" % event_id
	var chosen: Dictionary = {}
	for ch in ev.get("choices", []):
		if str(ch.get("id", "")) == choice_id:
			chosen = ch
			break
	if chosen.is_empty():
		return "未找到事件分支：%s" % choice_id

	var aff_changes: Dictionary = chosen.get("affinity_changes", {})
	for nid in aff_changes.keys():
		change_npc_affinity(str(nid), int(aff_changes[nid]))

	for cid in chosen.get("unlock_clues", []):
		unlock_clue(str(cid))

	var energy_rew := float(chosen.get("energy_reward", 0.0))
	if energy_rew > 0.0:
		apply_external_energy_reward(energy_rew, 0.0)

	var alert_delta := int(chosen.get("dean_alert_delta", 0))
	if alert_delta != 0:
		add_dean_alert(alert_delta, has_clue_tier("A4"))

	var flags: Dictionary = chosen.get("flags", {})
	for fk in flags.keys():
		var fv = flags[fk]
		story_flags[fk] = fv
		if fk == "lychee_turn":
			lychee_turn = bool(fv)
		elif fk == "lab_exposed_early":
			lab_exposed_early = bool(fv)
		elif fk == "lure_suscept":
			lure_suscept = bool(fv)
		elif fk == "inst_stance_plus":
			inst_stance += int(fv)
		elif str(fk).ends_with("_replaced") and bool(fv):
			var target_npc := str(fk).trim_suffix("_replaced")
			set_npc_field(target_npc, "replaced", true)
		elif str(fk).ends_with("_dead") and bool(fv):
			var target_npc := str(fk).trim_suffix("_dead")
			set_npc_field(target_npc, "alive", false)

	completed_events[event_id] = choice_id
	var result_text := str(chosen.get("result_text", "事件已结算。"))
	EventBus.character_event_resolved.emit(event_id, choice_id, result_text)
	EventBus.resources_updated.emit()
	return result_text
