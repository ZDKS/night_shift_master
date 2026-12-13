extends Control
## 上/右视角：物理传递窗与百叶窗（v2.0：纸质工牌钢印永不受幻觉污染 + 夜宵/热饮补给回复与扩充上限）

@onready var status_label: Label = $Center/Box/WindowFrame/WindowStatusLabel
@onready var btn_toggle_blinds: Button = $Center/Box/ButtonRow/BtnToggleBlinds
@onready var btn_inspect_badge: Button = $Center/Box/ButtonRow/BtnInspectBadge
@onready var btn_take_supply: Button = $Center/Box/ButtonRow/BtnTakeSupply

var _blinds_open: bool = false
var _supply_taken_this_night: bool = false

func _ready() -> void:
	btn_toggle_blinds.pressed.connect(_on_toggle_blinds)
	btn_inspect_badge.pressed.connect(_on_inspect_badge)
	btn_take_supply.pressed.connect(_on_take_supply)
	EventBus.night_completed.connect(func(_n): _supply_taken_this_night = false)

func _on_toggle_blinds() -> void:
	_blinds_open = not _blinds_open
	if _blinds_open:
		status_label.text = "百叶窗状态：已拉开\n窗外走廊灯光微弱，可查验纸质工牌钢印或接收同事送来的热饮补给。"
	else:
		status_label.text = "百叶窗状态：已拉下\n物理遮蔽已生效。"

func _on_inspect_badge() -> void:
	if not _blinds_open:
		status_label.text = "请先拉开百叶窗再核验传递窗外的纸质工作牌。"
		return
	status_label.text = "核验完成（物理实体不受认知幻觉污染）：照片底色为标准浅蓝，钢印清晰，未发现伪造痕迹。"

func _on_take_supply() -> void:
	if not _blinds_open:
		status_label.text = "请先拉开百叶窗再接收传递窗外的夜宵/热饮补给。"
		return
	if _supply_taken_this_night:
		status_label.text = "本夜的传递窗补给已领取。"
		return
	_supply_taken_this_night = true
	GameState.apply_external_energy_reward(20.0, 10.0)
	status_label.text = "已接收热饮与夜宵！精力回升，总精力上限永久扩充至 %.0f。" % GameState.energy_max
