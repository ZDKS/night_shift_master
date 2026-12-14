class_name AppWeChat
extends HBoxContainer
## 高保真 PC 端微信 (WeChat for Windows) —— 经典三栏布局、#f5f5f5 浅灰聊天背景、#95ec69 经典微信绿气泡

signal unread_count_changed(count: int)

const AVATAR_PALETTE := [
	Color(0.20, 0.56, 0.86, 1.0),
	Color(0.84, 0.42, 0.36, 1.0),
	Color(0.24, 0.68, 0.52, 1.0),
	Color(0.62, 0.44, 0.78, 1.0),
	Color(0.82, 0.58, 0.22, 1.0),
	Color(0.32, 0.52, 0.68, 1.0),
]

var _contacts: Dictionary = {}
var _contact_order: Array[String] = []
var _selected_id: String = ""

var _nav_unread_badge: Label
var _contact_list_vbox: VBoxContainer
var _chat_header: Label
var _chat_sub: Label
var _msg_scroll: ScrollContainer
var _msg_vbox: VBoxContainer
var _reply_vbox: VBoxContainer

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_build_ui()
	_init_default_contacts()

func _build_ui() -> void:
	# === 1. 最左侧深炭灰微信导航栏 (#2e2e2e) ===
	var nav_bar := PanelContainer.new()
	nav_bar.custom_minimum_size = Vector2(56, 0)
	var nav_st := StyleBoxFlat.new()
	nav_st.bg_color = Color(0.18, 0.18, 0.18, 1.0)
	nav_st.content_margin_left = 8
	nav_st.content_margin_right = 8
	nav_st.content_margin_top = 14
	nav_st.content_margin_bottom = 14
	nav_bar.add_theme_stylebox_override("panel", nav_st)
	add_child(nav_bar)

	var nav_v := VBoxContainer.new()
	nav_v.add_theme_constant_override("separation", 18)
	nav_bar.add_child(nav_v)

	# 玩家林深头像
	var my_av := _make_avatar("林", Color(0.08, 0.58, 0.42, 1.0), 36)
	my_av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	nav_v.add_child(my_av)

	# 聊天图标（微信绿高亮 + 红点）
	var chat_icon_box := Control.new()
	chat_icon_box.custom_minimum_size = Vector2(40, 36)
	nav_v.add_child(chat_icon_box)

	var ic_chat := Label.new()
	ic_chat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic_chat.text = "💬"
	ic_chat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ic_chat.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ic_chat.add_theme_font_size_override("font_size", 21)
	ic_chat.add_theme_color_override("font_color", Color(0.03, 0.76, 0.38, 1.0))
	chat_icon_box.add_child(ic_chat)

	_nav_unread_badge = Label.new()
	_nav_unread_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_nav_unread_badge.offset_left = -18
	_nav_unread_badge.offset_bottom = 16
	_nav_unread_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nav_unread_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_nav_unread_badge.add_theme_font_size_override("font_size", 10)
	_nav_unread_badge.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	var nb_st := StyleBoxFlat.new()
	nb_st.bg_color = Color(0.95, 0.24, 0.24, 1.0)
	nb_st.set_corner_radius_all(8)
	_nav_unread_badge.add_theme_stylebox_override("normal", nb_st)
	_nav_unread_badge.visible = false
	chat_icon_box.add_child(_nav_unread_badge)

	for glyph in ["👤", "❖", "📁"]:
		var g := Label.new()
		g.text = glyph
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		g.add_theme_font_size_override("font_size", 19)
		g.add_theme_color_override("font_color", Color(0.60, 0.60, 0.60, 0.9))
		nav_v.add_child(g)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_v.add_child(spacer)

	var menu_ic := Label.new()
	menu_ic.text = "≡"
	menu_ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_ic.add_theme_font_size_override("font_size", 22)
	menu_ic.add_theme_color_override("font_color", Color(0.58, 0.58, 0.58, 0.9))
	nav_v.add_child(menu_ic)

	# === 2. 中间浅灰会话列表栏 (#eae9e8) ===
	var mid_panel := PanelContainer.new()
	mid_panel.custom_minimum_size = Vector2(248, 0)
	var mid_st := StyleBoxFlat.new()
	mid_st.bg_color = Color(0.91, 0.905, 0.90, 1.0)
	mid_st.border_width_right = 1
	mid_st.border_color = Color(0.84, 0.84, 0.84, 1.0)
	mid_st.content_margin_left = 0
	mid_st.content_margin_right = 0
	mid_st.content_margin_top = 0
	mid_st.content_margin_bottom = 0
	mid_panel.add_theme_stylebox_override("panel", mid_st)
	add_child(mid_panel)

	var mid_v := VBoxContainer.new()
	mid_v.add_theme_constant_override("separation", 0)
	mid_panel.add_child(mid_v)

	# 顶部搜索框区 (#f7f7f7)
	var search_bar := PanelContainer.new()
	search_bar.custom_minimum_size = Vector2(0, 52)
	var sb_st := StyleBoxFlat.new()
	sb_st.bg_color = Color(0.968, 0.968, 0.968, 1.0)
	sb_st.border_width_bottom = 1
	sb_st.border_color = Color(0.88, 0.88, 0.88, 1.0)
	sb_st.content_margin_left = 10
	sb_st.content_margin_right = 10
	sb_st.content_margin_top = 12
	sb_st.content_margin_bottom = 10
	search_bar.add_theme_stylebox_override("panel", sb_st)
	mid_v.add_child(search_bar)

	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 6)
	search_bar.add_child(s_row)

	var fake_search := Label.new()
	fake_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fake_search.text = " 🔍 搜索"
	fake_search.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fake_search.add_theme_font_size_override("font_size", 12)
	fake_search.add_theme_color_override("font_color", Color(0.52, 0.52, 0.52, 1.0))
	var fs_st := StyleBoxFlat.new()
	fs_st.bg_color = Color(0.886, 0.886, 0.886, 1.0)
	fs_st.set_corner_radius_all(4)
	fs_st.content_margin_left = 6
	fs_st.content_margin_top = 4
	fs_st.content_margin_bottom = 4
	fake_search.add_theme_stylebox_override("normal", fs_st)
	s_row.add_child(fake_search)

	var plus_lbl := Label.new()
	plus_lbl.custom_minimum_size = Vector2(26, 26)
	plus_lbl.text = "+"
	plus_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plus_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plus_lbl.add_theme_font_size_override("font_size", 15)
	plus_lbl.add_theme_color_override("font_color", Color(0.35, 0.35, 0.35, 1.0))
	plus_lbl.add_theme_stylebox_override("normal", fs_st)
	s_row.add_child(plus_lbl)

	# 联系人滚动列表
	var c_scroll := ScrollContainer.new()
	c_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_v.add_child(c_scroll)

	_contact_list_vbox = VBoxContainer.new()
	_contact_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contact_list_vbox.add_theme_constant_override("separation", 0)
	c_scroll.add_child(_contact_list_vbox)

	# === 3. 右侧浅灰白微信聊天主区 (#f5f5f5) ===
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 0)
	add_child(right_v)

	# 顶栏 (#f5f5f5 + 1px #e7e7e7 底线)
	var header_panel := PanelContainer.new()
	header_panel.custom_minimum_size = Vector2(0, 52)
	var hp_st := StyleBoxFlat.new()
	hp_st.bg_color = Color(0.96, 0.96, 0.96, 1.0)
	hp_st.border_width_bottom = 1
	hp_st.border_color = Color(0.89, 0.89, 0.89, 1.0)
	hp_st.content_margin_left = 20
	hp_st.content_margin_right = 18
	hp_st.content_margin_top = 6
	hp_st.content_margin_bottom = 6
	header_panel.add_theme_stylebox_override("panel", hp_st)
	right_v.add_child(header_panel)

	var h_row := HBoxContainer.new()
	header_panel.add_child(h_row)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_theme_constant_override("separation", 1)
	h_row.add_child(hv)

	_chat_header = Label.new()
	_chat_header.text = "微信"
	_chat_header.add_theme_font_size_override("font_size", 17)
	_chat_header.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08, 1.0))
	hv.add_child(_chat_header)

	_chat_sub = Label.new()
	_chat_sub.text = ""
	_chat_sub.add_theme_font_size_override("font_size", 11)
	_chat_sub.add_theme_color_override("font_color", Color(0.52, 0.54, 0.56, 1.0))
	hv.add_child(_chat_sub)

	var dots := Label.new()
	dots.text = "···"
	dots.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dots.add_theme_font_size_override("font_size", 18)
	dots.add_theme_color_override("font_color", Color(0.32, 0.32, 0.32, 1.0))
	h_row.add_child(dots)

	# 聊天消息滚动区 (#f5f5f5)
	var chat_bg := PanelContainer.new()
	chat_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cb_st := StyleBoxFlat.new()
	cb_st.bg_color = Color(0.96, 0.96, 0.96, 1.0)
	cb_st.content_margin_left = 20
	cb_st.content_margin_right = 20
	cb_st.content_margin_top = 14
	cb_st.content_margin_bottom = 14
	chat_bg.add_theme_stylebox_override("panel", cb_st)
	right_v.add_child(chat_bg)

	_msg_scroll = ScrollContainer.new()
	_msg_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msg_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_bg.add_child(_msg_scroll)

	_msg_vbox = VBoxContainer.new()
	_msg_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msg_vbox.add_theme_constant_override("separation", 12)
	_msg_scroll.add_child(_msg_vbox)

	# 底部经典微信输入与回复区 (#f5f5f5 + 顶线)
	var input_area := PanelContainer.new()
	input_area.custom_minimum_size = Vector2(0, 146)
	var ia_st := StyleBoxFlat.new()
	ia_st.bg_color = Color(0.96, 0.96, 0.96, 1.0)
	ia_st.border_width_top = 1
	ia_st.border_color = Color(0.89, 0.89, 0.89, 1.0)
	ia_st.content_margin_left = 18
	ia_st.content_margin_right = 18
	ia_st.content_margin_top = 8
	ia_st.content_margin_bottom = 10
	input_area.add_theme_stylebox_override("panel", ia_st)
	right_v.add_child(input_area)

	var ia_v := VBoxContainer.new()
	ia_v.add_theme_constant_override("separation", 6)
	input_area.add_child(ia_v)

	# 经典微信工具栏（表情、文件、截图、聊天记录）
	var tools_row := HBoxContainer.new()
	tools_row.add_theme_constant_override("separation", 14)
	ia_v.add_child(tools_row)
	for t_ic in ["☺", "📁", "✂", "💬"]:
		var tl := Label.new()
		tl.text = t_ic
		tl.add_theme_font_size_override("font_size", 16)
		tl.add_theme_color_override("font_color", Color(0.42, 0.42, 0.42, 1.0))
		tools_row.add_child(tl)

	_reply_vbox = VBoxContainer.new()
	_reply_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_reply_vbox.add_theme_constant_override("separation", 6)
	ia_v.add_child(_reply_vbox)

