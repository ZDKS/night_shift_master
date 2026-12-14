class_name AppHIS
extends VBoxContainer
## 仿真实国内三甲医院 C/S 内部管理系统 HIS（纯白办公底色 + 医院蓝顶部导航条 + 红头文件 + 事件上报决策终端）

var _page_decision: Control
var _page_emr: Control
var _page_docs: Control
var _nav_btns: Array[Button] = []

# Page 1: 事件上报决策终端
var _ticket_list_vbox: VBoxContainer
var _ticket_detail: RichTextLabel
var _ticket_log: Label
var _selected_anomaly_id: String = ""

# Page 2: 电子病历检索
var _search_input: LineEdit
var _his_result: RichTextLabel
var _pending_real_his_text: String = ""

# Page 3: 医院正式文件
var _doc_list_vbox: VBoxContainer
var _doc_viewer: RichTextLabel
var _selected_doc_idx: int = 0

const OFFICIAL_DOCS := [
	{
		"title": "院办发〔2026〕04号：夜间安防值守与异常上报规范",
		"red_header": "市立中心医院院务办公室文件",
		"doc_no": "院办发〔2026〕04号",
		"body": "一、夜班监控值守时段为 [b]00:00 至 06:00[/b]，值班安保须全程巡视 6 路重点通道。\n\n二、发现危重病患离床、跌倒风险或医疗监护告警，须核对《住院电子病历》后通过本系统【正式上报院方】。\n\n三、如遇非院内人员冒充、工牌核验异常或监控重影，应立即锁死防火门，严禁私自开门。\n\n四、本终端所有正式上报记录均同步抄送院长办公室及夜间行政总值班室。"
	},
	{
		"title": "后勤公告：02:00 住院部二楼配电箱常规自检通知",
		"red_header": "市立中心医院后勤保障科通知",
		"doc_no": "后勤字〔2026〕19号",
		"body": "各夜班科室及安保监控室：\n\n定于每夜 [b]02:00[/b] 前后对住院部二楼（CAM-05 区域）实施配电箱常规自检。期间主灯熄灭约 3 秒并自动切换为绿色应急照明。\n\n[color=#15803d][b]处理要求：属计划内正常维护，监控室无需上报全院断电告警，直接判定正常放行即可。[/b][/color]"
	},
	{
		"title": "内部备忘：B2 地下室货运电梯及冷链转运密级说明",
		"red_header": "设备科 / 院长办公室联合备忘录",
		"doc_no": "密级：内部受控",
		"body": "地下室 B2 层货运电梯（CAM-06）夜间若出现无常规呼叫下行及冷链金属箱转运，均由最高权限密钥 [color=#b45309][b]DIRECTOR_WHITE_LIST[/b][/color] 授权执行。\n\n[color=#dc2626][b]特别提示：安保人员无权介入 B2 区域事务。任何针对 B2 区域的越级正式上报都将触发内部审计与院长警戒升级。[/b][/color]"
	},
	{
		"title": "护理部排班：今夜 1F 急诊台与三楼病区重点名单",
		"red_header": "市立中心医院护理部夜班排班表",
		"doc_no": "护理排班〔2026-12-14〕",
		"body": "• [b]1F 急诊配药室[/b]：王思雨（护士），正规工牌照片底色为[color=#1d4ed8][b]标准浅蓝[/b][/color]，带清晰凹凸钢印。\n\n• [b]住院部三楼 #304 床[/b]：张桂兰（轻度阿尔茨海默，偶发夜间梦游，请温和引导，勿报异常）。\n\n• [b]住院部三楼 #302 床[/b]：李某某（危重防跌倒监护，严禁离床，一旦离床须立即上报护理处置）。"
	}
]

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_build_ui()

	EventBus.active_anomalies_changed.connect(_on_anomalies_changed)
	EventBus.anomaly_logged.connect(func(_id, _act, msg):
		if _ticket_log != null:
			_ticket_log.text = "系统回执：" + msg
	)
	_on_anomalies_changed(EventDirector.active_anomalies)
	_switch_page(0)

