extends Control
## 线索、人物关系与人物事件可视化管理界面
## 支持：
## 1. 线索库（A1-A4 地下实验 / B1-B3 伪人入侵）进度看板、筛选、解锁切换与增删改写回 JSON
## 2. 人物关系网（14 名核心/暗线/院外/可晋升 NPC）好感度滑块、状态切换与增删改写回 JSON
## 3. 人物事件时间轴（第 1~8 夜）筛选、分支模拟触发测试与增删改写回 JSON
## 4. 可视化关系图谱（NPC <-> Event <-> Clue 交互连线画布）

signal close_requested

var is_overlay_mode: bool = false

# 顶部统计与状态提示
var _stats_label: Label
var _status_toast: Label
var _tabs: TabContainer

# --- Tab 1: 线索管理 ---
var _clue_tier_bars: Dictionary = {} # tier -> ProgressBar
var _clue_tier_labels: Dictionary = {}
var _clue_search: LineEdit
var _clue_track_filter: OptionButton
var _clue_tier_filter: OptionButton
var _clue_unlock_filter: OptionButton
var _clue_list: ItemList
var _filtered_clues: Array[Dictionary] = []
var _selected_clue_id: String = ""

var _ce_id: LineEdit
var _ce_title: LineEdit
var _ce_track: OptionButton
var _ce_tier: OptionButton
var _ce_stage: SpinBox
var _ce_verify_level: SpinBox
var _ce_nights: LineEdit
var _ce_unlocked: CheckBox
var _ce_summary: TextEdit
var _ce_steps: TextEdit
var _ce_npcs: LineEdit
var _ce_events: LineEdit

# --- Tab 2: 人物管理 ---
var _npc_search: LineEdit
var _npc_circle_filter: OptionButton
var _npc_list: ItemList
var _filtered_npcs: Array[Dictionary] = []
var _selected_npc_id: String = ""

var _ne_id: LineEdit
var _ne_name: LineEdit
var _ne_role: LineEdit
var _ne_circle: OptionButton
var _ne_tag: LineEdit
var _ne_affinity_slider: HSlider
var _ne_affinity_label: Label
var _ne_grade_label: Label
var _ne_alive: CheckBox
var _ne_replaced: CheckBox
var _ne_promotable: CheckBox
var _ne_promoted: CheckBox
var _ne_personality: TextEdit
var _ne_plus: TextEdit
var _ne_minus: TextEdit
var _ne_reward: TextEdit
var _ne_refusal: TextEdit
var _ne_night8: TextEdit
var _ne_clues: LineEdit

# --- Tab 3: 人物事件管理 ---
var _ev_search: LineEdit
var _ev_night_filter: OptionButton
var _ev_type_filter: OptionButton
var _ev_list: ItemList
var _filtered_events: Array[Dictionary] = []
var _selected_event_id: String = ""

var _ee_id: LineEdit
var _ee_title: LineEdit
var _ee_type: OptionButton
var _ee_night_min: SpinBox
var _ee_night_max: SpinBox
var _ee_trigger_min: SpinBox
var _ee_min_aff: SpinBox
var _ee_npcs: LineEdit
var _ee_req_clues: LineEdit
var _ee_desc: TextEdit
var _ee_refusal: TextEdit
var _ee_choices_box: VBoxContainer
var _ee_choices_json: TextEdit
var _ee_sim_result: RichTextLabel

# --- Tab 4: 关系图谱 ---
var _graph_canvas: RelationGraphCanvas
var _graph_inspector: RichTextLabel
var _graph_jump_btn: Button
var _graph_selected_type: String = ""
var _graph_selected_id: String = ""

func _ready() -> void:
	_build_ui()
	_connect_bus_signals()
	refresh_all()

func _connect_bus_signals() -> void:
	EventBus.clue_unlocked.connect(func(_cid): refresh_all())
	EventBus.npc_state_changed.connect(func(_nid): refresh_all())
	EventBus.character_event_resolved.connect(func(_eid, _cid, _txt): refresh_all())

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.032, 0.043, 0.058, 0.98)
	add_child(bg)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 8)
	add_child(root_vbox)

	# 1. 顶部栏
	var top_panel := PanelContainer.new()
	top_panel.custom_minimum_size = Vector2(0, 64)
	root_vbox.add_child(top_panel)

	var top_margin := MarginContainer.new()
	top_margin.add_theme_constant_override("margin_left", 16)
	top_margin.add_theme_constant_override("margin_right", 16)
	top_margin.add_theme_constant_override("margin_top", 8)
	top_margin.add_theme_constant_override("margin_bottom", 8)
	top_panel.add_child(top_margin)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top_margin.add_child(top_row)

	var title_lbl := Label.new()
	title_lbl.text = "夜班：行为异常 · 线索 / 人物 / 事件可视化管理器"
	title_lbl.add_theme_font_size_override("font_size", 21)
	title_lbl.add_theme_color_override("font_color", Color(0.42, 0.88, 0.84, 1.0))
	top_row.add_child(title_lbl)

	_stats_label = Label.new()
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.add_theme_font_size_override("font_size", 14)
	_stats_label.add_theme_color_override("font_color", Color(0.84, 0.89, 0.94, 1.0))
	top_row.add_child(_stats_label)

	var btn_reload := Button.new()
	btn_reload.text = "重新加载 JSON"
	btn_reload.pressed.connect(_on_reload_all_json)
	top_row.add_child(btn_reload)

	var btn_save_all := Button.new()
	btn_save_all.text = "全部保存至 JSON"
	btn_save_all.pressed.connect(_on_save_all_json)
	top_row.add_child(btn_save_all)

	var btn_close := Button.new()
	btn_close.text = "关闭 / 返回"
	btn_close.custom_minimum_size = Vector2(110, 0)
	btn_close.pressed.connect(_on_close_pressed)
	top_row.add_child(btn_close)

	# 2. 主标签页容器
	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_bottom", 8)
	root_vbox.add_child(body_margin)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(tab_idx):
		if tab_idx == 3 and _graph_canvas != null:
			_graph_canvas.rebuild_graph()
	)
	body_margin.add_child(_tabs)

	_build_clue_tab()
	_build_npc_tab()
	_build_event_tab()
	_build_graph_tab()

	# 3. 底部状态提示条
	var footer := PanelContainer.new()
	footer.custom_minimum_size = Vector2(0, 32)
	root_vbox.add_child(footer)
	_status_toast = Label.new()
	_status_toast.text = "  就绪：已加载 doc_02 线索库、doc_03 人物关系网与完整 8 夜人物事件表。"
	_status_toast.add_theme_font_size_override("font_size", 13)
	_status_toast.add_theme_color_override("font_color", Color(0.55, 0.90, 0.72, 1.0))
	footer.add_child(_status_toast)

