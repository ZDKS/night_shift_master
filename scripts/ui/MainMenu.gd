extends Control

@onready var start_button: Button = $CenterContainer/MenuCard/VBoxContainer/StartButton
@onready var manager_button: Button = $CenterContainer/MenuCard/VBoxContainer/ManagerButton
@onready var quit_button: Button = $CenterContainer/MenuCard/VBoxContainer/QuitButton
@onready var rec_status_label: Label = $TopStatusBar/TopRow/RecStatusLabel
@onready var menu_card: PanelContainer = $CenterContainer/MenuCard

var _blink_timer: float = 0.0

func _ready() -> void:
	start_button.pressed.connect(_on_start_pressed)
	manager_button.pressed.connect(_on_manager_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	# 轻微入场淡入
	menu_card.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(menu_card, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	_blink_timer += delta
	if fmod(_blink_timer, 1.2) < 0.7:
		rec_status_label.text = "● REC  |  CAM-NODE: ONLINE"
	else:
		rec_status_label.text = "○ REC  |  CAM-NODE: ONLINE"

func _on_start_pressed() -> void:
	GameState.reset_new_game()
	get_tree().change_scene_to_file("res://scenes/main/SecurityRoom.tscn")

func _on_manager_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/ClueEventManager.tscn")

func _on_quit_pressed() -> void:
	get_tree().quit()
