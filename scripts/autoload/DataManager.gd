extends Node
## 数据表加载器：统一读取 res://data/ 下的 JSON 配置，便于后续对接 doc_01 ~ doc_04 完整题库

var nights: Array = []
var anomalies: Array = []
var clues: Array = []
var npcs: Array = []

func _ready() -> void:
	reload_all()

func reload_all() -> void:
	nights = _load_json_array("res://data/nights.json", "nights")
	anomalies = _load_json_array("res://data/anomalies.json", "anomalies")
	clues = _load_json_array("res://data/clues.json", "clues")
	npcs = _load_json_array("res://data/npcs.json", "npcs")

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