# ==============================================================================
# TAB 1: 线索库可视化管理
# ==============================================================================
func _build_clue_tab() -> void:
	var root := VBoxContainer.new()
	root.name = "线索库管理 (A1-A4 / B1-B3)"
	root.add_theme_constant_override("separation", 10)
	_tabs.add_child(root)

	# 分级进度看板
	var board := HBoxContainer.new()
	board.add_theme_constant_override("separation", 10)
	root.add_child(board)

	for tier in ["A1", "A2", "A3", "A4", "B1", "B2", "B3"]:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		board.add_child(card)
		var vb := VBoxContainer.new()
		card.add_child(vb)
		var lbl := Label.new()
		lbl.text = "%s: 0/0" % tier
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.74, 0.34, 1.0) if tier.begins_with("A") else Color(0.90, 0.48, 0.78, 1.0))
		vb.add_child(lbl)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 14)
		pb.show_percentage = false
		vb.add_child(pb)
		_clue_tier_labels[tier] = lbl
		_clue_tier_bars[tier] = pb

	# 筛选工具栏
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	root.add_child(filter_row)

	_clue_search = LineEdit.new()
	_clue_search.placeholder_text = "搜索线索 ID / 标题 / 关键词..."
	_clue_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clue_search.text_changed.connect(func(_t): _refresh_clue_list())
	filter_row.add_child(_clue_search)

	_clue_track_filter = OptionButton.new()
	_clue_track_filter.add_item("全部轨道", 0)
	_clue_track_filter.add_item("地下实验 (A)", 1)
	_clue_track_filter.add_item("伪人入侵 (B)", 2)
	_clue_track_filter.item_selected.connect(func(_i): _refresh_clue_list())
	filter_row.add_child(_clue_track_filter)

	_clue_tier_filter = OptionButton.new()
	for t in ["全部层级", "A1", "A2", "A3", "A4", "B1", "B2", "B3"]:
		_clue_tier_filter.add_item(t)
	_clue_tier_filter.item_selected.connect(func(_i): _refresh_clue_list())
	filter_row.add_child(_clue_tier_filter)

	_clue_unlock_filter = OptionButton.new()
	_clue_unlock_filter.add_item("全部状态", 0)
	_clue_unlock_filter.add_item("仅已解锁", 1)
	_clue_unlock_filter.add_item("仅未解锁", 2)
	_clue_unlock_filter.item_selected.connect(func(_i): _refresh_clue_list())
	filter_row.add_child(_clue_unlock_filter)

	var btn_add := Button.new()
	btn_add.text = "+ 新增线索"
	btn_add.pressed.connect(_on_add_clue)
	filter_row.add_child(btn_add)

	# 左右分栏
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 460
	root.add_child(split)

	_clue_list = ItemList.new()
	_clue_list.custom_minimum_size = Vector2(360, 0)
	_clue_list.item_selected.connect(_on_clue_selected)
	split.add_child(_clue_list)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 8)
	scroll.add_child(form)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	form.add_child(row1)
	_ce_id = _add_labeled_line_edit(row1, "线索 ID", 130)
	_ce_title = _add_labeled_line_edit(row1, "线索标题", 320)
	_ce_unlocked = CheckBox.new()
	_ce_unlocked.text = "当前已解锁"
	_ce_unlocked.toggled.connect(func(on):
		if _selected_clue_id != "":
			GameState.set_clue_unlocked(_selected_clue_id, on)
	)
	row1.add_child(_ce_unlocked)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	form.add_child(row2)
	_ce_track = _add_labeled_option(row2, "叙事轨道", ["lab", "mimic"])
	_ce_tier = _add_labeled_option(row2, "层级", ["A1", "A2", "A3", "A4", "B1", "B2", "B3"])
	_ce_stage = _add_labeled_spin(row2, "阶段 (1-3)", 1, 3)
	_ce_verify_level = _add_labeled_spin(row2, "交叉认证重数", 1, 3)
	_ce_nights = _add_labeled_line_edit(row2, "投放夜次 (逗号分隔)", 140)

	_ce_summary = _add_labeled_text_edit(form, "线索核心摘要", 72)
	_ce_steps = _add_labeled_text_edit(form, "多重交叉核验步骤（每行一步）", 125)

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 10)
	form.add_child(row3)
	_ce_npcs = _add_labeled_line_edit(row3, "关联人物 IDs (逗号分隔)", 260)
	_ce_events = _add_labeled_line_edit(row3, "关联事件 IDs (逗号分隔)", 260)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	form.add_child(act_row)
	var btn_apply := Button.new()
	btn_apply.text = "应用修改并保存 clues.json"
	btn_apply.pressed.connect(_on_save_clue_edit)
	act_row.add_child(btn_apply)
	var btn_del := Button.new()
	btn_del.text = "删除此线索"
	btn_del.pressed.connect(_on_delete_clue)
	act_row.add_child(btn_del)

