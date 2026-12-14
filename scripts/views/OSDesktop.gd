extends Control
## 主视角：监控与医疗安防 OS 桌面（接入 EventDirector 动态异常队列、四类处置、6 路真实 CCTV 画面与动态 CRT 干扰）

const CAM_TEXTURES := {
	"CAM-01": preload("res://assets/cctv/cam_01.jpg"),
	"CAM-02": preload("res://assets/cctv/cam_02.jpg"),
	"CAM-03": preload("res://assets/cctv/cam_03.jpg"),
	"CAM-04": preload("res://assets/cctv/cam_04.jpg"),
	"CAM-05": preload("res://assets/cctv/cam_05.jpg"),
	"CAM-06": preload("res://assets/cctv/cam_06.jpg"),
}

@onready var queue_header: Label = $"Margin/OSTabs/监控终端 (CCTV)/LeftQueueBox/QueueHeader"
@onready var anomaly_list: ItemList = $"Margin/OSTabs/监控终端 (CCTV)/LeftQueueBox/AnomalyList"
@onready var camera_title: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraTitle"
@onready var camera_feed_texture: TextureRect = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraFeedFrame/CameraFeedPlaceholder/CameraFeedTexture"
@onready var phantom_shadow: ColorRect = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraFeedFrame/CameraFeedPlaceholder/PhantomShadow"
@onready var osd_cam_label: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraFeedFrame/CameraFeedPlaceholder/OSDTopBar/OSDRow/OSDCamLabel"
@onready var osd_time_label: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraFeedFrame/CameraFeedPlaceholder/OSDTopBar/OSDRow/OSDTimeLabel"
@onready var feed_text: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/CameraFeedFrame/CameraFeedPlaceholder/FeedText"
@onready var description_label: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/DescCard/DescriptionLabel"
@onready var btn_ignore: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnIgnore"
@onready var btn_archive: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnArchive"
@onready var btn_lockdown: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnLockdown"
@onready var btn_report: Button = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/ActionRow/BtnReport"
@onready var log_label: Label = $"Margin/OSTabs/监控终端 (CCTV)/DetailBox/LogPanel/LogLabel"

@onready var search_input: LineEdit = $"Margin/OSTabs/HIS 电子病历库/SearchRow/SearchInput"
@onready var search_button: Button = $"Margin/OSTabs/HIS 电子病历库/SearchRow/SearchButton"
@onready var btn_recheck: Button = $"Margin/OSTabs/HIS 电子病历库/SearchRow/BtnRecheck"
@onready var his_result: RichTextLabel = $"Margin/OSTabs/HIS 电子病历库/HISResult"

@onready var btn_fire_door: CheckButton = $"Margin/OSTabs/院内内网与门禁中控/ControlCard1/BtnToggleFireDoor"
@onready var btn_corridor_light: CheckButton = $"Margin/OSTabs/院内内网与门禁中控/ControlCard2/BtnToggleCorridorLight"
@onready var access_log: Label = $"Margin/OSTabs/院内内网与门禁中控/AccessLogPanel/AccessLog"

@onready var btn_sniff: Button = $"Margin/OSTabs/NetSniffer_v1.4/BtnSniff"
@onready var sniffer_output: RichTextLabel = $"Margin/OSTabs/NetSniffer_v1.4/SnifferOutput"

var _selected_index: int = -1
var _pending_real_his_text: String = ""
var _current_is_mimic: bool = false
var _osd_blink_timer: float = 0.0
var _current_cam_caption: String = "CAM-01 住院部三楼走廊"

func _ready() -> void:
	anomaly_list.item_selected.connect(_on_anomaly_selected)
	btn_ignore.pressed.connect(func(): _handle_anomaly_action("ignore"))
	btn_archive.pressed.connect(func(): _handle_anomaly_action("archive"))
	btn_lockdown.pressed.connect(func(): _handle_anomaly_action("lockdown"))
	btn_report.pressed.connect(func(): _handle_anomaly_action("report"))
	search_button.pressed.connect(_on_his_search)
	search_input.text_submitted.connect(func(_t): _on_his_search())
	btn_recheck.pressed.connect(_on_his_recheck)
	btn_fire_door.toggled.connect(func(on): _toggle_power_device(btn_fire_door, on, 25, "防火门"))
	btn_corridor_light.toggled.connect(func(on): _toggle_power_device(btn_corridor_light, on, 15, "急诊通道应急强光"))
	btn_sniff.pressed.connect(_on_sniff_pressed)

	EventBus.active_anomalies_changed.connect(_on_active_anomalies_changed)
	EventBus.anomaly_logged.connect(func(_id, _act, msg): log_label.text = msg)
	EventBus.shift_time_updated.connect(_on_shift_time_updated)
	_on_active_anomalies_changed(EventDirector.active_anomalies)