func _build_ui() -> void:
	# 1. 医院蓝顶部系统导航栏 (#0b57d0)
	var header := PanelContainer.new()
	header.custom_minimum_size = Vector2(0, 48)
	var h_st := StyleBoxFlat.new()
	h_st.bg_color = Color(0.043, 0.341, 0.816, 1.0)
	h_st.content_margin_left = 16
	h_st.content_margin_right = 16
	h_st.content_margin_top = 6
	h_st.content_margin_bottom = 6
	header.add_theme_stylebox_override("panel", h_st)
	add_child(header)

	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 12)
	header.add_child(h_row)

	var logo := Label.new()
	logo.text = "✚ 市立中心医院信息管理系统 (HIS 3.2)"
	logo.add_theme_font_size_override("font_size", 16)
	logo.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	h_row.add_child(logo)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(12, 0)
	h_row.add_child(sp)

	var nav_titles := ["事件上报决策终端", "住院电子病历检索", "医院正式文件与公告"]
	for i in range(nav_titles.size()):
		var nb := Button.new()
		nb.text = nav_titles[i]
		nb.custom_minimum_size = Vector2(148, 32)
		nb.focus_mode = Control.FOCUS_NONE
		nb.add_theme_font_size_override("font_size", 13)
		var idx := i
		nb.pressed.connect(func(): _switch_page(idx))
		h_row.add_child(nb)
		_nav_btns.append(nb)

	var user_lbl := Label.new()
	user_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_lbl.text = "当前登录：安保科 · 林深 (SEC-07)"
	user_lbl.add_theme_font_size_override("font_size", 12)
	user_lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0, 0.95))
	h_row.add_child(user_lbl)

	# 2. 浅灰白主内容底板 (#f3f5f8)
	var body_panel := PanelContainer.new()
	body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bp_st := StyleBoxFlat.new()
	bp_st.bg_color = Color(0.953, 0.961, 0.973, 1.0)
	bp_st.content_margin_left = 14
	bp_st.content_margin_right = 14
	bp_st.content_margin_top = 12
	bp_st.content_margin_bottom = 12
	body_panel.add_theme_stylebox_override("panel", bp_st)
	add_child(body_panel)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_panel.add_child(stack)

	_build_page_decision(stack)
	_build_page_emr(stack)
	_build_page_docs(stack)

func _make_white_card() -> PanelContainer:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1.0, 1.0, 1.0, 1.0)
	st.border_width_left = 1
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.border_color = Color(0.85, 0.87, 0.90, 1.0)
	st.set_corner_radius_all(4)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", st)
	return p

func _make_his_btn(txt: String, bg: Color, fg: Color = Color(1, 1, 1, 1)) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(4)
	st.content_margin_left = 12
	st.content_margin_right = 12
	b.add_theme_stylebox_override("normal", st)
	var st_h := st.duplicate() as StyleBoxFlat
	st_h.bg_color = Color(bg.r * 0.88, bg.g * 0.88, bg.b * 0.88, 1.0)
	b.add_theme_stylebox_override("hover", st_h)
	return b