# ==============================================================================
# TAB 2: 人物关系与好感度管理
# ==============================================================================
func _build_npc_tab() -> void:
	var root := VBoxContainer.new()
	root.name = "人物关系与好感度 (14)"
	root.add_theme_constant_override("separation", 10)
	_tabs.add_child(root)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	root.add_child(filter_row)

	_npc_search = LineEdit.new()
	_npc_search.placeholder_text = "搜索人物姓名 / 身份 / 标签..."
	_npc_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_npc_search.text_changed.connect(func(_t): _refresh_npc_list())
	filter_row.add_child(_npc_search)

	_npc_circle_filter = OptionButton.new()
	_npc_circle_filter.add_item("全部圈层", 0)
	_npc_circle_filter.add_item("院内核心 (hospital_core)", 1)
	_npc_circle_filter.add_item("院内暗线 (hospital_shadow)", 2)
	_npc_circle_filter.add_item("院外生活圈 (outside_life)", 3)
	_npc_circle_filter.add_item("可晋升 NPC (promotable)", 4)
	_npc_circle_filter.item_selected.connect(func(_i): _refresh_npc_list())
	filter_row.add_child(_npc_circle_filter)

	var btn_add := Button.new()
	btn_add.text = "+ 新增人物"
	btn_add.pressed.connect(_on_add_npc)
	filter_row.add_child(btn_add)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 420
	root.add_child(split)

	_npc_list = ItemList.new()
	_npc_list.custom_minimum_size = Vector2(340, 0)
	_npc_list.item_selected.connect(_on_npc_selected)
	split.add_child(_npc_list)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 8)
	scroll.add_child(form)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	form.add_child(row1)
	_ne_id = _add_labeled_line_edit(row1, "人物 ID", 150)
	_ne_name = _add_labeled_line_edit(row1, "姓名", 150)
	_ne_role = _add_labeled_line_edit(row1, "职业 / 身份", 220)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	form.add_child(row2)
	_ne_circle = _add_labeled_option(row2, "所属圈层", ["hospital_core", "hospital_shadow", "outside_life", "promotable"])
	_ne_tag = _add_labeled_line_edit(row2, "叙事定位标签", 320)

	# 好感度可视化条
	var aff_panel := PanelContainer.new()
	form.add_child(aff_panel)
	var aff_row := HBoxContainer.new()
	aff_row.add_theme_constant_override("separation", 10)
	aff_panel.add_child(aff_row)

	var btn_m10 := Button.new()
	btn_m10.text = "-10"
	btn_m10.pressed.connect(func(): _adjust_selected_npc_affinity(-10))
	aff_row.add_child(btn_m10)

	_ne_affinity_slider = HSlider.new()
	_ne_affinity_slider.min_value = 0
	_ne_affinity_slider.max_value = 100
	_ne_affinity_slider.step = 1
	_ne_affinity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ne_affinity_slider.value_changed.connect(_on_npc_affinity_slider_changed)
	aff_row.add_child(_ne_affinity_slider)

	var btn_p10 := Button.new()
	btn_p10.text = "+10"
	btn_p10.pressed.connect(func(): _adjust_selected_npc_affinity(10))
	aff_row.add_child(btn_p10)

	_ne_affinity_label = Label.new()
	_ne_affinity_label.text = "50 / 100"
	_ne_affinity_label.custom_minimum_size = Vector2(72, 0)
	aff_row.add_child(_ne_affinity_label)

	_ne_grade_label = Label.new()
	_ne_grade_label.text = "【信任 / 默契】"
	aff_row.add_child(_ne_grade_label)

	# 状态勾选框
	var state_row := HBoxContainer.new()
	state_row.add_theme_constant_override("separation", 18)
	form.add_child(state_row)
	_ne_alive = CheckBox.new()
	_ne_alive.text = "存活 (alive)"
	_ne_alive.toggled.connect(func(v):
		if _selected_npc_id != "":
			GameState.set_npc_field(_selected_npc_id, "alive", v)
	)
	state_row.add_child(_ne_alive)

	_ne_replaced = CheckBox.new()
	_ne_replaced.text = "已被伪人替换 (replaced)"
	_ne_replaced.toggled.connect(func(v):
		if _selected_npc_id != "":
			GameState.set_npc_field(_selected_npc_id, "replaced", v)
	)
	state_row.add_child(_ne_replaced)

	_ne_promotable = CheckBox.new()
	_ne_promotable.text = "可晋升非核心 NPC (≥70)"
	state_row.add_child(_ne_promotable)

	_ne_promoted = CheckBox.new()
	_ne_promoted.text = "已晋升为核心盟友 (promoted)"
	_ne_promoted.toggled.connect(func(v):
		if _selected_npc_id != "":
			GameState.set_npc_field(_selected_npc_id, "promoted", v)
	)
	state_row.add_child(_ne_promoted)

	_ne_personality = _add_labeled_text_edit(form, "性格与核心背景", 58)
	var trig_row := HBoxContainer.new()
	trig_row.add_theme_constant_override("separation", 10)
	form.add_child(trig_row)
	var plus_vb := VBoxContainer.new()
	plus_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trig_row.add_child(plus_vb)
	_ne_plus = _add_labeled_text_edit(plus_vb, "加分机制（每行一条）", 82)
	var minus_vb := VBoxContainer.new()
	minus_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trig_row.add_child(minus_vb)
	_ne_minus = _add_labeled_text_edit(minus_vb, "减分与崩塌条件（每行一条）", 82)

	_ne_reward = _add_labeled_text_edit(form, "晋升 / 关键回报", 58)
	_ne_refusal = _add_labeled_text_edit(form, "好感度过低 (<25) 危机拒绝表现", 64)
	_ne_night8 = _add_labeled_text_edit(form, "第 8 夜支援机制", 56)
	_ne_clues = _add_labeled_line_edit(form, "关联线索 IDs (逗号分隔)", 400)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	form.add_child(act_row)
	var btn_save := Button.new()
	btn_save.text = "应用修改并保存 npcs.json"
	btn_save.pressed.connect(_on_save_npc_edit)
	act_row.add_child(btn_save)
	var btn_del := Button.new()
	btn_del.text = "删除此人物"
	btn_del.pressed.connect(_on_delete_npc)
	act_row.add_child(btn_del)

# ==============================================================================
# TAB 3: 人物事件时间轴与分支管理
# ==============================================================================
func _build_event_tab() -> void:
	var root := VBoxContainer.new()
	root.name = "人物事件时间轴 (N1-N8)"
	root.add_theme_constant_override("separation", 10)
	_tabs.add_child(root)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	root.add_child(filter_row)

	_ev_search = LineEdit.new()
	_ev_search.placeholder_text = "搜索事件 ID / 标题 / 人物..."
	_ev_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ev_search.text_changed.connect(func(_t): _refresh_event_list())
	filter_row.add_child(_ev_search)

	_ev_night_filter = OptionButton.new()
	_ev_night_filter.add_item("全部夜次 (1-8)", 0)
	for n in range(1, 9):
		_ev_night_filter.add_item("第 %d 夜" % n, n)
	_ev_night_filter.item_selected.connect(func(_i): _refresh_event_list())
	filter_row.add_child(_ev_night_filter)

	_ev_type_filter = OptionButton.new()
	for tp in ["全部类型", "daily_bond", "promotion", "crisis", "clue_verify", "climax", "lure"]:
		_ev_type_filter.add_item(tp)
	_ev_type_filter.item_selected.connect(func(_i): _refresh_event_list())
	filter_row.add_child(_ev_type_filter)

	var btn_add := Button.new()
	btn_add.text = "+ 新增人物事件"
	btn_add.pressed.connect(_on_add_event)
	filter_row.add_child(btn_add)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 460
	root.add_child(split)

	_ev_list = ItemList.new()
	_ev_list.custom_minimum_size = Vector2(360, 0)
	_ev_list.item_selected.connect(_on_event_selected)
	split.add_child(_ev_list)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)

	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 8)
	scroll.add_child(form)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	form.add_child(row1)
	_ee_id = _add_labeled_line_edit(row1, "事件 ID", 200)
	_ee_title = _add_labeled_line_edit(row1, "事件标题", 320)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	form.add_child(row2)
	_ee_type = _add_labeled_option(row2, "事件类型", ["daily_bond", "promotion", "crisis", "clue_verify", "climax", "lure"])
	_ee_night_min = _add_labeled_spin(row2, "起始夜", 1, 8)
	_ee_night_max = _add_labeled_spin(row2, "结束夜", 1, 8)
	_ee_trigger_min = _add_labeled_spin(row2, "触发分钟(0-360)", 0, 360)
	_ee_min_aff = _add_labeled_spin(row2, "最低好感", 0, 100)

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 10)
	form.add_child(row3)
	_ee_npcs = _add_labeled_line_edit(row3, "关联人物 IDs", 250)
	_ee_req_clues = _add_labeled_line_edit(row3, "前置线索 IDs", 250)

	_ee_desc = _add_labeled_text_edit(form, "事件剧情描述", 72)
	_ee_refusal = _add_labeled_text_edit(form, "好感不足 (<25) 拒绝表现 / 失败后果", 54)

	# 分支交互预览与实时模拟触发区
	var sim_header := Label.new()
	sim_header.text = "分支选项预览与实时模拟触发（点击直接更新好感/线索状态）："
	sim_header.add_theme_color_override("font_color", Color(0.45, 0.90, 0.72, 1.0))
	form.add_child(sim_header)

	_ee_choices_box = VBoxContainer.new()
	_ee_choices_box.add_theme_constant_override("separation", 6)
	form.add_child(_ee_choices_box)

	_ee_sim_result = RichTextLabel.new()
	_ee_sim_result.custom_minimum_size = Vector2(0, 58)
	_ee_sim_result.bbcode_enabled = true
	_ee_sim_result.text = "[color=gray]点击上方任意事件分支即可模拟结算，实时验证好感度变化与线索解锁效果。[/color]"
	form.add_child(_ee_sim_result)

	_ee_choices_json = _add_labeled_text_edit(form, "分支配置 JSON（高级编辑）", 120)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	form.add_child(act_row)
	var btn_save := Button.new()
	btn_save.text = "应用修改并保存 character_events.json"
	btn_save.pressed.connect(_on_save_event_edit)
	act_row.add_child(btn_save)
	var btn_reset_done := Button.new()
	btn_reset_done.text = "重置该事件完成状态"
	btn_reset_done.pressed.connect(func():
		if _selected_event_id != "":
			GameState.completed_events.erase(_selected_event_id)
			refresh_all()
			_toast("已重置事件 %s 的完成状态。" % _selected_event_id)
	)
	act_row.add_child(btn_reset_done)
	var btn_del := Button.new()
	btn_del.text = "删除此事件"
	btn_del.pressed.connect(_on_delete_event)
	act_row.add_child(btn_del)