func _make_avatar(char_txt: String, col: Color, px: int) -> PanelContainer:
	var av := PanelContainer.new()
	av.custom_minimum_size = Vector2(px, px)
	av.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(4)
	av.add_theme_stylebox_override("panel", st)

	var l := Label.new()
	l.text = char_txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", int(px * 0.46))
	l.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(l)
	return av

func _init_default_contacts() -> void:
	_ensure_contact("dispatch", "医院夜班安防群(6)", "内部工作群", "")
	_add_message("dispatch", "system", "00:00")
	_add_message("dispatch", "other", "【值班交接】今晚按规程巡视 6 路 CCTV 与 HIS 病历。如遇医疗异常请通过 HIS 系统正式上报。", "值班调度")

	var count := 0
	for nid in GameState.npc_states:
		var st: Dictionary = GameState.npc_states[nid]
		_ensure_contact(nid, str(st.get("name", nid)), str(st.get("role", "医院同事")), nid)
		count += 1
		if count >= 6:
			break

	_refresh_contact_list()
	if not _contact_order.is_empty():
		_select_contact(_contact_order[0])

func _ensure_contact(cid: String, cname: String, role: String, npc_id: String) -> void:
	if _contacts.has(cid):
		return
	var col: Color = AVATAR_PALETTE[_contact_order.size() % AVATAR_PALETTE.size()]
	_contacts[cid] = {
		"id": cid,
		"name": cname,
		"role": role,
		"npc_id": npc_id,
		"color": col,
		"unread": 0,
		"last_time": "00:00",
		"last_preview": "点击查看消息",
		"messages": [],
		"pending_event": {}
	}
	_contact_order.append(cid)

