extends Control
## 上/右视角：物理传递窗与百叶窗（v2.0：纸质工牌钢印永不受幻觉污染 + 夜宵/热饮补给回复与扩充上限）

const TEX_CLOSED: Texture2D = preload("res://assets/ui/bg_window_closed.jpg")
const TEX_OPEN: Texture2D = preload("res://assets/ui/bg_window_open.jpg")

@onready var window_texture: TextureRect = $Margin/Box/WindowPanel/WindowFrame/WindowTexture
@onready var status_label: Label = $Margin/Box/WindowPanel/WindowFrame/StatusOverlay/WindowStatusLabel
@onready var btn_toggle_blinds: Button = $Margin/Box/ButtonRow/BtnToggleBlinds
@onready var btn_inspect_badge: Button = $Margin/Box/ButtonRow/BtnInspectBadge
@onready var btn_take_supply: Button = $Margin/Box/ButtonRow/BtnTakeSupply

var _blinds_open: bool = false
var _supply_taken_this_night: bool = false

func _ready() -> void:
	btn_toggle_blinds.pressed.connect(_on_toggle_blinds)
	btn_inspect_badge.pressed.connect(_on_inspect_badge)
	btn_take_supply.pressed.connect(_on_take_supply)
	EventBus.night_completed.connect(func(_n): _supply_taken_this_night = false)
	_apply_blinds_visual(false)

func _apply_blinds_visual(animate: bool = true) -> void:
	window_texture.texture = TEX_OPEN if _blinds_open else TEX_CLOSED
	btn_toggle_blinds.text = "↕  拉下百叶窗" if _blinds_open else "↕  拉开百叶窗"
	if animate:
		window_texture.modulate = Color(0.55, 0.65, 0.68, 1.0)
		var tw := create_tween()
		tw.tween_property(window_texture, "modulate", Color(1, 1, 1, 1), 0.22)

func _on_toggle_blinds() -> void:
	_blinds_open = not _blinds_open
	_apply_blinds_visual(true)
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