# ==============================================================================
# TAB 4: 可视化关系图谱
# ==============================================================================
func _build_graph_tab() -> void:
	var root := VBoxContainer.new()
	root.name = "可视化关系图谱"
	root.add_theme_constant_override("separation", 8)
	_tabs.add_child(root)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	root.add_child(bar)

	var track_opt := OptionButton.new()
	track_opt.add_item("图谱轨道：全部", 0)
	track_opt.add_item("仅地下实验 (A)", 1)
	track_opt.add_item("仅伪人入侵 (B)", 2)
	track_opt.item_selected.connect(func(i):
		_graph_canvas.filter_track = ["all", "lab", "mimic"][i]
		_graph_canvas.rebuild_graph()
	)
	bar.add_child(track_opt)

	var night_opt := OptionButton.new()
	night_opt.add_item("图谱夜次：全部", 0)
	for n in range(1, 9):
		night_opt.add_item("第 %d 夜" % n, n)
	night_opt.item_selected.connect(func(i):
		_graph_canvas.filter_night = i
		_graph_canvas.rebuild_graph()
	)
	bar.add_child(night_opt)

	var chk_only := CheckBox.new()
	chk_only.text = "仅显示已解锁线索 / 已完成事件"
	chk_only.toggled.connect(func(on):
		_graph_canvas.filter_unlocked_only = on
		_graph_canvas.rebuild_graph()
	)
	bar.add_child(chk_only)

	var btn_reset := Button.new()
	btn_reset.text = "重置画布视角"
	btn_reset.pressed.connect(func(): _graph_canvas.reset_view())
	bar.add_child(btn_reset)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 1240
	root.add_child(split)

	_graph_canvas = RelationGraphCanvas.new()
	_graph_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph_canvas.node_selected.connect(_on_graph_node_selected)
	split.add_child(_graph_canvas)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(300, 0)
	side.add_theme_constant_override("separation", 8)
	split.add_child(side)

	var side_title := Label.new()
	side_title.text = "节点关联详情"
	side_title.add_theme_font_size_override("font_size", 16)
	side_title.add_theme_color_override("font_color", Color(0.45, 0.85, 0.92, 1.0))
	side.add_child(side_title)

	_graph_inspector = RichTextLabel.new()
	_graph_inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph_inspector.bbcode_enabled = true
	_graph_inspector.text = "点击左侧图谱中的任意人物、事件或线索节点，查看其完整关联链路。"
	side.add_child(_graph_inspector)

	_graph_jump_btn = Button.new()
	_graph_jump_btn.text = "跳转到对应编辑页"
	_graph_jump_btn.disabled = true
	_graph_jump_btn.pressed.connect(_on_graph_jump_pressed)
	side.add_child(_graph_jump_btn)

# ==============================================================================
# 数据刷新逻辑
# ==============================================================================
func refresh_all() -> void:
	_refresh_stats()
	_refresh_clue_list()
	_refresh_npc_list()
	_refresh_event_list()
	if _graph_canvas != null:
		_graph_canvas.rebuild_graph()

func _refresh_stats() -> void:
	var total_clues := DataManager.clues.size()
	var unlocked_total := 0
	var a_unlocked := 0
	var a_total := 0
	var b_unlocked := 0
	var b_total := 0
	var tier_counts: Dictionary = {}
	var tier_unlocked: Dictionary = {}

	for c in DataManager.clues:
		var cid := str(c.get("id", ""))
		var tier := str(c.get("tier", "A1"))
		var track := str(c.get("track", "lab"))
		var is_u := GameState.unlocked_clues.has(cid)
		tier_counts[tier] = int(tier_counts.get(tier, 0)) + 1
		if is_u:
			unlocked_total += 1
			tier_unlocked[tier] = int(tier_unlocked.get(tier, 0)) + 1
		if track == "lab":
			a_total += 1
			if is_u:
				a_unlocked += 1
		else:
			b_total += 1
			if is_u:
				b_unlocked += 1

	for tier in _clue_tier_bars.keys():
		var tot := int(tier_counts.get(tier, 0))
		var unl := int(tier_unlocked.get(tier, 0))
		var pb: ProgressBar = _clue_tier_bars[tier]
		pb.max_value = maxf(1.0, float(tot))
		pb.value = float(unl)
		var lbl: Label = _clue_tier_labels[tier]
		lbl.text = "%s: %d/%d" % [tier, unl, tot]

	var alive_cnt := 0
	var promoted_cnt := 0
	for npc in DataManager.npcs:
		var st: Dictionary = GameState.npc_states.get(str(npc.get("id", "")), npc)
		if bool(st.get("alive", true)) and not bool(st.get("replaced", false)):
			alive_cnt += 1
		if bool(st.get("promoted", false)):
			promoted_cnt += 1

	_stats_label.text = "线索 %d/%d (实验A %d/%d | 伪人B %d/%d)  ·  存活人物 %d/%d (晋升 %d)  ·  已结算事件 %d/%d" % [
		unlocked_total, total_clues, a_unlocked, a_total, b_unlocked, b_total,
		alive_cnt, DataManager.npcs.size(), promoted_cnt,
		GameState.completed_events.size(), DataManager.character_events.size()
	]

