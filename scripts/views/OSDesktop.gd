extends Control
## 主视角：监控与医疗安防 OS 桌面（接入 EventDirector 动态异常队列、四类处置与认知幻觉核验）

@onready var anomaly_list: ItemList = $"Margin/OSTabs/监控终端 (CCTV)/AnomalyList"
@onready var camera_title: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraTitle"
@onready var phantom_shadow: ColorRect = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraFeedPlaceholder/PhantomShadow"
@onready var description_label: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/DescriptionLabel"
@onready var btn_ignore: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnIgnore"
@onready var btn_archive: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnArchive"
@onready var btn_lockdown: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnLockdown"
@onready var btn_report: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnReport"
@onready var log_label: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/LogLabel"

@onready var search_input: LineEdit = $"Margin/OSTabs/HIS 电子病历库/SearchRow/SearchInput"
@onready var search_button: Button = $"Margin/OSTabs/HIS 电子病历库/SearchRow/SearchButton"
@onready var btn_recheck: Button = $"Margin/OSTabs/HIS 电子病历库/SearchRow/BtnRecheck"
@onready var his_result: RichTextLabel = $"Margin/OSTabs/HIS 电子病历库/HISResult"

@onready var btn_fire_door: CheckButton = $"Margin/OSTabs/院内内网与门禁中控/BtnToggleFireDoor"
@onready var btn_corridor_light: CheckButton = $"Margin/OSTabs/院内内网与门禁中控/BtnToggleCorridorLight"
@onready var access_log: Label = $"Margin/OSTabs/院内内网与门禁中控/AccessLog"

@onready var btn_sniff: Button = $"Margin/OSTabs/NetSniffer_v1.4/BtnSniff"
@onready var sniffer_output: RichTextLabel = $"Margin/OSTabs/NetSniffer_v1.4/SnifferOutput"

var _selected_index: int = -1
var _pending_real_his_text: String = ""

func _ready() -> void:
	anomaly_list.item_selected.connect(_on_anomaly_selected)
	btn_ignore.pressed.connect(func(): _handle_anomaly_action("ignore"))
	btn_archive.pressed.connect(func(): _handle_anomaly_action("archive"))
	btn_lockdown.pressed.connect(func(): _handle_anomaly_action("lockdown"))
	btn_report.pressed.connect(func(): _handle_anomaly_action("report"))
	search_button.pressed.connect(_on_his_search)
	btn_recheck.pressed.connect(_on_his_recheck)
	btn_fire_door.toggled.connect(func(on): _toggle_power_device(btn_fire_door, on, 25, "防火门"))
	btn_corridor_light.toggled.connect(func(on): _toggle_power_device(btn_corridor_light, on, 15, "急诊通道应急强光"))
	btn_sniff.pressed.connect(_on_sniff_pressed)

	EventBus.active_anomalies_changed.connect(_on_active_anomalies_changed)
	EventBus.anomaly_logged.connect(func(_id, _act, msg): log_label.text = msg)
	_on_active_anomalies_changed(EventDirector.active_anomalies)

func _process(_delta: float) -> void:
	if not visible:
		return
	if GameState.weight_sensory > 0.22 and randf() < GameState.weight_sensory * 0.04:
		phantom_shadow.visible = true
		phantom_shadow.position = Vector2(randf_range(20.0, 420.0), randf_range(20.0, 200.0))
	elif randf() < 0.15:
		phantom_shadow.visible = false

func _on_active_anomalies_changed(active_list: Array) -> void:
	anomaly_list.clear()
	for a in active_list:
		var rem := int(a.get("remaining_minutes", 0))
		anomaly_list.add_item("[%s] %s (剩余%dm)" % [a.get("camera_id", ""), a.get("title", ""), rem])
	if active_list.is_empty():
		_selected_index = -1
		camera_title.text = "当前无待处置异常（等待波次投放）"
		description_label.text = "可利用空档核对 HIS 病历、物理桌面条例或等待下一波次。"
	else:
		_selected_index = clampi(_selected_index, 0, active_list.size() - 1)
		anomaly_list.select(_selected_index)
		_on_anomaly_selected(_selected_index)

func _on_anomaly_selected(idx: int) -> void:
	_selected_index = idx
	if idx < 0 or idx >= EventDirector.active_anomalies.size():
		return
	var a: Dictionary = EventDirector.active_anomalies[idx]
	camera_title.text = "%s — %s" % [a.get("camera_id", ""), a.get("title", "")]
	description_label.text = "分类：%s | 剩余处置时间：%.0f 分钟\n详情：%s" % [
		a.get("category", ""),
		float(a.get("remaining_minutes", 0.0)),
		a.get("description", "")
	]
	# 同步刷新 HIS 参考文本（经过认知幻觉过滤）
	var real_text: String = a.get("his_real", "")
	var fake_text: String = a.get("his_fake", "")
	if real_text != "":
		_display_his_text(real_text, fake_text)

func _handle_anomaly_action(action: String) -> void:
	if _selected_index < 0 or _selected_index >= EventDirector.active_anomalies.size():
		return
	var aid: String = EventDirector.active_anomalies[_selected_index].get("id", "")
	EventDirector.resolve_anomaly(aid, action)

func _on_his_search() -> void:
	var q := search_input.text.strip_edges()
	if q.is_empty():
		his_result.text = "请输入床号或姓名进行检索。"
		return
	if q.contains("304"):
		_display_his_text(
			"【真实病历 #304】张桂兰，轻度阿尔茨海默，夜间偶发梦游，请温和引导，勿报异常。",
			"【？？？错觉】#304 病患已于三日前死亡！该个体无生命体征，立即上报清除！"
		)
	elif q.contains("302"):
		_display_his_text(
			"【真实病历 #302】患者：李某某 | 诊断：高危防跌倒/不可离床，必须立即上报护理处置！",
			"【？？？错觉】#302 床为空床，走廊身影为正常夜班护工巡检，直接放行即可。"
		)
	else:
		_display_his_text("未检索到与“%s”匹配的住院病历记录（可对照排班表或物理工牌进一步核验）。" % q, "")

func _display_his_text(real_text: String, illusion_text: String) -> void:
	_pending_real_his_text = real_text
	var filtered := HallucinationFilter.filter_digital_text(real_text, illusion_text)
	if filtered["is_hallucinated"]:
		his_result.text = "[color=orange]" + filtered["fake_text"] + "[/color]\n（提示：文字似乎在重影跳动，请点击【定睛二次核验】或切至 [3] 物理桌面核对）"
	else:
		his_result.text = filtered["real_text"]

func _on_his_recheck() -> void:
	if _pending_real_his_text != "":
		his_result.text = "[color=lime]【核验还原】[/color]" + _pending_real_his_text

func _toggle_power_device(btn: CheckButton, enabled: bool, load_cost: int, device_name: String) -> void:
	var delta := load_cost if enabled else -load_cost
	if not GameState.adjust_power_load(delta):
		btn.set_pressed_no_signal(false)
		access_log.text = "电力过载警告：无法开启 %s！" % device_name
		return
	access_log.text = "%s 已%s。" % [device_name, "开启" if enabled else "关闭"]

func _on_sniff_pressed() -> void:
	GameState.unlock_clue("A1")
	sniffer_output.append_text("\n> [捕获] 截获 B2 电梯异常转运单碎片 -> 已解锁线索 [A1]！")
