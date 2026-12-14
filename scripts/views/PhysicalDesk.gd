extends Control
## 下视角：保安室物理桌面（v2.0：绝对真实锚点，永不受认知幻觉污染；手机亲友消息可触发精力回复）

@onready var btn_phone: Button = $Margin/Grid/ToolsCard/ToolsPanel/BtnPhone
@onready var btn_breaker: Button = $Margin/Grid/ToolsCard/ToolsPanel/BtnBreaker
@onready var btn_smartphone: Button = $Margin/Grid/ToolsCard/ToolsPanel/BtnSmartphone
@onready var feedback: RichTextLabel = $Margin/Grid/ToolsCard/ToolsPanel/DeskFeedback

var _replied_family_this_night: bool = false

func _ready() -> void:
	EventBus.night_completed.connect(func(_n): _replied_family_this_night = false)
	btn_phone.pressed.connect(func():
		feedback.text = "[color=#f59e9e]【红色内线座机】[/color]\n听筒里只有轻微电流声，暂无分机来电。"
	)
	btn_breaker.pressed.connect(func():
		feedback.text = "[color=#facc15]【物理电闸盒】[/color]\n当前总负载 [b]%d / %d[/b]，保险丝完好，表盘读数为真实物理值。" % [GameState.power_load, GameState.power_limit]
	)
	btn_smartphone.pressed.connect(func():
		if not _replied_family_this_night:
			_replied_family_this_night = true
			GameState.apply_external_energy_reward(15.0, 0.0)
			feedback.text = "[color=#60d5fa]【个人智能手机】[/color]\n回复了院外亲友的深夜关心消息：“第一天上夜班注意安全，撑不住就辞职，别硬扛。”\n[color=#4ade80]（精神稍振，当前精力 +15）[/color]"
		else:
			feedback.text = "[color=#60d5fa]【个人智能手机】[/color]\n已回复过本夜亲友消息，暂无新通知。"
	)
