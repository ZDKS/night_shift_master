extends Node
## 时间系统（00:00 ~ 06:00 虚拟时钟 + 三时段波次状态机 + 定点事件调度）

enum WavePhase {
	WARMUP,           # 00:00 - 01:30 开场热身波
	CORE_PRESSURE,    # 01:30 - 04:00 核心高压波
	DAWN_CONVERGENCE  # 04:00 - 06:00 黎明收束波（05:30 后停止新随机异常）
}

const WAVE_LABELS := {
	WavePhase.WARMUP: "开场热身波 (00:00-01:30)",
	WavePhase.CORE_PRESSURE: "核心高压波 (01:30-04:00)",
	WavePhase.DAWN_CONVERGENCE: "黎明收束波 (04:00-06:00)"
}

const NO_NEW_RANDOM_ANOMALY_MINUTE := 330.0 # 05:30

var base_time_speed: float = 2.0 # 默认 1 现实秒 = 2 游戏分钟
var speed_multiplier: float = 1.0 # 1.0 / 2.0 / 4.0
var current_phase: WavePhase = WavePhase.WARMUP
var _scheduled_events: Array[Dictionary] = []

func reset_for_night() -> void:
	current_phase = WavePhase.WARMUP
	_scheduled_events.clear()
	EventBus.wave_phase_changed.emit(WavePhase.keys()[current_phase], WAVE_LABELS[current_phase])

func schedule_timed_event(trigger_minute: float, event_id: String, payload: Dictionary = {}) -> void:
	_scheduled_events.append({
		"minute": trigger_minute,
		"id": event_id,
		"payload": payload,
		"fired": false
	})

func set_speed_multiplier(mult: float) -> void:
	speed_multiplier = clampf(mult, 0.5, 8.0)
	EventBus.time_speed_changed.emit(speed_multiplier, GameState.is_paused)

func toggle_pause() -> void:
	GameState.is_paused = not GameState.is_paused
	EventBus.time_speed_changed.emit(speed_multiplier, GameState.is_paused)

func is_random_spawn_allowed() -> bool:
	return GameState.shift_minutes < NO_NEW_RANDOM_ANOMALY_MINUTE

func tick(delta_seconds: float) -> void:
	if not GameState.is_shift_running or GameState.is_paused:
		return
	var delta_minutes := delta_seconds * base_time_speed * speed_multiplier
	_advance_internal(delta_minutes)

func fast_forward(game_minutes: float) -> void:
	if not GameState.is_shift_running:
		return
	_advance_internal(game_minutes)

func _advance_internal(delta_minutes: float) -> void:
	GameState.tick_energy_and_hallucination(delta_minutes)
	_update_wave_phase()
	_check_scheduled_events()

func _update_wave_phase() -> void:
	var m := GameState.shift_minutes
	var next_phase: WavePhase
	if m < 90.0:
		next_phase = WavePhase.WARMUP
	elif m < 240.0:
		next_phase = WavePhase.CORE_PRESSURE
	else:
		next_phase = WavePhase.DAWN_CONVERGENCE

	if next_phase != current_phase:
		current_phase = next_phase
		EventBus.wave_phase_changed.emit(WavePhase.keys()[current_phase], WAVE_LABELS[current_phase])

func _check_scheduled_events() -> void:
	for ev in _scheduled_events:
		if not ev["fired"] and GameState.shift_minutes >= float(ev["minute"]):
			ev["fired"] = true
			EventBus.story_event_triggered.emit({
				"id": ev["id"],
				"minute": ev["minute"],
				"payload": ev["payload"]
			})