func receive_story_event(event_data: Dictionary) -> void:
	var payload: Dictionary = event_data.get("payload", {})
	var is_char := bool(payload.get("is_character_event", false))
	var now_str := GameState.get_formatted_time()

	if is_char:
		var event_id := str(payload.get("event_id", ""))
		var ev := DataManager.get_character_event(event_id)
		if ev.is_empty():
			return
		var npc_ids: Array = ev.get("npc_ids", [])
		var cid := "dispatch"
		var sender_name := str(ev.get("event_type_label", "同事"))
		if not npc_ids.is_empty():
			var nid := str(npc_ids[0])
			var st: Dictionary = GameState.npc_states.get(nid, {})
			cid = nid
			sender_name = str(st.get("name", nid))
			_ensure_contact(cid, sender_name, str(st.get("role", "医院同事")), nid)

		_add_message(cid, "system", "%s  %s" % [now_str, str(ev.get("title", ""))])
		_add_message(cid, "other", str(ev.get("description", "")), sender_name)

		for nid in npc_ids:
			var st: Dictionary = GameState.npc_states.get(str(nid), {})
			if not st.is_empty():
				var aff := int(st.get("affinity", 50))
				if aff < GameState.AFFINITY_REFUSAL_THRESHOLD and int(ev.get("min_affinity", 0)) >= GameState.AFFINITY_REFUSAL_THRESHOLD and str(ev.get("refusal_outcome", "")) != "":
					_add_message(cid, "system", "对方目前对你态度冷淡：" + str(ev.get("refusal_outcome", "")))

		_contacts[cid]["pending_event"] = {
			"kind": "character",
			"event_id": event_id,
			"choices": ev.get("choices", [])
		}
		_bump_contact_unread(cid, now_str)
	else:
		var cid := "dispatch"
		var title := str(payload.get("title", "夜班通知"))
		var txt := str(payload.get("text", ""))
		_add_message(cid, "system", "%s  %s" % [now_str, title])
		_add_message(cid, "other", txt, "夜班通知")
		_contacts[cid]["pending_event"] = {
			"kind": "simple",
			"payload": payload
		}
		_bump_contact_unread(cid, now_str)