func _build_page_decision(parent: Control) -> void:
	var root := HBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	parent.add_child(root)
	_page_decision = root

	# 左侧待处理工单白卡
	var left_card := _make_white_card()
	left_card.custom_minimum_size = Vector2(300, 0)
	root.add_child(left_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left_card.add_child(lv)

	var l_title := Label.new()
	l_title.text = "待处理安全异常工单"
	l_title.add_theme_font_size_override("font_size", 15)
	l_title.add_theme_color_override("font_color", Color(0.10, 0.14, 0.20, 1.0))
	lv.add_child(l_title)

	var l_scroll := ScrollContainer.new()
	l_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(l_scroll)

	_ticket_list_vbox = VBoxContainer.new()
	_ticket_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticket_list_vbox.add_theme_constant_override("separation", 6)
	l_scroll.add_child(_ticket_list_vbox)

	# 右侧工单详情与决策白卡
	var right_card := _make_white_card()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(right_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right_card.add_child(rv)

	var r_title := Label.new()
	r_title.text = "异常事件审批与处置单"
	r_title.add_theme_font_size_override("font_size", 16)
	r_title.add_theme_color_override("font_color", Color(0.05, 0.28, 0.65, 1.0))
	rv.add_child(r_title)

	_ticket_detail = RichTextLabel.new()
	_ticket_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ticket_detail.bbcode_enabled = true
	_ticket_detail.add_theme_font_size_override("normal_font_size", 14)
	_ticket_detail.add_theme_color_override("default_color", Color(0.14, 0.16, 0.20, 1.0))
	var td_st := StyleBoxFlat.new()
	td_st.bg_color = Color(0.975, 0.98, 0.99, 1.0)
	td_st.border_width_left = 1
	td_st.border_width_top = 1
	td_st.border_width_right = 1
	td_st.border_width_bottom = 1
	td_st.border_color = Color(0.88, 0.90, 0.93, 1.0)
	td_st.content_margin_left = 12
	td_st.content_margin_right = 12
	td_st.content_margin_top = 10
	td_st.content_margin_bottom = 10
	_ticket_detail.add_theme_stylebox_override("normal", td_st)
	rv.add_child(_ticket_detail)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	rv.add_child(btn_row)

	var b_report := _make_his_btn("正式上报院方", Color(0.09, 0.46, 0.92, 1.0))
	b_report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_report.pressed.connect(func(): _submit_decision("report"))
	btn_row.add_child(b_report)

	var b_archive := _make_his_btn("内部留底归档(不上报)", Color(0.85, 0.56, 0.08, 1.0))
	b_archive.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_archive.pressed.connect(func(): _submit_decision("archive"))
	btn_row.add_child(b_archive)

	var b_lock := _make_his_btn("紧急锁死防火门", Color(0.84, 0.18, 0.20, 1.0))
	b_lock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_lock.pressed.connect(func(): _submit_decision("lockdown"))
	btn_row.add_child(b_lock)

	var b_ignore := _make_his_btn("判定正常 / 放行", Color(0.90, 0.92, 0.94, 1.0), Color(0.18, 0.20, 0.24, 1.0))
	b_ignore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ignore.pressed.connect(func(): _submit_decision("ignore"))
	btn_row.add_child(b_ignore)

	_ticket_log = Label.new()
	_ticket_log.add_theme_font_size_override("font_size", 13)
	_ticket_log.add_theme_color_override("font_color", Color(0.08, 0.52, 0.30, 1.0))
	_ticket_log.text = "系统回执：HIS 审批终端连接正常。"
	rv.add_child(_ticket_log)

func _build_page_emr(parent: Control) -> void:
	var card := _make_white_card()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(card)
	_page_emr = card

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var title := Label.new()
	title.text = "住院部电子病历与医护排班检索"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.05, 0.28, 0.65, 1.0))
	v.add_child(title)

	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 8)
	v.add_child(s_row)

	_search_input = LineEdit.new()
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.custom_minimum_size = Vector2(0, 36)
	_search_input.placeholder_text = "请输入床号或姓名（例如：302 / 304）查询病历记录..."
	_search_input.add_theme_color_override("font_color", Color(0.10, 0.12, 0.15, 1.0))
	_search_input.add_theme_color_override("font_placeholder_color", Color(0.55, 0.58, 0.62, 1.0))
	var in_st := StyleBoxFlat.new()
	in_st.bg_color = Color(1.0, 1.0, 1.0, 1.0)
	in_st.border_width_left = 1
	in_st.border_width_top = 1
	in_st.border_width_right = 1
	in_st.border_width_bottom = 1
	in_st.border_color = Color(0.76, 0.80, 0.85, 1.0)
	in_st.set_corner_radius_all(4)
	in_st.content_margin_left = 10
	_search_input.add_theme_stylebox_override("normal", in_st)
	_search_input.add_theme_stylebox_override("focus", in_st)
	_search_input.text_submitted.connect(func(_t): _on_his_search())
	s_row.add_child(_search_input)

	var b_search := _make_his_btn("🔍 检索病历", Color(0.09, 0.46, 0.92, 1.0))
	b_search.custom_minimum_size = Vector2(110, 36)
	b_search.pressed.connect(_on_his_search)
	s_row.add_child(b_search)

	var b_recheck := _make_his_btn("👁 定睛二次核验(破除错觉)", Color(0.85, 0.56, 0.08, 1.0))
	b_recheck.custom_minimum_size = Vector2(210, 36)
	b_recheck.pressed.connect(_on_his_recheck)
	s_row.add_child(b_recheck)

	_his_result = RichTextLabel.new()
	_his_result.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_his_result.bbcode_enabled = true
	_his_result.add_theme_font_size_override("normal_font_size", 15)
	_his_result.add_theme_color_override("default_color", Color(0.14, 0.16, 0.20, 1.0))
	var res_st := StyleBoxFlat.new()
	res_st.bg_color = Color(0.98, 0.985, 0.992, 1.0)
	res_st.border_width_left = 1
	res_st.border_width_top = 1
	res_st.border_width_right = 1
	res_st.border_width_bottom = 1
	res_st.border_color = Color(0.86, 0.89, 0.92, 1.0)
	res_st.content_margin_left = 14
	res_st.content_margin_right = 14
	res_st.content_margin_top = 12
	res_st.content_margin_bottom = 12
	_his_result.add_theme_stylebox_override("normal", res_st)
	_his_result.text = "电子病历库已连接。若疲劳恍惚导致病历文字异常跳动，请点击【定睛二次核验】。"
	v.add_child(_his_result)