func _refresh_clue_list() -> void:
	_clue_list.clear()
	_filtered_clues.clear()
	var q := _clue_search.text.strip_edges().to_lower()
	var track_idx := _clue_track_filter.selected
	var tier_text := _clue_tier_filter.get_item_text(_clue_tier_filter.selected)
	var unl_idx := _clue_unlock_filter.selected

	var select_row := -1
	for c in DataManager.clues:
		var cid := str(c.get("id", ""))
		var title := str(c.get("title", ""))
		var track := str(c.get("track", "lab"))
		var tier := str(c.get("tier", "A1"))
		var is_u := GameState.unlocked_clues.has(cid)

		if track_idx == 1 and track != "lab":
			continue
		if track_idx == 2 and track != "mimic":
			continue
		if tier_text != "全部层级" and tier != tier_text:
			continue
		if unl_idx == 1 and not is_u:
			continue
		if unl_idx == 2 and is_u:
			continue
		if not q.is_empty():
			var hay := (cid + " " + title + " " + str(c.get("summary", ""))).to_lower()
			if not hay.contains(q):
				continue

		var row_idx := _filtered_clues.size()
		_filtered_clues.append(c)
		var mark := "★" if is_u else "○"
		_clue_list.add_item("%s [%s] %s  (%d重认证)" % [mark, cid, title, int(c.get("cross_verify_level", 1))])
		if cid == _selected_clue_id:
			select_row = row_idx

	if select_row != -1:
		_clue_list.select(select_row)
		_load_clue_into_form(_filtered_clues[select_row])
	elif not _filtered_clues.is_empty():
		_clue_list.select(0)
		_load_clue_into_form(_filtered_clues[0])

func _on_clue_selected(idx: int) -> void:
	if idx < 0 or idx >= _filtered_clues.size():
		return
	_load_clue_into_form(_filtered_clues[idx])

func _load_clue_into_form(c: Dictionary) -> void:
	_selected_clue_id = str(c.get("id", ""))
	_ce_id.text = _selected_clue_id
	_ce_title.text = str(c.get("title", ""))
	_select_option_by_text(_ce_track, str(c.get("track", "lab")))
	_select_option_by_text(_ce_tier, str(c.get("tier", "A1")))
	_ce_stage.value = int(c.get("stage", 1))
	_ce_verify_level.value = int(c.get("cross_verify_level", 1))
	_ce_nights.text = _join_array(c.get("nights", []))
	_ce_unlocked.set_pressed_no_signal(GameState.unlocked_clues.has(_selected_clue_id))
	_ce_summary.text = str(c.get("summary", ""))
	_ce_steps.text = "\n".join(_to_string_array(c.get("verify_steps", [])))
	_ce_npcs.text = _join_array(c.get("related_npcs", []))
	_ce_events.text = _join_array(c.get("related_events", []))

func _on_add_clue() -> void:
	var new_id := "CUSTOM-%02d" % (DataManager.clues.size() + 1)
	var entry := {
		"id": new_id,
		"tier": "A1",
		"track": "lab",
		"title": "新线索条目",
		"summary": "在此填写线索描述...",
		"stage": 1,
		"nights": [1],
		"cross_verify_level": 1,
		"verify_steps": ["第一步核验说明"],
		"related_npcs": [],
		"related_events": [],
		"unlocked": false
	}
	DataManager.clues.append(entry)
	_selected_clue_id = new_id
	refresh_all()
	_toast("已新增线索 %s，编辑完成后请点击保存。" % new_id)

func _on_save_clue_edit() -> void:
	if _selected_clue_id.is_empty():
		return
	var target: Dictionary = DataManager.get_clue(_selected_clue_id)
	if target.is_empty():
		return
	var new_id := _ce_id.text.strip_edges()
	if new_id.is_empty():
		_toast("线索 ID 不能为空！")
		return
	target["id"] = new_id
	target["title"] = _ce_title.text.strip_edges()
	target["track"] = _ce_track.get_item_text(_ce_track.selected)
	target["tier"] = _ce_tier.get_item_text(_ce_tier.selected)
	target["stage"] = int(_ce_stage.value)
	target["cross_verify_level"] = int(_ce_verify_level.value)
	target["nights"] = _parse_int_array(_ce_nights.text)
	target["unlocked"] = _ce_unlocked.button_pressed
	target["summary"] = _ce_summary.text.strip_edges()
	target["verify_steps"] = _parse_lines(_ce_steps.text)
	target["related_npcs"] = _parse_csv(_ce_npcs.text)
	target["related_events"] = _parse_csv(_ce_events.text)

	if new_id != _selected_clue_id:
		var was_u := GameState.unlocked_clues.has(_selected_clue_id)
		GameState.unlocked_clues.erase(_selected_clue_id)
		if was_u:
			GameState.unlocked_clues[new_id] = true
		_selected_clue_id = new_id
	GameState.set_clue_unlocked(_selected_clue_id, _ce_unlocked.button_pressed)

	var ok := DataManager.save_clues()
	refresh_all()
	_toast("已保存线索 %s 至 data/clues.json。" % _selected_clue_id if ok else "已更新内存，但写入 clues.json 失败。")

func _on_delete_clue() -> void:
	if _selected_clue_id.is_empty():
		return
	for i in range(DataManager.clues.size()):
		if str(DataManager.clues[i].get("id", "")) == _selected_clue_id:
			DataManager.clues.remove_at(i)
			break
	GameState.unlocked_clues.erase(_selected_clue_id)
	var old_id := _selected_clue_id
	_selected_clue_id = ""
	DataManager.save_clues()
	refresh_all()
	_toast("已删除线索 %s 并同步至 clues.json。" % old_id)

# ==============================================================================
# 人物关系管理逻辑
# ==============================================================================
func _refresh_npc_list() -> void:
	_npc_list.clear()
	_filtered_npcs.clear()
	var q := _npc_search.text.strip_edges().to_lower()
	var c_idx := _npc_circle_filter.selected
	var circle_map := ["", "hospital_core", "hospital_shadow", "outside_life", "promotable"]
	var circle_filter: String = circle_map[c_idx]

	var select_row := -1
	for npc in DataManager.npcs:
		var nid := str(npc.get("id", ""))
		if circle_filter != "" and str(npc.get("circle", "")) != circle_filter:
			continue
		if not q.is_empty():
			var hay := (nid + " " + str(npc.get("name", "")) + " " + str(npc.get("role", "")) + " " + str(npc.get("tag", ""))).to_lower()
			if not hay.contains(q):
				continue

		var st: Dictionary = GameState.npc_states.get(nid, npc)
		var aff := int(st.get("affinity", 50))
		var badges := ""
		if bool(st.get("replaced", false)):
			badges += " [已替换]"
		if not bool(st.get("alive", true)):
			badges += " [阵亡]"
		if bool(st.get("promoted", false)):
			badges += " [已晋升]"
		if aff < 25:
			badges += " [<25拒劝]"

		var row_idx := _filtered_npcs.size()
		_filtered_npcs.append(npc)
		_npc_list.add_item("%s（%s） | 好感:%d%s" % [str(npc.get("name", nid)), str(npc.get("role", "")), aff, badges])
		if nid == _selected_npc_id:
			select_row = row_idx

	if select_row != -1:
		_npc_list.select(select_row)
		_load_npc_into_form(_filtered_npcs[select_row])
	elif not _filtered_npcs.is_empty():
		_npc_list.select(0)
		_load_npc_into_form(_filtered_npcs[0])

