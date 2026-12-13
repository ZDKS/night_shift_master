# 《夜班：行为异常》Godot 4.x 剧本驱动与系统实现架构说明（v2.0）

> **更新说明（v2.0）**：
> 1. **精力系统重构**：取消“单次操作扣点”的束缚感，改为**随时间自然递减 + 外部奖励扩充上限与触发回复事件 + 粗颗粒度体感档位（清醒/疲惫/恍惚/濒临极限）**。
> 2. **三元干扰与幻觉融合模型**：将精神压迫拆解为 **系统干扰（介质层） + 感官恐怖幻觉（视听直觉层） + 认知判断幻觉（信息推理层）**，由 `(当前精力档位 × 当前夜次)` 共同驱动，并在 **第 8 夜（含满精力通关）激活终局压制保底**，按不同结局路线动态分配三元比例。
> 3. **可落地原型代码**：附带零外部美术依赖的 Godot 4.2+ 完整可运行 GDScript 原型。

---

## 一、 工程目录结构规划（`res://`）

```text
res://
├── autoload/                        # 全局单例 (AutoLoad)
│   ├── GameState.gd                 # 全局存档、粗颗粒度精力状态机、三元干扰/幻觉权重计算、结局判定
│   ├── HallucinationFilter.gd       # 认知幻觉文本过滤中间件（含瞬时错觉与跨视角锚点破除）
│   ├── TimeManager.gd               # 00:00 - 06:00 虚拟时钟与三阶段波次调度器
│   ├── ClueBoardManager.gd          # A/B 线索库存、双重/三重交叉认证引擎
│   ├── NpcManager.gd                # 9核心 + 4晋升 NPC 好感度、回复事件触发与状态机
│   ├── AnomalyDirector.gd           # 72条异常池抽取、防背板微调与并发冲突控制
│   └── EventBus.gd                  # 全局信号总线
├── data/                            # 数据驱动配置库（.tres & JSON）
│   ├── anomalies/                   # 72个 AnomalyData.tres
│   ├── clues/                       # 38个 ClueData.tres
│   ├── npcs/                        # 13个 NpcProfile.tres
│   └── nights/                      # night_01.json ~ night_08.json
├── scenes/
│   ├── main/SecurityRoom.tscn       # 2.5D 转椅三视角主场景
│   ├── views/                       # 主屏OS / 右侧传递窗 / 下方物理桌面（绝对真实锚点）
│   └── apps/                        # CCTV / HIS病历 / 门禁中控 / NetSniffer / 线索合成板
└── shaders/
	└── mimic_and_fatigue.gdshader   # 60Hz系统干扰 + 疲惫暗角 + 感官残影着色器
```

---

## 二、 精力系统与三元幻觉融合机制规范

### 1. 粗颗粒度精力档位与后台浮点模型
后台持续维护 `energy_current`（当前精力）与 `energy_max`（动态精力上限，初始 `100.0`），随 `00:00 → 06:00` 时间流逝自然递减（普通操作不扣精力，保障调查自由度）。前台仅展示 **4 档粗颗粒度体感状态**：

| 档位枚举 | 精力占比区间 | 视听与界面体感反馈 | 三元触发层级 |
| :--- | :---: | :--- | :--- |
| **`CLEAR`（清醒）** | `70% ~ 100%` | 画面锐利，底噪极低，状态词“精神尚可” | 仅微弱**系统干扰**，无幻觉 |
| **`TIRED`（疲惫）** | `40% ~ 69%` | 边缘轻微暗角，偶发眼皮眨眼遮罩，状态词“有些困倦” | **系统干扰**抬升，偶发**感官恐怖幻觉** |
| **`HAZY`（恍惚）** | `15% ~ 39%` | 镜头焦距微晃，60Hz/环境底噪增强，状态词“意识恍惚” | 激活**认知判断幻觉**（屏幕文本前 `1.5s` 跳字重影，二次核验恢复） |
| **`CRITICAL`（濒临极限）** | `< 15%` | 边缘重影发虚、呼吸心跳声放大，状态词“快撑不住了” | 三元全开；**下视角纸质条例与传递窗实物钢印永远不受幻觉污染** |