func _bump_contact_unread(cid: String, time_str: String) -> void:
	_contact_order.erase(cid)
	_contact_order.push_front(cid)
	_contacts[cid]["last_time"] = time_str
	if _selected_id != cid or not is_visible_in_tree():
		_contacts[cid]["unread"] = int(_contacts[cid]["unread"]) + 1
	_refresh_contact_list()
	if _selected_id == cid:
		_render_chat(cid)
	_emit_total_unread()

func _add_message(cid: String, sender_type: String, text: String, sender_name: String = "") -> void:
	if not _contacts.has(cid):
		return
	_contacts[cid]["messages"].append({
		"type": sender_type,
		"text": text,
		"sender": sender_name
	})
	if sender_type != "system":
		_contacts[cid]["last_preview"] = text.replace("\n", " ")

func _refresh_contact_list() -> void:
	for ch in _contact_list_vbox.get_children():
		ch.queue_free()

	for cid in _contact_order:
		var c: Dictionary = _contacts[cid]
		var is_sel := (cid == _selected_id)

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 62)
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.focus_mode = Control.FOCUS_NONE

		var st_n := StyleBoxFlat.new()
		st_n.bg_color = Color(0.775, 0.775, 0.775, 1.0) if is_sel else Color(0.91, 0.905, 0.90, 1.0)
		row_btn.add_theme_stylebox_override("normal", st_n)

		var st_h := StyleBoxFlat.new()
		st_h.bg_color = Color(0.84, 0.84, 0.84, 1.0) if not is_sel else Color(0.775, 0.775, 0.775, 1.0)
		row_btn.add_theme_stylebox_override("hover", st_h)
		row_btn.add_theme_stylebox_override("pressed", st_n)

		var captured_id := cid
		row_btn.pressed.connect(func(): _select_contact(captured_id))
		_contact_list_vbox.add_child(row_btn)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_bottom", 10)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(margin)

		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(h)

		# 头像 + 红点容器
		var av_wrap := Control.new()
		av_wrap.custom_minimum_size = Vector2(42, 42)
		av_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(av_wrap)

		var cname := str(c["name"])
		var first_char := cname.substr(0, 1) if cname.length() > 0 else "友"
		var av := _make_avatar(first_char, c["color"], 40)
		av.position = Vector2(0, 2)
		av_wrap.add_child(av)

		var unread := int(c["unread"])
		var has_pending := not (c["pending_event"] as Dictionary).is_empty()
		if unread > 0 or has_pending:
			var dot := Label.new()
			dot.position = Vector2(28, -2)
			dot.custom_minimum_size = Vector2(18, 16)
			dot.text = str(maxi(unread, 1))
			dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			dot.add_theme_font_size_override("font_size", 10)
			dot.add_theme_color_override("font_color", Color(1, 1, 1, 1))
			var ds := StyleBoxFlat.new()
			ds.bg_color = Color(0.96, 0.24, 0.24, 1.0)
			ds.set_corner_radius_all(8)
			dot.add_theme_stylebox_override("normal", ds)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			av_wrap.add_child(dot)

		# 姓名 + 时间 + 预览
		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.alignment = BoxContainer.ALIGNMENT_CENTER
		info_v.add_theme_constant_override("separation", 3)
		info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(info_v)

		var top_r := HBoxContainer.new()
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_v.add_child(top_r)

		var name_l := Label.new()
		name_l.text = cname
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.clip_text = true
		name_l.add_theme_font_size_override("font_size", 14)
		name_l.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08, 1.0))
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_r.add_child(name_l)

		var time_l := Label.new()
		time_l.text = str(c["last_time"])
		time_l.add_theme_font_size_override("font_size", 11)
		time_l.add_theme_color_override("font_color", Color(0.58, 0.58, 0.58, 1.0))
		time_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_r.add_child(time_l)

		var prev_l := Label.new()
		prev_l.text = ("[待回复] " if has_pending else "") + str(c["last_preview"])
		prev_l.clip_text = true
		prev_l.add_theme_font_size_override("font_size", 12)
		prev_l.add_theme_color_override("font_color", Color(0.84, 0.22, 0.20, 1.0) if has_pending else Color(0.52, 0.52, 0.52, 1.0))
		prev_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_v.add_child(prev_l)