func _on_npc_selected(idx: int) -> void:
	if idx < 0 or idx >= _filtered_npcs.size():
		return
	_load_npc_into_form(_filtered_npcs[idx])

func _load_npc_into_form(npc: Dictionary) -> void:
	_selected_npc_id = str(npc.get("id", ""))
	var st: Dictionary = GameState.npc_states.get(_selected_npc_id, npc)
	_ne_id.text = _selected_npc_id
	_ne_name.text = str(npc.get("name", ""))
	_ne_role.text = str(npc.get("role", ""))
	_select_option_by_text(_ne_circle, str(npc.get("circle", "hospital_core")))
	_ne_tag.text = str(npc.get("tag", ""))

	var aff := int(st.get("affinity", 50))
	_ne_affinity_slider.set_value_no_signal(float(aff))
	_update_affinity_display(aff)

	_ne_alive.set_pressed_no_signal(bool(st.get("alive", true)))
	_ne_replaced.set_pressed_no_signal(bool(st.get("replaced", false)))
	_ne_promotable.set_pressed_no_signal(bool(npc.get("promotable", false)))
	_ne_promoted.set_pressed_no_signal(bool(st.get("promoted", false)))

	_ne_personality.text = str(npc.get("personality", ""))
	_ne_plus.text = "\n".join(_to_string_array(npc.get("plus_triggers", [])))
	_ne_minus.text = "\n".join(_to_string_array(npc.get("minus_triggers", [])))
	_ne_reward.text = str(npc.get("promotion_reward", ""))
	_ne_refusal.text = str(npc.get("crisis_refusal_behavior", ""))
	_ne_night8.text = str(npc.get("night_8_support", ""))
	_ne_clues.text = _join_array(npc.get("related_clues", []))

func _update_affinity_display(aff: int) -> void:
	_ne_affinity_label.text = "%d / 100" % aff
	_ne_grade_label.text = GameState.get_npc_affinity_grade(aff)
	var col := Color(0.32, 0.90, 0.56, 1.0)
	if aff < 25:
		col = Color(0.95, 0.32, 0.34, 1.0)
	elif aff < 50:
		col = Color(0.95, 0.65, 0.25, 1.0)
	elif aff < 80:
		col = Color(0.35, 0.85, 0.92, 1.0)
	_ne_grade_label.add_theme_color_override("font_color", col)

func _on_npc_affinity_slider_changed(val: float) -> void:
	var aff := int(val)
	_update_affinity_display(aff)
	if _selected_npc_id != "":
		GameState.set_npc_field(_selected_npc_id, "affinity", aff)

func _adjust_selected_npc_affinity(delta: int) -> void:
	if _selected_npc_id.is_empty():
		return
	var next_val := clampi(int(_ne_affinity_slider.value) + delta, 0, 100)
	_ne_affinity_slider.value = float(next_val)

func _on_add_npc() -> void:
	var new_id := "npc_%02d" % (DataManager.npcs.size() + 1)
	var entry := {
		"id": new_id,
		"name": "新人物",
		"age": 30,
		"role": "夜班值守人员",
		"circle": "hospital_core",
		"circle_label": "院内工作圈（核心）",
		"tag": "自定义角色",
		"personality": "在此填写人物性格与背景...",
		"promotable": false,
		"promotion_threshold": 70,
		"initial_affinity": 50,
		"affinity": 50,
		"promoted": false,
		"replaced": false,
		"alive": true,
		"plus_triggers": [],
		"minus_triggers": [],
		"promotion_reward": "",
		"crisis_refusal_behavior": "",
		"night_8_support": "",
		"related_clues": []
	}
	DataManager.npcs.append(entry)
	GameState.sync_from_data_manager()
	_selected_npc_id = new_id
	refresh_all()
	_toast("已新增人物 %s。" % new_id)

func _on_save_npc_edit() -> void:
	if _selected_npc_id.is_empty():
		return
	var target: Dictionary = DataManager.get_npc(_selected_npc_id)
	if target.is_empty():
		return
	var new_id := _ne_id.text.strip_edges()
	if new_id.is_empty():
		_toast("人物 ID 不能为空！")
		return
	target["id"] = new_id
	target["name"] = _ne_name.text.strip_edges()
	target["role"] = _ne_role.text.strip_edges()
	target["circle"] = _ne_circle.get_item_text(_ne_circle.selected)
	target["tag"] = _ne_tag.text.strip_edges()
	target["affinity"] = int(_ne_affinity_slider.value)
	target["initial_affinity"] = int(_ne_affinity_slider.value)
	target["alive"] = _ne_alive.button_pressed
	target["replaced"] = _ne_replaced.button_pressed
	target["promotable"] = _ne_promotable.button_pressed
	target["promoted"] = _ne_promoted.button_pressed
	target["personality"] = _ne_personality.text.strip_edges()
	target["plus_triggers"] = _parse_lines(_ne_plus.text)
	target["minus_triggers"] = _parse_lines(_ne_minus.text)
	target["promotion_reward"] = _ne_reward.text.strip_edges()
	target["crisis_refusal_behavior"] = _ne_refusal.text.strip_edges()
	target["night_8_support"] = _ne_night8.text.strip_edges()
	target["related_clues"] = _parse_csv(_ne_clues.text)

	_selected_npc_id = new_id
	GameState.sync_from_data_manager()
	var ok := DataManager.save_npcs()
	refresh_all()
	_toast("已保存人物 %s 至 data/npcs.json。" % target["name"] if ok else "已更新内存，但写入 npcs.json 失败。")

func _on_delete_npc() -> void:
	if _selected_npc_id.is_empty():
		return
	for i in range(DataManager.npcs.size()):
		if str(DataManager.npcs[i].get("id", "")) == _selected_npc_id:
			DataManager.npcs.remove_at(i)
			break
	var old_id := _selected_npc_id
	_selected_npc_id = ""
	GameState.sync_from_data_manager()
	DataManager.save_npcs()
	refresh_all()
	_toast("已删除人物 %s 并同步至 npcs.json。" % old_id)