### 2. 外部精力回复与上限扩充事件
通过与院内外人物互动触发，而非“免费回血按钮”：
* **手机亲友关怀回复（苏晚 / 林妈 / 发小）**：深夜回应关心消息，恢复 `12 ~ 18` 点当前精力并增加好感；连续冷漠忽略则扣好感。
* **传递窗夜宵与物理补给（王思雨 / 沈小宇 / 赵建国）**：接收夜宵、热饮或外围提神补给，回复 `15 ~ 25` 点当前精力，并永久提升 `+10 ~ +15` 点 `energy_max`（总精力上限）。
* **盟友分担减负（晋升盟友 / 信任医护）**：在特定时段帮忙盯梢或开启频谱滤波，使后续时段的 `energy_drain_rate`（自然衰减速率）降低 `20% ~ 35%`。

### 3. 第 8 夜保底机制与按结局路线分配的“三元融合比例”
* **第 8 夜终局压制保底**：即便玩家拿满外部奖励、以 `100%` 满精力进入第 8 夜，系统也会施加**终局环境压制修正**，强制将等效精神状态拉入至少 **`HAZY`（恍惚）** 区间（凌晨高压波次推向 **`CRITICAL`（濒临极限）**），确保最后一晚必然体验到完整的干扰与幻觉张力。
* **三元比例配置表（`系统干扰 : 感官幻觉 : 认知幻觉`）**：

| 第 8 夜主导结局路线 | 融合比例 (`干扰 : 感官 : 认知`) | 体验侧重点与程序表现 |
| :--- | :---: | :--- |
| **【蛊声幻影】** | `20% : 30% : 50%` | 听觉与通讯认知幻觉主导，来电显示错乱、熟人尾音诱骗频发 |
| **【明诛暗纵】 / 【替罪入局】** | `35% : 20% : 45%` | 电子文档签名与档案闪回错觉偏高，营造被局部证据蒙蔽的迷雾 |
| **【与虎谋皮】 / 【顺水推舟】** | `50% : 35% : 15%` | 交易/共谋路线保持冷酷理智（认知幻觉极低），侧重信号与暗处窥视压迫 |
| **【破晓生还】** | `35% : 35% : 30%` | 绝境过载期三元齐发；随后队友逐一接入接管，依次剥离干扰、感官与认知幻觉 |
| **【孤岛沦陷】 / 【人间蒸发】** | `60% : 30% : 10%` | 60Hz 雪花与信号崩坏等系统干扰主导，强化孤立无援的物理绝望感 |
| **【安稳下班】** | `20% : 45% : 35%` | 画面干净但余光残影与交接单日期微跳频发，留下细思极恐的日常裂痕 |

---

## 三、 核心状态机与三元幻觉中间件代码（Godot 4.2+）