func _select_contact(cid: String) -> void:
	_selected_id = cid
	if _contacts.has(cid):
		_contacts[cid]["unread"] = 0
	_refresh_contact_list()
	_render_chat(cid)
	_emit_total_unread()

func _render_chat(cid: String) -> void:
	if not _contacts.has(cid):
		return
	var c: Dictionary = _contacts[cid]
	_chat_header.text = str(c["name"])
	var npc_id := str(c["npc_id"])
	if npc_id != "" and GameState.npc_states.has(npc_id):
		var st: Dictionary = GameState.npc_states[npc_id]
		var aff := int(st.get("affinity", 50))
		_chat_sub.text = "%s  ·  关系评估：%d (%s)" % [str(c["role"]), aff, GameState.get_npc_affinity_grade(aff)]
	else:
		_chat_sub.text = str(c["role"])

	for child in _msg_vbox.get_children():
		child.queue_free()
	for m in c["messages"]:
		_append_bubble_node(m, c["color"], str(c["name"]).substr(0, 1))

	for child in _reply_vbox.get_children():
		child.queue_free()

	var pending: Dictionary = c["pending_event"]
	if pending.is_empty():
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_reply_vbox.add_child(spacer)

		var bot_row := HBoxContainer.new()
		_reply_vbox.add_child(bot_row)

		var tip := Label.new()
		tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tip.text = "等待对方发送新消息..."
		tip.add_theme_font_size_override("font_size", 12)
		tip.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1.0))
		bot_row.add_child(tip)

		var send_btn := Label.new()
		send_btn.text = "  发送(S)  "
		send_btn.add_theme_font_size_override("font_size", 13)
		send_btn.add_theme_color_override("font_color", Color(0.03, 0.72, 0.36, 0.7))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.91, 0.91, 0.91, 1.0)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		send_btn.add_theme_stylebox_override("normal", sb)
		bot_row.add_child(send_btn)
	elif pending.get("kind") == "character":
		var ev_id := str(pending.get("event_id", ""))
		for ch in pending.get("choices", []):
			var b := _make_wechat_reply_btn(str(ch.get("label", "")))
			var choice_id := str(ch.get("id", ""))
			var choice_label := str(ch.get("label", ""))
			b.pressed.connect(func():
				_add_message(cid, "me", choice_label, "林深")
				var res := GameState.apply_character_event_choice(ev_id, choice_id)
				_add_message(cid, "system", res)
				_contacts[cid]["pending_event"] = {}
				_refresh_contact_list()
				_render_chat(cid)
				_emit_total_unread()
			)
			_reply_vbox.add_child(b)
	elif pending.get("kind") == "simple":
		var payload: Dictionary = pending.get("payload", {})
		var b_ok := _make_wechat_reply_btn("好的，收到，我这就注意。")
		b_ok.pressed.connect(func():
			_add_message(cid, "me", "好的，收到，我这就注意。", "林深")
			var rec := float(payload.get("recover", 0.0))
			var bonus := float(payload.get("max_bonus", 0.0))
			var reduce := float(payload.get("drain_reduce", 0.0))
			if rec > 0.0 or bonus > 0.0 or reduce > 0.0:
				GameState.apply_external_energy_reward(rec, bonus, reduce)
				_add_message(cid, "system", "已收到同事关照，状态恢复")
			_contacts[cid]["pending_event"] = {}
			_refresh_contact_list()
			_render_chat(cid)
			_emit_total_unread()
		)
		_reply_vbox.add_child(b_ok)

	call_deferred("_scroll_to_bottom")

