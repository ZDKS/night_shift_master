extends Control
class_name RelationGraphCanvas
## 线索-人物-事件可视化关系图谱画布（支持点击高亮关联路径、拖拽平移、滚轮缩放、轨道/夜次筛选）

signal node_selected(node_type: String, node_id: String, connected_summary: String)

var _nodes: Array[Dictionary] = [] # {type, id, label, sublabel, rect, color, accent, active}
var _edges: Array[Dictionary] = [] # {from_idx, to_idx, color}
var _selected_idx: int = -1
var _hover_idx: int = -1

var _pan_offset: Vector2 = Vector2(24.0, 24.0)
var _zoom: float = 1.0
var _is_panning: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO

var filter_track: String = "all" # all / lab / mimic
var filter_night: int = 0        # 0 = all, 1..8
var filter_unlocked_only: bool = false

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	rebuild_graph()

func reset_view() -> void:
	_pan_offset = Vector2(24.0, 24.0)
	_zoom = 1.0
	queue_redraw()

func rebuild_graph() -> void:
	_nodes.clear()
	_edges.clear()
	_selected_idx = -1

	var npc_indices: Dictionary = {}
	var event_indices: Dictionary = {}
	var clue_indices: Dictionary = {}

	# 1. 过滤并构建人物节点（左列）
	var y_npc := 40.0
	var col_npc_x := 30.0
	for npc in DataManager.npcs:
		var nid := str(npc.get("id", ""))
		var state: Dictionary = GameState.npc_states.get(nid, npc)
		var aff := int(state.get("affinity", 50))
		var replaced := bool(state.get("replaced", false))
		var alive := bool(state.get("alive", true))
		var promoted := bool(state.get("promoted", false))

		var accent := Color(0.28, 0.78, 0.85, 1.0)
		if not alive or replaced:
			accent = Color(0.92, 0.28, 0.34, 1.0)
		elif aff < 25:
			accent = Color(0.95, 0.45, 0.25, 1.0)
		elif promoted or aff >= 80:
			accent = Color(0.32, 0.90, 0.56, 1.0)

		var tag_str := "好感:%d" % aff
		if replaced:
			tag_str += " [已替换]"
		elif not alive:
			tag_str += " [阵亡]"
		elif promoted:
			tag_str += " [已晋升]"

		var idx := _nodes.size()
		npc_indices[nid] = idx
		_nodes.append({
			"type": "npc",
			"id": nid,
			"label": str(npc.get("name", nid)),
			"sublabel": "%s | %s" % [str(npc.get("role", "")), tag_str],
			"rect": Rect2(col_npc_x, y_npc, 230.0, 48.0),
			"color": Color(0.09, 0.14, 0.18, 0.95),
			"accent": accent,
			"active": alive and not replaced
		})
		y_npc += 60.0

	# 2. 过滤并构建人物事件节点（中列）
	var y_ev := 40.0
	var col_ev_x := 390.0
	for ev in DataManager.character_events:
		var ev_id := str(ev.get("id", ""))
		var n_min := int(ev.get("night_min", 1))
		var n_max := int(ev.get("night_max", 8))
		if filter_night > 0 and (filter_night < n_min or filter_night > n_max):
			continue
		var completed := GameState.completed_events.has(ev_id)
		if filter_unlocked_only and not completed:
			continue

		var ev_type := str(ev.get("event_type", "daily_bond"))
		var accent := Color(0.40, 0.80, 0.60, 1.0)
		match ev_type:
			"promotion":
				accent = Color(0.35, 0.85, 0.95, 1.0)
			"crisis":
				accent = Color(0.95, 0.42, 0.32, 1.0)
			"clue_verify":
				accent = Color(0.95, 0.76, 0.28, 1.0)
			"climax":
				accent = Color(0.88, 0.48, 0.96, 1.0)
			"lure":
				accent = Color(0.96, 0.22, 0.45, 1.0)

		var night_tag := "N%d" % n_min if n_min == n_max else "N%d-N%d" % [n_min, n_max]
		var status_mark := "✓ " if completed else "○ "
		var idx := _nodes.size()
		event_indices[ev_id] = idx
		_nodes.append({
			"type": "event",
			"id": ev_id,
			"label": "%s[%s] %s" % [status_mark, night_tag, str(ev.get("title", ev_id))],
			"sublabel": str(ev.get("event_type_label", ev_type)),
			"rect": Rect2(col_ev_x, y_ev, 310.0, 48.0),
			"color": Color(0.10, 0.14, 0.12, 0.95) if completed else Color(0.08, 0.10, 0.14, 0.95),
			"accent": accent,
			"active": completed
		})
		y_ev += 60.0

	# 3. 过滤并构建线索节点（右列）
	var y_clue := 40.0
	var col_clue_x := 840.0
	for clue in DataManager.clues:
		var cid := str(clue.get("id", ""))
		var track := str(clue.get("track", "lab"))
		if filter_track != "all" and track != filter_track:
			continue
		if filter_night > 0:
			var nights: Array = clue.get("nights", [])
			var matches_night := false
			for n in nights:
				if int(n) == filter_night:
					matches_night = true
					break
			if not matches_night:
				continue
		var unlocked := GameState.unlocked_clues.has(cid)
		if filter_unlocked_only and not unlocked:
			continue

		var accent := Color(0.95, 0.68, 0.25, 1.0) if track == "lab" else Color(0.86, 0.38, 0.72, 1.0)
		var status_mark := "★ " if unlocked else "· "
		var idx := _nodes.size()
		clue_indices[cid] = idx
		_nodes.append({
			"type": "clue",
			"id": cid,
			"label": "%s[%s] %s" % [status_mark, cid, str(clue.get("title", cid))],
			"sublabel": "%s | %d重认证" % [str(clue.get("tier", "")), int(clue.get("cross_verify_level", 1))],
			"rect": Rect2(col_clue_x, y_clue, 270.0, 44.0),
			"color": Color(0.16, 0.13, 0.08, 0.95) if (unlocked and track == "lab") else (Color(0.15, 0.09, 0.15, 0.95) if unlocked else Color(0.08, 0.09, 0.12, 0.92)),
			"accent": accent,
			"active": unlocked
		})
		y_clue += 52.0

	# 4. 建立 NPC <-> Event 与 Event <-> Clue 连线
	for ev in DataManager.character_events:
		var ev_id := str(ev.get("id", ""))
		if not event_indices.has(ev_id):
			continue
		var ev_idx: int = event_indices[ev_id]
		for nid in ev.get("npc_ids", []):
			if npc_indices.has(str(nid)):
				_edges.append({
					"from_idx": npc_indices[str(nid)],
					"to_idx": ev_idx,
					"color": Color(0.32, 0.76, 0.85, 0.45)
				})
		# 收集事件关联的线索（前置线索 + 分支解锁线索）
		var linked_clues: Dictionary = {}
		for req in ev.get("required_clues", []):
			linked_clues[str(req)] = true
		for ch in ev.get("choices", []):
			for cid in ch.get("unlock_clues", []):
				linked_clues[str(cid)] = true
		for cid in linked_clues.keys():
			if clue_indices.has(cid):
				_edges.append({
					"from_idx": ev_idx,
					"to_idx": clue_indices[cid],
					"color": Color(0.95, 0.72, 0.30, 0.45)
				})

	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom = clampf(_zoom * 1.1, 0.45, 1.8)
			queue_redraw()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom = clampf(_zoom / 1.1, 0.45, 1.8)
			queue_redraw()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_panning = mb.pressed
			_last_mouse_pos = mb.position
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var hit := _hit_test(mb.position)
			if hit != -1:
				_selected_idx = hit
				_emit_selection(hit)
				queue_redraw()
			else:
				_is_panning = true
				_last_mouse_pos = mb.position
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_is_panning = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_panning:
			_pan_offset += mm.position - _last_mouse_pos
			_last_mouse_pos = mm.position
			queue_redraw()
		else:
			var prev_hover := _hover_idx
			_hover_idx = _hit_test(mm.position)
			if prev_hover != _hover_idx:
				queue_redraw()