### 1. 全局状态机：`res://autoload/GameState.gd`
```gdscript
extends Node

signal fatigue_tier_changed(new_tier: String, label_text: String)
signal hallucination_weights_updated(interference: float, sensory: float, cognitive: float)
signal night_ended(ending_id: String, title: String, desc: String)

enum FatigueTier { CLEAR, TIRED, HAZY, CRITICAL }

# --- 进度与精力核心变量 ---
var current_night: int = 1                     # 1 ~ 8
var time_minutes: float = 0.0                  # 0.0 ~ 360.0 (00:00 ~ 06:00)
var energy_max: float = 100.0                  # 可通过外部补给奖励提升
var energy_current: float = 100.0
var base_drain_per_minute: float = 0.22        # 每游戏分钟自然衰减（约6小时自然消耗80点）
var drain_multiplier: float = 1.0              # 盟友分担减负系数（如 0.75）
var current_fatigue_tier: FatigueTier = FatigueTier.CLEAR

# --- 三元干扰与幻觉实时输出权重 (0.0 ~ 1.0) ---
var weight_interference: float = 0.0           # 系统干扰（60Hz雪花、卡顿、底噪）
var weight_sensory: float = 0.0                # 感官恐怖幻觉（残影、窥视、幻听）
var weight_cognitive: float = 0.0              # 认知判断幻觉（病历/通讯瞬时跳字错觉）

# --- 剧情与结局核心变量 ---
var panic_level: int = 0
var hospital_alert: int = 0
var inst_stance: int = 0
var lure_suscept: bool = false
var lychee_turn: bool = false
var lab_exposed_early: bool = false

# 每周目推进精力自然衰减并更新三元权重
func tick_energy_and_hallucination(delta_game_minutes: float) -> void:
	energy_current = clampf(
		energy_current - delta_game_minutes * base_drain_per_minute * drain_multiplier,
		0.0,
		energy_max
	)
	_recalculate_fatigue_and_weights()

# 外部奖励触发：回复精力 & 扩充总上限
func apply_external_energy_reward(recover_amount: float, max_bonus: float = 0.0, drain_reduce: float = 0.0) -> void:
	if max_bonus > 0.0:
		energy_max += max_bonus
	if drain_reduce > 0.0:
		drain_multiplier = maxf(0.4, drain_multiplier - drain_reduce)
	energy_current = clampf(energy_current + recover_amount, 0.0, energy_max)
	_recalculate_fatigue_and_weights()

func _recalculate_fatigue_and_weights() -> void:
	var ratio: float = energy_current / maxf(1.0, energy_max)
	
	# 1. 计算粗颗粒度档位
	var new_tier: FatigueTier
	if ratio >= 0.70:
		new_tier = FatigueTier.CLEAR
	elif ratio >= 0.40:
		new_tier = FatigueTier.TIRED
	elif ratio >= 0.15:
		new_tier = FatigueTier.HAZY
	else:
		new_tier = FatigueTier.CRITICAL
		
	# 2. 第8夜终局压制保底：即使满精力，也强制至少进入 HAZY（凌晨03:00后强制进入 CRITICAL）
	if current_night == 8:
		if time_minutes >= 180.0:
			new_tier = FatigueTier.CRITICAL
		elif new_tier < FatigueTier.HAZY:
			new_tier = FatigueTier.HAZY
			
	if new_tier != current_fatigue_tier:
		current_fatigue_tier = new_tier
		var labels = {
			FatigueTier.CLEAR: "【清醒】精神尚可",
			FatigueTier.TIRED: "【疲惫】有些困倦",
			FatigueTier.HAZY: "【恍惚】意识恍惚",
			FatigueTier.CRITICAL: "【濒临极限】快撑不住了"
		}
		fatigue_tier_changed.emit(FatigueTier.keys()[new_tier], labels[new_tier])
	
	# 3. 计算总压迫强度 (由 夜次基线 + 精力缺失 共同决定)
	var night_factor: float = clampf((current_night - 1) / 7.0, 0.1, 1.0)
	var fatigue_factor: float = clampf(1.0 - ratio, 0.0, 1.0)
	var total_pressure: float = clampf(night_factor * 0.55 + fatigue_factor * 0.65, 0.05, 1.0)
	if current_night == 8:
		total_pressure = maxf(total_pressure, 0.75) # 第8夜保底高压
		
	# 4. 获取当前倾向的三元融合比例 (系统干扰 : 感官幻觉 : 认知幻觉)
	var split: Vector3 = _get_current_route_split()
	weight_interference = total_pressure * split.x
	weight_sensory      = total_pressure * split.y
	weight_cognitive    = total_pressure * split.z
	
	# 清醒档位下强制压制认知幻觉，疲惫档位下大幅限制认知幻觉
	if current_fatigue_tier == FatigueTier.CLEAR:
		weight_cognitive = 0.0
		weight_sensory *= 0.2
	elif current_fatigue_tier == FatigueTier.TIRED:
		weight_cognitive *= 0.15
		
	hallucination_weights_updated.emit(weight_interference, weight_sensory, weight_cognitive)

# 根据玩家当前路线倾向返回三元比例 (x=系统干扰, y=感官幻觉, z=认知幻觉)
func _get_current_route_split() -> Vector3:
	if lure_suscept:
		return Vector3(0.20, 0.30, 0.50) # 蛊声幻影：认知+听觉幻觉主导
	if inst_stance >= 30:
		return Vector3(0.50, 0.35, 0.15) # 与虎谋皮/顺水推舟：干扰与感官压迫为主，保持理智
	if lab_exposed_early and lychee_turn:
		return Vector3(0.35, 0.35, 0.30) # 破晓生还：全线爆发后由队友逐层剥离
	if ClueBoardManager.is_tier_complete("A3") and not ClueBoardManager.is_mimic_truth_proven():
		return Vector3(0.35, 0.20, 0.45) # 明诛暗纵/替罪入局：认知幻觉偏高
	if ClueBoardManager.is_mimic_truth_proven():
		return Vector3(0.60, 0.30, 0.10) # 孤岛沦陷：系统干扰主导
	return Vector3(0.20, 0.45, 0.35)     # 安稳下班：微妙视听与认知余韵
```