func _process(delta: float) -> void:
	if not visible:
		return

	# 更新监控 REC 闪烁与动态 CRT 干扰强度
	_osd_blink_timer += delta
	var dot := "● REC" if fmod(_osd_blink_timer, 1.2) < 0.7 else "○ REC"
	osd_cam_label.text = "%s  |  %s" % [dot, _current_cam_caption]

	var mat := camera_feed_texture.material as ShaderMaterial
	if mat != null:
		var base_inter := 0.08 + GameState.weight_interference * 0.55
		if _current_is_mimic:
			base_inter = maxf(base_inter, 0.52)
		mat.set_shader_parameter("interference_strength", clampf(base_inter, 0.06, 0.95))

	if GameState.weight_sensory > 0.22 and randf() < GameState.weight_sensory * 0.04:
		phantom_shadow.visible = true
		var area_w := maxf(camera_feed_texture.size.x - 100.0, 200.0)
		var area_h := maxf(camera_feed_texture.size.y - 160.0, 120.0)
		phantom_shadow.position = Vector2(randf_range(24.0, area_w), randf_range(40.0, area_h))
	elif randf() < 0.15:
		phantom_shadow.visible = false

func _on_shift_time_updated(_minutes: int, formatted: String) -> void:
	var sig_text := "60Hz 强干扰" if _current_is_mimic else ("轻度噪点" if GameState.weight_interference > 0.35 else "SIGNAL STABLE")
	osd_time_label.text = "LIVE  %s  |  %s" % [formatted, sig_text]

func _set_camera_feed_by_id(cam_id: String) -> void:
	_current_cam_caption = cam_id if not cam_id.is_empty() else "CAM-01 住院部三楼走廊（待机轮巡）"
	var chosen: Texture2D = CAM_TEXTURES["CAM-01"]
	for prefix in CAM_TEXTURES:
		if cam_id.begins_with(prefix):
			chosen = CAM_TEXTURES[prefix]
			break
	camera_feed_texture.texture = chosen

func _on_active_anomalies_changed(active_list: Array) -> void:
	anomaly_list.clear()
	queue_header.text = "▣  实时异常监控告警队列 (%d)" % active_list.size()
	for a in active_list:
		var rem := int(a.get("remaining_minutes", 0))
		anomaly_list.add_item("[%s] %s (剩余%dm)" % [a.get("camera_id", ""), a.get("title", ""), rem])
	if active_list.is_empty():
		_selected_index = -1
		_current_is_mimic = false
		_set_camera_feed_by_id("")
		camera_title.text = "当前无待处置异常（等待波次投放）"
		feed_text.text = "  [ 监控链路正常 · 等待下一波次异常告警 ]"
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
	var cam_id := str(a.get("camera_id", ""))
	var cat := str(a.get("category", ""))
	_current_is_mimic = (cat == "mimic")
	_set_camera_feed_by_id(cam_id)
	_on_shift_time_updated(int(GameState.shift_minutes), GameState.get_formatted_time())

	camera_title.text = "%s — %s" % [cam_id, a.get("title", "")]
	feed_text.text = "  [ 告警锁定：%s | 剩余处置时间 %.0f 分钟 ]" % [str(a.get("id", "")), float(a.get("remaining_minutes", 0.0))]
	description_label.text = "分类：%s | 剩余处置时间：%.0f 分钟\n详情：%s" % [
		cat,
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
	var unlocked_id := GameState.unlock_next_clue_in_tier("A1")
	if unlocked_id.is_empty():
		unlocked_id = GameState.unlock_next_clue_in_tier("A2")
	if unlocked_id.is_empty():
		sniffer_output.append_text("\n> [扫描完成] 当前阶段可嗅探的 A1/A2 基础加密残片已全部归档，请在【线索管理器】中进一步交叉核验。")
	else:
		var cl := DataManager.get_clue(unlocked_id)
		sniffer_output.append_text("\n> [捕获] 截获地下实验残片 -> 已解锁线索 [%s] %s！" % [unlocked_id, str(cl.get("title", ""))])
