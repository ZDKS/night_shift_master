extends Node
## 全局事件总线：解耦三视角 UI、时间波次、事件导演、精力档位、三元幻觉与结局触发

signal view_changed(view_name: String)
signal shift_time_updated(minutes_since_midnight: int, formatted_time: String)
signal wave_phase_changed(phase_name: String, phase_label: String)
signal time_speed_changed(speed_multiplier: float, is_paused: bool)
signal resources_updated()
signal fatigue_tier_changed(new_tier: String, label_text: String)
signal hallucination_weights_updated(interference: float, sensory: float, cognitive: float)

signal active_anomalies_changed(active_list: Array)
signal anomaly_logged(anomaly_id: String, action: String, result_text: String)
signal story_event_triggered(event_data: Dictionary)

signal clue_unlocked(clue_id: String)
signal npc_affinity_changed(npc_id: String, new_affinity: int)
signal npc_state_changed(npc_id: String)
signal character_event_resolved(event_id: String, choice_id: String, result_text: String)
signal database_updated(section: String)
signal night_completed(night_number: int)
signal game_over_triggered(reason_code: String, title: String, detail: String)