### 2. 认知幻觉文本过滤中间件：`res://autoload/HallucinationFilter.gd`
实现**“可破除性”设计铁律**：当 `weight_cognitive` 触发时，电子屏幕（HIS 病历、通讯消息）前 `1.5` 秒渲染扭曲/误导性错觉文本，玩家二次核验、放大或对照下视角纸质条例后自动还原真实信息。

```gdscript
extends Node

# 对电子屏幕文本进行认知幻觉过滤
# 返回 Dictionary: { "is_hallucinated": bool, "fake_text": String, "real_text": String }
func filter_digital_text(real_text: String, illusion_variant: String) -> Dictionary:
	if illusion_variant == "" or GameState.weight_cognitive <= 0.15:
		return { "is_hallucinated": false, "fake_text": real_text, "real_text": real_text }
		
	# 依据认知幻觉权重掷骰决定是否产生瞬时错觉
	if randf() < GameState.weight_cognitive:
		return {
			"is_hallucinated": true,
			"fake_text": illusion_variant,
			"real_text": real_text
		}
	return { "is_hallucinated": false, "fake_text": real_text, "real_text": real_text }
```

---

## 四、 零美术依赖可运行 MVP 原型（v2.0 完整单文件验证版）

将下方脚本挂载到新建场景 `MainMVP.tscn` 的根节点 `Control`（全屏矩形）上，无需任何外部贴图与 AutoLoad，即可直接按 **F5** 运行测试：**粗颗粒度精力衰减、外部补给回复与扩充上限、三元干扰/幻觉实时权重、病历认知跳字错觉与二次核验破除、第 8 夜保底压制与多结局结算**。