func _make_wechat_reply_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = "  回复： " + txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.08, 0.10, 0.08, 1.0))
	b.add_theme_color_override("font_hover_color", Color(0.02, 0.45, 0.22, 1.0))

	var st := StyleBoxFlat.new()
	st.bg_color = Color(1.0, 1.0, 1.0, 1.0)
	st.border_width_left = 3
	st.border_width_top = 1
	st.border_width_right = 1
	st.border_width_bottom = 1
	st.border_color = Color(0.03, 0.76, 0.38, 0.85)
	st.set_corner_radius_all(4)
	b.add_theme_stylebox_override("normal", st)

	var st_h := st.duplicate() as StyleBoxFlat
	st_h.bg_color = Color(0.90, 0.98, 0.92, 1.0)
	b.add_theme_stylebox_override("hover", st_h)
	return b

func _scroll_to_bottom() -> void:
	if _msg_scroll != null:
		_msg_scroll.scroll_vertical = int(_msg_scroll.get_v_scroll_bar().max_value)

func _append_bubble_node(m: Dictionary, other_col: Color, other_char: String) -> void:
	var mtype := str(m.get("type", "system"))
	var txt := str(m.get("text", ""))

	if mtype == "system":
		var cen := CenterContainer.new()
		_msg_vbox.add_child(cen)
		var sys := Label.new()
		sys.text = txt
		sys.add_theme_font_size_override("font_size", 11)
		sys.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.96))
		var ss := StyleBoxFlat.new()
		ss.bg_color = Color(0.84, 0.84, 0.84, 1.0)
		ss.set_corner_radius_all(4)
		ss.content_margin_left = 10
		ss.content_margin_right = 10
		ss.content_margin_top = 3
		ss.content_margin_bottom = 3
		sys.add_theme_stylebox_override("normal", ss)
		cen.add_child(sys)
		return

	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_END if mtype == "me" else BoxContainer.ALIGNMENT_BEGIN
	_msg_vbox.add_child(row)

	var bubble := PanelContainer.new()
	var b_st := StyleBoxFlat.new()
	if mtype == "me":
		# 经典微信绿 #95ec69
		b_st.bg_color = Color(0.584, 0.925, 0.412, 1.0)
		b_st.border_color = Color(0.52, 0.84, 0.36, 0.9)
	else:
		# 纯白气泡 #ffffff
		b_st.bg_color = Color(1.0, 1.0, 1.0, 1.0)
		b_st.border_color = Color(0.90, 0.90, 0.90, 1.0)
	b_st.border_width_left = 1
	b_st.border_width_top = 1
	b_st.border_width_right = 1
	b_st.border_width_bottom = 1
	b_st.set_corner_radius_all(5)
	b_st.content_margin_left = 12
	b_st.content_margin_right = 12
	b_st.content_margin_top = 9
	b_st.content_margin_bottom = 9
	bubble.add_theme_stylebox_override("panel", b_st)

	var lbl := Label.new()
	lbl.text = txt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = Vector2(minf(float(txt.length()) * 14.0 + 24.0, 360.0), 0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08, 1.0))
	bubble.add_child(lbl)

	if mtype == "me":
		row.add_child(bubble)
		row.add_child(_make_avatar("林", Color(0.08, 0.58, 0.42, 1.0), 34))
	else:
		row.add_child(_make_avatar(other_char, other_col, 34))
		row.add_child(bubble)

func get_total_unread() -> int:
	var total := 0
	for cid in _contacts:
		total += int(_contacts[cid]["unread"])
		if not (_contacts[cid]["pending_event"] as Dictionary).is_empty() and int(_contacts[cid]["unread"]) == 0:
			total += 1
	return total

func _emit_total_unread() -> void:
	var tot := get_total_unread()
	if _nav_unread_badge != null:
		_nav_unread_badge.visible = tot > 0
		_nav_unread_badge.text = str(tot)
	unread_count_changed.emit(tot)