# ==============================================================================
# 人物事件时间轴管理逻辑
# ==============================================================================
func _refresh_event_list() -> void:
	_ev_list.clear()
	_filtered_events.clear()
	var q := _ev_search.text.strip_edges().to_lower()
	var night_sel := _ev_night_filter.selected
	var type_text := _ev_type_filter.get_item_text(_ev_type_filter.selected)

	var select_row := -1
	for ev in DataManager.character_events:
		var ev_id := str(ev.get("id", ""))
		var n_min := int(ev.get("night_min", 1))
		var n_max := int(ev.get("night_max", 8))
		if night_sel > 0 and (night_sel < n_min or night_sel > n_max):
			continue
		if type_text != "全部类型" and str(ev.get("event_type", "")) != type_text:
			continue
		if not q.is_empty():
			var hay := (ev_id + " " + str(ev.get("title", "")) + " " + _join_array(ev.get("npc_ids", []))).to_lower()
			if not hay.contains(q):
				continue

		var done := GameState.completed_events.has(ev_id)
		var mark := "✓" if done else "○"
		var n_str := "N%d" % n_min if n_min == n_max else "N%d-%d" % [n_min, n_max]
		var t_min := int(ev.get("trigger_minute", 0))
		var time_str := "%02d:%02d" % [floori(t_min / 60.0), t_min % 60]
		var row_idx := _filtered_events.size()
		_filtered_events.append(ev)
		_ev_list.add_item("%s [%s %s] [%s] %s" % [mark, n_str, time_str, str(ev.get("event_type_label", "")), str(ev.get("title", ev_id))])
		if ev_id == _selected_event_id:
			select_row = row_idx

	if select_row != -1:
		_ev_list.select(select_row)
		_load_event_into_form(_filtered_events[select_row])
	elif not _filtered_events.is_empty():
		_ev_list.select(0)
		_load_event_into_form(_filtered_events[0])

func _on_event_selected(idx: int) -> void:
	if idx < 0 or idx >= _filtered_events.size():
		return
	_load_event_into_form(_filtered_events[idx])

func _load_event_into_form(ev: Dictionary) -> void:
	_selected_event_id = str(ev.get("id", ""))
	_ee_id.text = _selected_event_id
	_ee_title.text = str(ev.get("title", ""))
	_select_option_by_text(_ee_type, str(ev.get("event_type", "daily_bond")))
	_ee_night_min.value = int(ev.get("night_min", 1))
	_ee_night_max.value = int(ev.get("night_max", 8))
	_ee_trigger_min.value = int(ev.get("trigger_minute", 120))
	_ee_min_aff.value = int(ev.get("min_affinity", 0))
	_ee_npcs.text = _join_array(ev.get("npc_ids", []))
	_ee_req_clues.text = _join_array(ev.get("required_clues", []))
	_ee_desc.text = str(ev.get("description", ""))
	_ee_refusal.text = str(ev.get("refusal_outcome", ""))
	_ee_choices_json.text = JSON.stringify(ev.get("choices", []), "  ")

	# 渲染交互式分支预览卡片
	for child in _ee_choices_box.get_children():
		child.queue_free()

	for ch in ev.get("choices", []):
		var card := PanelContainer.new()
		_ee_choices_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_vb)

		var lbl := Label.new()
		lbl.text = "• %s" % str(ch.get("label", ""))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_vb.add_child(lbl)

		var meta_parts: PackedStringArray = []
		var aff_c: Dictionary = ch.get("affinity_changes", {})
		for k in aff_c.keys():
			var d := int(aff_c[k])
			meta_parts.append("好感 %s %s%d" % [k, "+" if d >= 0 else "", d])
		var ul: Array = ch.get("unlock_clues", [])
		if not ul.is_empty():
			meta_parts.append("解锁线索: " + _join_array(ul))
		if int(ch.get("energy_reward", 0)) > 0:
			meta_parts.append("精力 +%d" % int(ch.get("energy_reward", 0)))
		if int(ch.get("dean_alert_delta", 0)) != 0:
			var ad := int(ch.get("dean_alert_delta", 0))
			meta_parts.append("警戒度 %s%d" % ["+" if ad > 0 else "", ad])

		var meta_lbl := Label.new()
		meta_lbl.text = "   " + (" | ".join(meta_parts) if not meta_parts.is_empty() else "无数值变动")
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.90, 1.0))
		info_vb.add_child(meta_lbl)

		var btn_sim := Button.new()
		btn_sim.text = "模拟触发此分支"
		var choice_id := str(ch.get("id", ""))
		var ev_id := _selected_event_id
		btn_sim.pressed.connect(func():
			var res := GameState.apply_character_event_choice(ev_id, choice_id)
			_ee_sim_result.text = "[color=lime]【模拟结算】[/color]" + res
			_toast("已模拟执行事件 %s -> 分支 %s。" % [ev_id, choice_id])
		)
		row.add_child(btn_sim)

func _on_add_event() -> void:
	var new_id := "EV_CUSTOM_%02d" % (DataManager.character_events.size() + 1)
	var entry := {
		"id": new_id,
		"title": "新人物事件",
		"npc_ids": ["wang_siyu"],
		"night_min": 1,
		"night_max": 1,
		"trigger_minute": 120,
		"event_type": "daily_bond",
		"event_type_label": "日常互动",
		"description": "在此编写事件触发场景与对话...",
		"min_affinity": 0,
		"required_clues": [],
		"refusal_outcome": "",
		"choices": [
			{
				"id": "choice_a",
				"label": "选项 A：积极配合",
				"affinity_changes": {"wang_siyu": 10},
				"unlock_clues": [],
				"energy_reward": 10,
				"dean_alert_delta": 0,
				"flags": {},
				"result_text": "选项 A 结算反馈文本。"
			}
		]
	}
	DataManager.character_events.append(entry)
	_selected_event_id = new_id
	refresh_all()
	_toast("已新增人物事件 %s。" % new_id)

func _on_save_event_edit() -> void:
	if _selected_event_id.is_empty():
		return
	var target: Dictionary = DataManager.get_character_event(_selected_event_id)
	if target.is_empty():
		return
	var new_id := _ee_id.text.strip_edges()
	if new_id.is_empty():
		_toast("事件 ID 不能为空！")
		return
	var parsed_choices = JSON.parse_string(_ee_choices_json.text)
	if typeof(parsed_choices) != TYPE_ARRAY:
		_toast("分支配置 JSON 格式有误，必须为合法的 JSON 数组！")
		return

	var type_key := _ee_type.get_item_text(_ee_type.selected)
	var type_labels := {
		"daily_bond": "日常互动",
		"promotion": "晋升任务",
		"crisis": "涉险危机",
		"clue_verify": "线索核验",
		"climax": "终局高潮",
		"lure": "蛊声幻影"
	}
	target["id"] = new_id
	target["title"] = _ee_title.text.strip_edges()
	target["event_type"] = type_key
	target["event_type_label"] = type_labels.get(type_key, type_key)
	target["night_min"] = int(_ee_night_min.value)
	target["night_max"] = maxi(int(_ee_night_min.value), int(_ee_night_max.value))
	target["trigger_minute"] = int(_ee_trigger_min.value)
	target["min_affinity"] = int(_ee_min_aff.value)
	target["npc_ids"] = _parse_csv(_ee_npcs.text)
	target["required_clues"] = _parse_csv(_ee_req_clues.text)
	target["description"] = _ee_desc.text.strip_edges()
	target["refusal_outcome"] = _ee_refusal.text.strip_edges()
	target["choices"] = parsed_choices

	_selected_event_id = new_id
	var ok := DataManager.save_character_events()
	refresh_all()
	_toast("已保存事件 %s 至 data/character_events.json。" % new_id if ok else "已更新内存，但写入 character_events.json 失败。")