func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return (screen_pos - _pan_offset) / _zoom

func _hit_test(screen_pos: Vector2) -> int:
	var wp := _screen_to_world(screen_pos)
	for i in range(_nodes.size() - 1, -1, -1):
		var r: Rect2 = _nodes[i]["rect"]
		if r.has_point(wp):
			return i
	return -1

func _emit_selection(idx: int) -> void:
	var n: Dictionary = _nodes[idx]
	var related_lines: PackedStringArray = []
	for e in _edges:
		if int(e["from_idx"]) == idx:
			var target: Dictionary = _nodes[int(e["to_idx"])]
			related_lines.append("→ [%s] %s" % [target["type"].to_upper(), target["label"]])
		elif int(e["to_idx"]) == idx:
			var src: Dictionary = _nodes[int(e["from_idx"])]
			related_lines.append("← [%s] %s" % [src["type"].to_upper(), src["label"]])
	var summary := "\n".join(related_lines) if not related_lines.is_empty() else "（当前筛选条件下无直接连线）"
	node_selected.emit(str(n["type"]), str(n["id"]), summary)

func _draw() -> void:
	# 背景与网格
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.047, 0.062, 1.0), true)
	var grid_step := 40.0 * _zoom
	if grid_step >= 12.0:
		var start_x := fmod(_pan_offset.x, grid_step)
		var start_y := fmod(_pan_offset.y, grid_step)
		var x := start_x
		while x < size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.08, 0.11, 0.14, 0.5), 1.0)
			x += grid_step
		var y := start_y
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.08, 0.11, 0.14, 0.5), 1.0)
			y += grid_step

	draw_set_transform(_pan_offset, 0.0, Vector2(_zoom, _zoom))

	var font := ThemeDB.fallback_font
	# 列标题
	draw_string(font, Vector2(30.0, 22.0), "● 人物关系网 (NPC)", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.45, 0.85, 0.92, 1.0))
	draw_string(font, Vector2(390.0, 22.0), "● 人物事件时间轴 (Events)", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.45, 0.90, 0.65, 1.0))
	draw_string(font, Vector2(840.0, 22.0), "● 线索库 (A1-A4 / B1-B3)", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.96, 0.74, 0.35, 1.0))

	# 计算高亮集合
	var connected_set: Dictionary = {}
	if _selected_idx != -1:
		connected_set[_selected_idx] = true
		for e in _edges:
			if int(e["from_idx"]) == _selected_idx:
				connected_set[int(e["to_idx"])] = true
			elif int(e["to_idx"]) == _selected_idx:
				connected_set[int(e["from_idx"])] = true

	# 绘制连线（平滑折线/曲线）
	for e in _edges:
		var fi: int = int(e["from_idx"])
		var ti: int = int(e["to_idx"])
		var is_hl := (_selected_idx == -1) or (fi == _selected_idx or ti == _selected_idx)
		var col: Color = e["color"]
		var width := 1.4
		if _selected_idx != -1:
			if is_hl:
				col.a = 0.95
				width = 2.6
			else:
				col.a = 0.08
				width = 1.0
		var r1: Rect2 = _nodes[fi]["rect"]
		var r2: Rect2 = _nodes[ti]["rect"]
		var p1 := Vector2(r1.position.x + r1.size.x, r1.position.y + r1.size.y * 0.5)
		var p2 := Vector2(r2.position.x, r2.position.y + r2.size.y * 0.5)
		var mid_x := (p1.x + p2.x) * 0.5
		var pts := PackedVector2Array([
			p1,
			Vector2(mid_x, p1.y),
			Vector2(mid_x, p2.y),
			p2
		])
		draw_polyline(pts, col, width, true)

	# 绘制节点
	for i in range(_nodes.size()):
		var n: Dictionary = _nodes[i]
		var r: Rect2 = n["rect"]
		var dimmed := (_selected_idx != -1 and not connected_set.has(i))
		var bg: Color = n["color"]
		var acc: Color = n["accent"]
		if dimmed:
			bg.a = 0.25
			acc.a = 0.22

		draw_rect(r, bg, true)
		# 左侧彩色状态条
		draw_rect(Rect2(r.position, Vector2(5.0, r.size.y)), acc, true)
		# 边框
		var border_col := Color(1.0, 0.95, 0.6, 1.0) if i == _selected_idx else (Color(0.75, 0.9, 1.0, 0.9) if i == _hover_idx else acc)
		var border_w := 2.4 if i == _selected_idx else 1.2
		draw_rect(r, border_col, false, border_w)

		var txt_col := Color(0.93, 0.96, 0.98, 0.28 if dimmed else 1.0)
		var sub_col := Color(0.65, 0.74, 0.80, 0.22 if dimmed else 0.95)
		draw_string(font, r.position + Vector2(12.0, 20.0), _truncate(str(n["label"]), 26), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 18.0, 13, txt_col)
		draw_string(font, r.position + Vector2(12.0, 38.0), _truncate(str(n["sublabel"]), 30), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 18.0, 11, sub_col)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 左下角操作提示
	draw_string(font, Vector2(14.0, size.y - 12.0), "操作提示：左键点击节点高亮关联路径 | 左键/右键拖拽画布平移 | 滚轮缩放 (%.0f%%)" % (_zoom * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.68, 0.74, 0.85))

func _truncate(s: String, max_len: int) -> String:
	if s.length() <= max_len:
		return s
	return s.substr(0, max_len - 1) + "…"