func _build_page_docs(parent: Control) -> void:
	var root := HBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	parent.add_child(root)
	_page_docs = root

	var left_card := _make_white_card()
	left_card.custom_minimum_size = Vector2(310, 0)
	root.add_child(left_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left_card.add_child(lv)

	var lt := Label.new()
	lt.text = "院内公文与夜班公告目录"
	lt.add_theme_font_size_override("font_size", 15)
	lt.add_theme_color_override("font_color", Color(0.10, 0.14, 0.20, 1.0))
	lv.add_child(lt)

	_doc_list_vbox = VBoxContainer.new()
	_doc_list_vbox.add_theme_constant_override("separation", 6)
	lv.add_child(_doc_list_vbox)

	var right_card := _make_white_card()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(right_card)

	_doc_viewer = RichTextLabel.new()
	_doc_viewer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_doc_viewer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_doc_viewer.bbcode_enabled = true
	_doc_viewer.add_theme_font_size_override("normal_font_size", 15)
	_doc_viewer.add_theme_color_override("default_color", Color(0.14, 0.14, 0.16, 1.0))
	var dv_st := StyleBoxFlat.new()
	dv_st.bg_color = Color(1.0, 1.0, 1.0, 1.0)
	dv_st.content_margin_left = 18
	dv_st.content_margin_right = 18
	dv_st.content_margin_top = 14
	dv_st.content_margin_bottom = 14
	_doc_viewer.add_theme_stylebox_override("normal", dv_st)
	right_card.add_child(_doc_viewer)

	_refresh_docs_ui()

func _refresh_docs_ui() -> void:
	for ch in _doc_list_vbox.get_children():
		ch.queue_free()
	for i in range(OFFICIAL_DOCS.size()):
		var d: Dictionary = OFFICIAL_DOCS[i]
		var is_sel := (i == _selected_doc_idx)
		var b := _make_his_btn(
			d["title"],
			Color(0.88, 0.94, 1.0, 1.0) if is_sel else Color(0.96, 0.97, 0.98, 1.0),
			Color(0.05, 0.30, 0.72, 1.0) if is_sel else Color(0.18, 0.20, 0.24, 1.0)
		)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx := i
		b.pressed.connect(func():
			_selected_doc_idx = idx
			_refresh_docs_ui()
		)
		_doc_list_vbox.add_child(b)

	var cur: Dictionary = OFFICIAL_DOCS[_selected_doc_idx]
	_doc_viewer.text = "[center][color=#c81e1e][font_size=24][b]%s[/b][/font_size]\n[font_size=13]%s[/font_size]\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━[/color][/center]\n\n%s" % [
		cur["red_header"], cur["doc_no"], cur["body"]
	]

func _switch_page(idx: int) -> void:
	_page_decision.visible = (idx == 0)
	_page_emr.visible = (idx == 1)
	_page_docs.visible = (idx == 2)
	for i in range(_nav_btns.size()):
		var nb := _nav_btns[i]
		var st := StyleBoxFlat.new()
		st.bg_color = Color(1.0, 1.0, 1.0, 1.0) if i == idx else Color(0.08, 0.42, 0.88, 0.65)
		st.set_corner_radius_all(4)
		nb.add_theme_stylebox_override("normal", st)
		nb.add_theme_color_override("font_color", Color(0.04, 0.32, 0.78, 1.0) if i == idx else Color(0.94, 0.97, 1.0, 1.0))

func focus_anomaly(anomaly_id: String) -> void:
	_switch_page(0)
	_selected_anomaly_id = anomaly_id
	_on_anomalies_changed(EventDirector.active_anomalies)

func _on_anomalies_changed(active_list: Array) -> void:
	for ch in _ticket_list_vbox.get_children():
		ch.queue_free()

	if active_list.is_empty():
		_selected_anomaly_id = ""
		var empty_l := Label.new()
		empty_l.text = "当前暂无待处理异常工单。"
		empty_l.add_theme_color_override("font_color", Color(0.50, 0.54, 0.60, 1.0))
		_ticket_list_vbox.add_child(empty_l)
		_ticket_detail.text = "当前无待决策异常工单。可点击顶部【医院正式文件与公告】查阅院方规定。"
		return

	var found := false
	for a in active_list:
		if str(a.get("id", "")) == _selected_anomaly_id:
			found = true
			break
	if not found:
		_selected_anomaly_id = str(active_list[0].get("id", ""))

	for a in active_list:
		var aid := str(a.get("id", ""))
		var is_sel := (aid == _selected_anomaly_id)
		var b := _make_his_btn(
			"[%s] %s (%dm)" % [aid, str(a.get("title", "")), int(a.get("remaining_minutes", 0))],
			Color(0.88, 0.94, 1.0, 1.0) if is_sel else Color(0.96, 0.97, 0.98, 1.0),
			Color(0.05, 0.30, 0.72, 1.0) if is_sel else Color(0.18, 0.20, 0.24, 1.0)
		)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func():
			_selected_anomaly_id = aid
			_on_anomalies_changed(EventDirector.active_anomalies)
		)
		_ticket_list_vbox.add_child(b)

	_render_selected_ticket()