```gdscript
extends Control

# ==================== 精力与三元幻觉状态变量 ====================
var current_night: int = 1
var time_minutes: float = 0.0
var time_speed: float = 8.0            # 1秒 = 8游戏分钟，约45秒跑完单夜
var is_paused: bool = false

var energy_max: float = 100.0
var energy_current: float = 100.0
var drain_multiplier: float = 1.0

var w_interference: float = 0.0        # 系统干扰
var w_sensory: float = 0.0             # 感官幻觉
var w_cognitive: float = 0.0           # 认知幻觉

var clue_a: int = 0
var clue_b: int = 0
var panic_level: int = 0
var hospital_alert: int = 0
var wang_affinity: int = 55
var lee_affinity: int = 45
var lure_suscept: bool = false

# ==================== UI 节点引用 ====================
var view_container: Control
var status_lbl: Label
var fatigue_lbl: Label
var weights_lbl: Label
var cam_rect: ColorRect
var phantom_shadow_rect: ColorRect     # 感官恐怖幻觉：角落闪现黑影占位块
var cam_title_lbl: Label
var cam_desc_lbl: Label
var action_box: HBoxContainer
var his_output: RichTextLabel
var recheck_btn: Button
var log_lbl: Label

var pending_real_his_text: String = ""
var current_anomalies: Array[Dictionary] = []
var spawn_idx: int = 0
var spawn_timer: float = 0.0
var supply_event_done: bool = false

# 内置测试波次（含认知幻觉对比文本）
var demo_pool: Array[Dictionary] = [
	{
		"id": "N-01", "cat": "NORMAL", "cam": "CAM-01 (3F走廊)",
		"title": "304床老太太深夜徘徊",
		"desc": "白发老太太赤脚在走廊慢走。",
		"his_real": "【真实病历 #304】张桂兰，轻度阿尔茨海默，夜间偶发梦游，请温和引导，勿报异常。",
		"his_fake": "【？？？错觉】#304 病患已于三日前死亡！该个体无生命体征，立即上报清除！",
		"color": Color(0.22, 0.48, 0.32),
		"actions": [{"id": "IGNORE", "lbl": "放行并温和引导"}, {"id": "REPORT", "lbl": "上报安保异常"}],
		"correct": "IGNORE"
	},
	{
		"id": "E-01", "cat": "EXP", "cam": "CAM-04 (B1货运梯)",
		"title": "货梯信号屏蔽下行至B2层",
		"desc": "深夜货梯无呼叫下行至未登记B2层，伴随冷链箱转运。",
		"his_real": "【真实日志】权限密钥 DIRECTOR_WHITE_LIST 激活。参照《桌面红笔条例》：暗中留底，切勿上报！",
		"his_fake": "【？？？错觉】常规后勤设备自检，请立即点击【向院方上报】完成例行登记。",
		"color": Color(0.32, 0.24, 0.58),
		"actions": [{"id": "DRAFT", "lbl": "加密记录留底(不上报)"}, {"id": "REPORT", "lbl": "立即向院方上报"}],
		"correct": "DRAFT"
	},
	{
		"id": "P-04", "cat": "MIMIC", "cam": "CAM-03 (1F急诊连廊)",
		"title": "双机位同时出现王思雨 & 60Hz噪点",
		"desc": "急诊台与连廊同时出现同一张脸，画面伴随强烈横向雪花。",
		"his_real": "【真实排班】真王思雨正在1F配药，连廊为伪人冒充！请立即【锁死防火门】！",
		"his_fake": "【？？？错觉】王思雨正在加班巡查，请解除门禁放行。",
		"color": Color(0.62, 0.16, 0.24),
		"actions": [{"id": "LOCK", "lbl": "锁死防火门警戒"}, {"id": "IGNORE", "lbl": "放行"}],
		"correct": "LOCK"
	}
]

func _ready() -> void:
	_build_ui()
	_spawn_next()

func _process(delta: float) -> void:
	if is_paused: return
	
	var delta_min = delta * time_speed
	time_minutes += delta_min
	
	# 1. 精力随时间自然递减（普通调查操作完全不扣精力）
	energy_current = clampf(energy_current - delta_min * 0.24 * drain_multiplier, 0.0, energy_max)
	_update_fatigue_and_three_weights()
	_update_visual_effects()
	_update_hud()
	
	# 2. 02:00 触发外部奖励回复事件（王思雨传递窗送热饮 & 手机亲友关怀）
	if time_minutes >= 120.0 and not supply_event_done:
		supply_event_done = true
		_trigger_external_recovery_event()
	
	# 3. 定时投放异常
	spawn_timer += delta
	if spawn_timer >= 8.0 and spawn_idx < demo_pool.size():
		spawn_timer = 0.0
		_spawn_next()
		
	# 4. 06:00 结算结局
	if time_minutes >= 360.0:
		_finish_night()

func _update_fatigue_and_three_weights() -> void:
	var ratio = energy_current / energy_max
	var tier_idx = 0 # 0=清醒, 1=疲惫, 2=恍惚, 3=濒临极限
	if ratio >= 0.70: tier_idx = 0
	elif ratio >= 0.40: tier_idx = 1
	elif ratio >= 0.15: tier_idx = 2
	else: tier_idx = 3
	
	# 第8夜保底机制：哪怕满精力，也强制至少进入【恍惚】(2)，03:00后进入【濒临极限】(3)
	if current_night == 8:
		if time_minutes >= 180.0: tier_idx = 3
		elif tier_idx < 2: tier_idx = 2
		
	var tier_names = ["【清醒】精神尚可", "【疲惫】有些困倦", "【恍惚】意识恍惚", "【濒临极限】快撑不住了"]
	fatigue_lbl.text = tier_names[tier_idx]
	
	# 计算总压迫强度 & 三元融合比例 (默认按路线倾向动态切换)
	var night_base = clampf((current_night - 1) / 7.0, 0.15, 1.0)
	var pressure = clampf(night_base * 0.5 + (1.0 - ratio) * 0.65, 0.1, 1.0)
	if current_night == 8: pressure = maxf(pressure, 0.78)
	
	# 融合比例：系统干扰 : 感官幻觉 : 认知幻觉
	var split = Vector3(0.35, 0.35, 0.30)
	if clue_a >= 2 and clue_b < 2:
		split = Vector3(0.35, 0.20, 0.45) # 认知幻觉偏高
	elif clue_b >= 2 and clue_a < 2:
		split = Vector3(0.60, 0.30, 0.10) # 系统干扰主导
		
	w_interference = pressure * split.x
	w_sensory      = pressure * split.y
	w_cognitive    = pressure * split.z if tier_idx >= 2 else (pressure * split.z * 0.15 if tier_idx == 1 else 0.0)

func _update_visual_effects() -> void:
	# 感官恐怖幻觉：角落闪现黑影（仅视觉惊吓，不影响真实判据）
	if w_sensory > 0.22 and randf() < w_sensory * 0.04:
		phantom_shadow_rect.visible = true
		phantom_shadow_rect.position = Vector2(randf_range(20, 380), randf_range(20, 180))
	elif randf() < 0.15:
		phantom_shadow_rect.visible = false

# ==================== UI 构建与交互 ====================
func _build_ui() -> void:
	var bg = ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.11)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	
	var top = HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.custom_minimum_size = Vector2(0, 44)
	add_child(top)
	
	status_lbl = Label.new()
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(status_lbl)
	
	fatigue_lbl = Label.new()
	fatigue_lbl.modulate = Color(0.95, 0.85, 0.45)
	top.add_child(fatigue_lbl)
	
	var btn_n8 = Button.new()
	btn_n8.text = "[测试:直达第8夜保底]"
	btn_n8.pressed.connect(func():
		current_night = 8
		energy_current = energy_max # 故意拉满精力验证第8夜保底进入幻觉区间
		log_lbl.text = "【测试激活】已跳转至第8夜且精力全满，观察终局压制如何强制激活干扰与幻觉！"
	)
	top.add_child(btn_n8)
	
	var view_btns = ["[1]监控OS", "[2]传递窗", "[3]物理桌面(绝对真实)"]
	for i in range(3):
		var b = Button.new()
		b.text = view_btns[i]
		b.pressed.connect(func(): _switch_view(i))
		top.add_child(b)
		
	weights_lbl = Label.new()
	weights_lbl.position = Vector2(12, 46)
	weights_lbl.modulate = Color(0.65, 0.8, 0.95)
	add_child(weights_lbl)
	
	view_container = Control.new()
	view_container.position = Vector2(0, 74)
	view_container.size = Vector2(get_viewport_rect().size.x * 3, get_viewport_rect().size.y - 160)
	add_child(view_container)
	
	var vw = get_viewport_rect().size.x
	var vh = get_viewport_rect().size.y - 165
	view_container.add_child(_make_monitor_panel(Rect2(10, 0, vw - 20, vh)))
	view_container.add_child(_make_window_panel(Rect2(vw + 10, 0, vw - 20, vh)))
	view_container.add_child(_make_desk_panel(Rect2(vw * 2 + 10, 0, vw - 20, vh)))
	
	log_lbl = Label.new()
	log_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	log_lbl.custom_minimum_size = Vector2(0, 76)
	log_lbl.text = "【提示】精力随时间自然衰减，查询病历不扣精力。恍惚时屏幕病历可能出现瞬时认知幻觉，点击[二次核验]或切至[3]物理桌面可破除！"
	add_child(log_lbl)

func _make_monitor_panel(rect: Rect2) -> PanelContainer:
	var p = PanelContainer.new(); p.position = rect.position; p.size = rect.size
	var hbox = HBoxContainer.new(); p.add_child(hbox)
	
	var left = VBoxContainer.new(); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hbox.add_child(left)
	cam_title_lbl = Label.new(); left.add_child(cam_title_lbl)
	
	cam_rect = ColorRect.new(); cam_rect.custom_minimum_size = Vector2(0, 240); left.add_child(cam_rect)
	phantom_shadow_rect = ColorRect.new()
	phantom_shadow_rect.color = Color(0.05, 0.05, 0.05, 0.85)
	phantom_shadow_rect.size = Vector2(46, 90)
	phantom_shadow_rect.visible = false
	cam_rect.add_child(phantom_shadow_rect)
	
	cam_desc_lbl = Label.new(); cam_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD; left.add_child(cam_desc_lbl)
	action_box = HBoxContainer.new(); left.add_child(action_box)
	
	var right = VBoxContainer.new(); right.custom_minimum_size = Vector2(400, 0); hbox.add_child(right)
	var his_bar = HBoxContainer.new(); right.add_child(his_bar)
	var his_lbl = Label.new(); his_lbl.text = "【HIS 病历与日志终端】"; his_bar.add_child(his_lbl)
	
	recheck_btn = Button.new()
	recheck_btn.text = "【定睛二次核验(破除认知错觉)】"
	recheck_btn.pressed.connect(func():
		if pending_real_his_text != "":
			his_output.text = "[color=lime]【核验还原】[/color]" + pending_real_his_text
	)
	his_bar.add_child(recheck_btn)
	
	his_output = RichTextLabel.new(); his_output.bbcode_enabled = true; his_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(his_output)
	return p

func _make_window_panel(rect: Rect2) -> PanelContainer:
	var p = PanelContainer.new(); p.position = rect.position; p.size = rect.size
	var v = VBoxContainer.new(); p.add_child(v)
	var l = Label.new(); l.text = "【右视角：物理传递窗】外部补给投喂（热饮/夜宵）与纸质工作牌钢印实体查验区。"; v.add_child(l)
	return p

func _make_desk_panel(rect: Rect2) -> PanelContainer:
	var p = PanelContainer.new(); p.position = rect.position; p.size = rect.size
	var v = VBoxContainer.new(); p.add_child(v)
	var r = RichTextLabel.new(); r.bbcode_enabled = true; r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.text = """[b]【下视角：保安室物理桌面 — 绝对真实锚点（永不受认知幻觉污染）】[/b]
1. 304床张桂兰为合法阿尔茨海默梦游，切勿误报。
2. [color=red]前任红笔批注：B2地下货梯与白名单密钥切勿直接上报院方！选择【加密记录留底】！[/color]
3. 发现双人同时现身或60Hz雪花，立即【锁死防火门】！"""
	v.add_child(r)
	return p

func _switch_view(idx: int) -> void:
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(view_container, "position:x", -idx * size.x, 0.3)

func _spawn_next() -> void:
	var item = demo_pool[spawn_idx].duplicate(true)
	spawn_idx += 1
	current_anomalies.append(item)
	_refresh_anomaly_ui()

func _refresh_anomaly_ui() -> void:
	for c in action_box.get_children(): c.queue_free()
	if current_anomalies.is_empty():
		cam_title_lbl.text = "【CCTV】当前无待处置异常"
		cam_rect.color = Color(0.14, 0.18, 0.16)
		cam_desc_lbl.text = "继续保持巡检，可随时回复外部消息或查看桌面条例。"
		return
		
	var cur = current_anomalies[0]
	cam_title_lbl.text = "【%s】%s" % [cur["cam"], cur["title"]]
	cam_rect.color = cur["color"]
	cam_desc_lbl.text = cur["desc"]
	pending_real_his_text = cur["his_real"]
	
	# 认知判断幻觉过滤：若处于恍惚/濒临极限，屏幕HIS文本有概率先显示虚假错觉！
	if randf() < w_cognitive:
		his_output.text = "[color=orange]" + cur["his_fake"] + "[/color]\n（提示：文字似乎在重影跳动，可点击右上角【定睛二次核验】或切至[3]物理桌面核对）"
	else:
		his_output.text = cur["his_real"]
		
	for act in cur["actions"]:
		var b = Button.new()
		b.text = act["lbl"]
		b.pressed.connect(func(): _resolve_current(act["id"]))
		action_box.add_child(b)

func _resolve_current(act_id: String) -> void:
	var cur = current_anomalies.pop_front()
	if cur["cat"] == "NORMAL":
		if act_id == cur["correct"]:
			log_lbl.text = "[判定正确] 秩序平稳。"
		else:
			panic_level += 30
			log_lbl.text = "[误报警告] 恐慌值 +30！"
	elif cur["cat"] == "EXP":
		if act_id == "DRAFT":
			clue_a += 1
			log_lbl.text = "[暗中留底] 获得地下实验线索 (A=%d)。" % clue_a
		else:
			hospital_alert += 2
			lee_affinity -= 20
			log_lbl.text = "[越级上报] 院方警戒度 +2，院长信任下降！"
	elif cur["cat"] == "MIMIC":
		if act_id == "LOCK":
			clue_b += 1
			wang_affinity += 10
			log_lbl.text = "[成功封锁] 阻断伪人渗透并保住王思雨 (B=%d)。" % clue_b
		else:
			panic_level += 25
			log_lbl.text = "[防线失守] 恐慌值 +25！"
	_refresh_anomaly_ui()

func _trigger_external_recovery_event() -> void:
	is_paused = true
	var d = ConfirmationDialog.new()
	d.title = "【外部精力回复与上限扩充事件】"
	d.dialog_text = "传递窗传来轻敲声：王思雨递来一杯热美式与夜宵，手机同时弹出苏晚的关心消息。\n点击【确定】接下热饮并回复消息（恢复精力 +25，总精力上限 +15，好感度 +8）。"
	d.confirmed.connect(func():
		energy_max += 15.0
		energy_current = clampf(energy_current + 25.0, 0.0, energy_max)
		wang_affinity += 8
		is_paused = false
		log_lbl.text = "【精力回复】喝下热咖啡并回复了报平安消息！当前精力回升，总精力上限扩充至 %.0f！" % energy_max
	)
	d.canceled.connect(func(): is_paused = false)
	add_child(d)
	d.popup_centered()

func _finish_night() -> void:
	is_paused = true
	var p = AcceptDialog.new()
	p.title = "【06:00 交班结算】"
	p.dialog_text = "本夜值班结束！\n实验线索(A)=%d | 伪人线索(B)=%d | 最终精力上限=%.0f | 恐慌=%d | 警戒=%d" % [
		clue_a, clue_b, energy_max, panic_level, hospital_alert
	]
	p.confirmed.connect(func(): get_tree().reload_current_scene())
	add_child(p)
	p.popup_centered()

func _update_hud() -> void:
	var h = int(time_minutes / 60.0)
	var m = int(time_minutes) % 60
	status_lbl.text = " 第%d夜 %02d:%02d | A线索:%d | B线索:%d | 恐慌:%d | 警戒:%d " % [
		current_night, h, m, clue_a, clue_b, panic_level, hospital_alert
	]
	weights_lbl.text = "三元实时权重 -> 系统干扰: %.0f%% | 感官恐怖幻觉: %.0f%% | 认知判断幻觉: %.0f%%" % [
		w_interference * 100.0, w_sensory * 100.0, w_cognitive * 100.0
	]
```
