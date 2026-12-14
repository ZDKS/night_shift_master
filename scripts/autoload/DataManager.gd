extends Node
## 数据表加载器：统一读取 res://data/ 下的 JSON 配置，便于后续对接 doc_01 ~ doc_04 完整题库

var nights: Array = []
var anomalies: Array = []
var clues: Array = []
var npcs: Array = []
var character_events: Array = []

func _ready() -> void:
	reload_all()

func reload_all() -> void:
	nights = _load_json_array("res://data/nights.json", "nights")
	anomalies = _load_json_array("res://data/anomalies.json", "anomalies")
	clues = _load_json_array("res://data/clues.json", "clues")
	npcs = _load_json_array("res://data/npcs.json", "npcs")
	character_events = _load_json_array("res://data/character_events.json", "character_events")

func get_clue(clue_id: String) -> Dictionary:
	for item in clues:
		if str(item.get("id", "")) == clue_id:
			return item
	return {}

func get_npc(npc_id: String) -> Dictionary:
	for item in npcs:
		if str(item.get("id", "")) == npc_id:
			return item
	return {}

func get_character_event(event_id: String) -> Dictionary:
	for item in character_events:
		if str(item.get("id", "")) == event_id:
			return item
	return {}

func get_events_for_night(night_num: int) -> Array:
	var result: Array = []
	for ev in character_events:
		var n_min := int(ev.get("night_min", 1))
		var n_max := int(ev.get("night_max", 8))
		if night_num >= n_min and night_num <= n_max:
			result.append(ev)
	return result

func save_clues() -> bool:
	var ok := _save_json_dict("res://data/clues.json", {"clues": clues})
	if ok:
		EventBus.database_updated.emit("clues")
	return ok

func save_npcs() -> bool:
	var ok := _save_json_dict("res://data/npcs.json", {"npcs": npcs})
	if ok:
		EventBus.database_updated.emit("npcs")
	return ok

func save_character_events() -> bool:
	var ok := _save_json_dict("res://data/character_events.json", {"character_events": character_events})
	if ok:
		EventBus.database_updated.emit("character_events")
	return ok

func get_night_config(night_num: int) -> Dictionary:
	for item in nights:
		if int(item.get("night", 0)) == night_num:
			return item
	return {
		"night": night_num,
		"stage": 1,
		"stage_name": "第一阶段：熟悉与基准",
		"anomaly_min": 5,
		"anomaly_max": 6,
		"action_points": 12,
		"power_limit": 100
	}

func _load_json_array(path: String, key: String) -> Array:
	if not FileAccess.file_exists(path):
		push_warning("DataManager: missing data file %s" % path)
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has(key) and typeof(parsed[key]) == TYPE_ARRAY:
		return parsed[key]
	return []

func _save_json_dict(path: String, payload: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("DataManager: failed to open %s for writing" % path)
		return false
	file.store_string(JSON.stringify(payload, "  "))
	file.close()
	return true