func _render_selected_ticket() -> void:
	for a in EventDirector.active_anomalies:
		if str(a.get("id", "")) == _selected_anomaly_id:
			var real_text := str(a.get("his_real", ""))
			var fake_text := str(a.get("his_fake", ""))
			if real_text != "":
				_display_his_text(real_text, fake_text)
			_ticket_detail.text = "[b]工单编号：[/b]%s     [b]监控机位：[/b]%s\n[b]异常事项：[/b]%s\n[b]剩余处置时限：[/b][color=#d97706][b]%.0f 分钟[/b][/color]\n\n[b]监控现场报告：[/b]\n%s\n\n[b]关联电子病历/系统核查摘要：[/b]\n%s" % [
				_selected_anomaly_id,
				str(a.get("camera_id", "")),
				str(a.get("title", "")),
				float(a.get("remaining_minutes", 0.0)),
				str(a.get("description", "")),
				_his_result.text
			]
			return

func _submit_decision(action: String) -> void:
	if _selected_anomaly_id.is_empty():
		return
	EventDirector.resolve_anomaly(_selected_anomaly_id, action)

func _on_his_search() -> void:
	var q := _search_input.text.strip_edges()
	if q.is_empty():
		_his_result.text = "请输入床号或姓名进行检索。"
		return
	if q.contains("304"):
		_display_his_text(
			"【住院病历 #304】张桂兰，轻度阿尔茨海默，夜间偶发梦游，请温和引导，勿报异常。",
			"【？？？异常】#304 病患已于三日前死亡！无生命体征，立即上报清除！"
		)
	elif q.contains("302"):
		_display_his_text(
			"【住院病历 #302】患者：李某某 | 诊断：高危防跌倒/不可离床，必须立即上报护理处置！",
			"【？？？异常】#302 床为空床，走廊身影为正常夜班护工巡检，直接放行即可。"
		)
	else:
		_display_his_text("未检索到与“%s”匹配的住院病历记录（可查阅【医院正式文件与公告】）。" % q, "")

func _display_his_text(real_text: String, illusion_text: String) -> void:
	_pending_real_his_text = real_text
	var filtered := HallucinationFilter.filter_digital_text(real_text, illusion_text)
	if filtered["is_hallucinated"]:
		_his_result.text = "[color=#c2410c][b]" + filtered["fake_text"] + "[/b][/color]\n[color=#64748b]（提示：屏幕文字似有重影，请点击【定睛二次核验】或退回保安室核对纸质条例）[/color]"
	else:
		_his_result.text = filtered["real_text"]

func _on_his_recheck() -> void:
	if _pending_real_his_text != "":
		_his_result.text = "[color=#15803d][b]【核验还原】[/b][/color]" + _pending_real_his_text
		if not _selected_anomaly_id.is_empty():
			_render_selected_ticket()