func _on_delete_event() -> void:
	if _selected_event_id.is_empty():
		return
	for i in range(DataManager.character_events.size()):
		if str(DataManager.character_events[i].get("id", "")) == _selected_event_id:
			DataManager.character_events.remove_at(i)
			break
	var old_id := _selected_event_id
	_selected_event_id = ""
	DataManager.save_character_events()
	refresh_all()
	_toast("已删除事件 %s 并同步至 character_events.json。" % old_id)

# ==============================================================================
# 图谱交互与全局按钮
# ==============================================================================
func _on_graph_node_selected(node_type: String, node_id: String, connected_summary: String) -> void:
	_graph_selected_type = node_type
	_graph_selected_id = node_id
	_graph_jump_btn.disabled = false

	var header := ""
	var body := ""
	if node_type == "npc":
		var npc := DataManager.get_npc(node_id)
		var st: Dictionary = GameState.npc_states.get(node_id, npc)
		header = "[color=aqua]【人物】%s（%s）[/color]" % [str(npc.get("name", node_id)), str(npc.get("role", ""))]
		body = "好感度：%d / 100 %s\n标签：%s\n性格：%s" % [
			int(st.get("affinity", 50)),
			GameState.get_npc_affinity_grade(int(st.get("affinity", 50))),
			str(npc.get("tag", "")),
			str(npc.get("personality", ""))
		]
	elif node_type == "event":
		var ev := DataManager.get_character_event(node_id)
		header = "[color=lime]【事件】%s[/color]" % str(ev.get("title", node_id))
		body = "夜次：N%d~N%d | 类型：%s\n描述：%s" % [
			int(ev.get("night_min", 1)),
			int(ev.get("night_max", 8)),
			str(ev.get("event_type_label", "")),
			str(ev.get("description", ""))
		]
	elif node_type == "clue":
		var cl := DataManager.get_clue(node_id)
		header = "[color=gold]【线索 %s】%s[/color]" % [node_id, str(cl.get("title", ""))]
		body = "层级：%s | %d重认证 | 状态：%s\n摘要：%s" % [
			str(cl.get("tier", "")),
			int(cl.get("cross_verify_level", 1)),
			"已解锁" if GameState.unlocked_clues.has(node_id) else "未解锁",
			str(cl.get("summary", ""))
		]

	_graph_inspector.text = "%s\n\n%s\n\n[color=silver]直接关联链路：[/color]\n%s" % [header, body, connected_summary]

func _on_graph_jump_pressed() -> void:
	if _graph_selected_type == "clue":
		_selected_clue_id = _graph_selected_id
		_tabs.current_tab = 0
		_refresh_clue_list()
	elif _graph_selected_type == "npc":
		_selected_npc_id = _graph_selected_id
		_tabs.current_tab = 1
		_refresh_npc_list()
	elif _graph_selected_type == "event":
		_selected_event_id = _graph_selected_id
		_tabs.current_tab = 2
		_refresh_event_list()

func _on_reload_all_json() -> void:
	DataManager.reload_all()
	GameState.sync_from_data_manager()
	refresh_all()
	_toast("已重新从 res://data/ 加载全部 JSON 数据。")

func _on_save_all_json() -> void:
	var ok1 := DataManager.save_clues()
	var ok2 := DataManager.save_npcs()
	var ok3 := DataManager.save_character_events()
	if ok1 and ok2 and ok3:
		_toast("已将 clues.json、npcs.json、character_events.json 全部持久化保存。")
	else:
		_toast("部分文件保存失败，请检查文件写权限。")

func _on_close_pressed() -> void:
	if is_overlay_mode:
		close_requested.emit()
	else:
		get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")

func _toast(msg: String) -> void:
	_status_toast.text = "  " + msg

# ==============================================================================
# UI 构建辅助函数
# ==============================================================================
func _add_labeled_line_edit(parent: Control, label_text: String, min_w: float) -> LineEdit:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(vb)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.85, 1.0))
	vb.add_child(lbl)
	var le := LineEdit.new()
	le.custom_minimum_size = Vector2(min_w, 30)
	vb.add_child(le)
	return le

func _add_labeled_text_edit(parent: Control, label_text: String, min_h: float) -> TextEdit:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(vb)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.85, 1.0))
	vb.add_child(lbl)
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(0, min_h)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	vb.add_child(te)
	return te

func _add_labeled_option(parent: Control, label_text: String, items: Array[String]) -> OptionButton:
	var vb := VBoxContainer.new()
	parent.add_child(vb)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.85, 1.0))
	vb.add_child(lbl)
	var opt := OptionButton.new()
	for it in items:
		opt.add_item(it)
	vb.add_child(opt)
	return opt

func _add_labeled_spin(parent: Control, label_text: String, min_v: int, max_v: int) -> SpinBox:
	var vb := VBoxContainer.new()
	parent.add_child(vb)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.85, 1.0))
	vb.add_child(lbl)
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.rounded = true
	vb.add_child(sb)
	return sb

func _select_option_by_text(opt: OptionButton, text: String) -> void:
	for i in range(opt.item_count):
		if opt.get_item_text(i) == text:
			opt.select(i)
			return

func _join_array(arr: Array) -> String:
	var parts: PackedStringArray = []
	for item in arr:
		parts.append(str(item))
	return ", ".join(parts)

func _to_string_array(arr: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	for item in arr:
		out.append(str(item))
	return out

func _parse_csv(raw: String) -> Array:
	var out: Array = []
	for token in raw.split(","):
		var s := token.strip_edges()
		if not s.is_empty():
			out.append(s)
	return out

func _parse_int_array(raw: String) -> Array:
	var out: Array = []
	for token in raw.split(","):
		var s := token.strip_edges()
		if s.is_valid_int():
			out.append(int(s))
	return out

func _parse_lines(raw: String) -> Array:
	var out: Array = []
	for line in raw.split("\n"):
		var s := line.strip_edges()
		if not s.is_empty():
			out.append(s)
	return out
