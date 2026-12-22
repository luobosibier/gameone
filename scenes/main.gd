extends Control
## 阶段 10/12 正式 UI：地图 + 行动面板 + 手牌 + 局势 + 日志 + 开局/结算。
## 所有规则都走 core/session.gd，本文件只做「把 pending 渲染成可点按钮」与「把点击回传」。

const Session := preload("res://core/session.gd")
const Ai := preload("res://core/ai.gd")
const Victory := preload("res://core/victory.gd")
const War := preload("res://core/war/war.gd")
const AreaControl := preload("res://core/area_control.gd")
const Parliament := preload("res://core/parliament/parliament.gd")
const Factions := preload("res://core/factions.gd")
const CardData := preload("res://core/cards/card_data.gd")
const ScholarData := preload("res://core/academy/scholar_data.gd")
const Academy := preload("res://core/academy/academy.gd")
const Variants := preload("res://core/variants.gd")
const CardView := preload("res://scenes/card_view.gd")

const FACTION_NAMES := {
	"royalist": "王党", "constitutionalist": "立宪派", "girondin": "吉伦特派",
	"jacobin": "雅各宾派", "hebertist": "埃贝尔派",
}
const FACTION_ORDER := ["royalist", "constitutionalist", "girondin", "jacobin", "hebertist"]

const FACTION_COLORS := {
	"royalist": Color(0.58, 0.55, 0.50),
	"constitutionalist": Color(0.24, 0.48, 0.92),
	"girondin": Color(0.22, 0.70, 0.36),
	"jacobin": Color(0.86, 0.22, 0.18),
	"hebertist": Color(0.96, 0.64, 0.14),
}
const BG := Color(0.085, 0.092, 0.110)
const PANEL := Color(0.125, 0.135, 0.158)
const GOLD := Color(0.86, 0.72, 0.36)
const TEXT := Color(0.91, 0.92, 0.94)
const DIM := Color(0.62, 0.65, 0.70)

var session = null
var human_factions: Array = []
var ai_factions: Array = []

# —— 阶段 13：人数变体与隐藏信息 ——
var play_mode := "hotseat_hidden"    # single / hotseat_trust / hotseat_hidden
var cfg_players := 5
var human_player := "0"              # 单人模式下玩家执掌的座位 id
var revealed_player := ""            # 遮挡模式：当前已交接的座位
var handoff_active := false
var handoff_player := ""
var _cfg_players := 5
var _cfg_mode := "hotseat_hidden"
var _cfg_seat := "0"

var _board = null
var _top_left: HBoxContainer
var _prompt_label: Label
var _detail_label: Label
var _content_box: VBoxContainer
var _situation_box: VBoxContainer
var _hand_box: VBoxContainer
var _log_label: RichTextLabel
var _tabs: TabContainer
var _vp_value_labels: Dictionary = {}
var _overlay: PanelContainer
var _overlay_center: CenterContainer
var _ai_timer: Timer
var _ai_busy := false
var _selected_area := ""
var _ui_built := false

func _ready() -> void:
	_ensure_ui()
	# 开发/截图用：设置 THERMIDOR_AUTOSTART=派系id 可跳过开局面板直接开局
	var auto := OS.get_environment("THERMIDOR_AUTOSTART")
	if auto != "":
		_start_single(auto)
	elif session == null:
		_show_start_overlay()

## 幂等构建：headless 测试在 _initialize 里直接调用开局时 _ready 可能尚未触发
func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	_setup_font()
	_ai_timer = Timer.new()
	_ai_timer.one_shot = true
	_ai_timer.wait_time = 0.45
	_ai_timer.timeout.connect(_ai_step)
	add_child(_ai_timer)
	_build_ui()

func _setup_font() -> void:
	var font := SystemFont.new()
	font.font_names = ["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Source Han Sans CN"]
	ThemeDB.fallback_font = font

# =====================================================================
# 布局
# =====================================================================
func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# 必须垫到最底层，否则会盖住场景里已有的 BoardView
	move_child(bg, 0)

	# ---- 顶部状态条 ----
	var top_panel := _panel(Color(0.105, 0.115, 0.135))
	top_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_bottom = 46
	add_child(top_panel)
	var top_margin := MarginContainer.new()
	top_margin.add_theme_constant_override("margin_left", 10)
	top_margin.add_theme_constant_override("margin_top", 6)
	top_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_panel.add_child(top_margin)
	_top_left = HBoxContainer.new()
	_top_left.add_theme_constant_override("separation", 18)
	top_margin.add_child(_top_left)

	# ---- 左侧地图 ----
	_board = get_node_or_null("BoardView")
	if _board == null:
		_board = Control.new()
		add_child(_board)
	_board.anchor_left = 0.0
	_board.anchor_right = 0.635
	_board.anchor_top = 0.0
	_board.anchor_bottom = 1.0
	_board.offset_top = 50
	_board.offset_right = -4
	_board.offset_bottom = -6
	if not _board.area_clicked.is_connected(_on_area_clicked):
		_board.area_clicked.connect(_on_area_clicked)

	# ---- 右侧面板 ----
	var right_bg := Panel.new()
	right_bg.anchor_left = 0.635
	right_bg.anchor_right = 1.0
	right_bg.anchor_top = 0.0
	right_bg.anchor_bottom = 1.0
	right_bg.offset_top = 48
	right_bg.offset_left = 2
	right_bg.offset_right = -6
	right_bg.offset_bottom = -6
	var rbs := StyleBoxFlat.new()
	rbs.bg_color = Color(0.115, 0.125, 0.145)
	rbs.set_corner_radius_all(6)
	right_bg.add_theme_stylebox_override("panel", rbs)
	add_child(right_bg)

	var right := VBoxContainer.new()
	right.anchor_left = 0.635
	right.anchor_right = 1.0
	right.anchor_top = 0.0
	right.anchor_bottom = 1.0
	right.offset_top = 52
	right.offset_left = 6
	right.offset_right = -8
	right.offset_bottom = -6
	right.add_theme_constant_override("separation", 6)
	add_child(right)

	# 当前行动提示
	var head := _panel(PANEL)
	head.custom_minimum_size = Vector2(0, 104)
	right.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 3)
	head.add_child(hv)
	_prompt_label = _label("", 16, TEXT)
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(_prompt_label)
	_detail_label = _label("", 13, DIM)
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(_detail_label)

	# 常驻 VP 条：无需切换到「局势」页也能看到五派当前声望。
	var vp_panel := _panel(PANEL)
	vp_panel.custom_minimum_size = Vector2(0, 54)
	right.add_child(vp_panel)
	var vp_row := HBoxContainer.new()
	vp_row.add_theme_constant_override("separation", 4)
	vp_panel.add_child(vp_row)
	var vp_title := _label("实时 VP", 12, GOLD)
	vp_title.custom_minimum_size = Vector2(48, 0)
	vp_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vp_row.add_child(vp_title)
	var vp_divider := VSeparator.new()
	vp_row.add_child(vp_divider)
	for faction in FACTION_ORDER:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		var faction_name := _label(str(FACTION_NAMES[faction]), 11, FACTION_COLORS[faction].lightened(0.35))
		faction_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(faction_name)
		var value := _label("—", 18, TEXT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.tooltip_text = "%s 当前累计 VP" % str(FACTION_NAMES[faction])
		cell.add_child(value)
		vp_row.add_child(cell)
		_vp_value_labels[faction] = value

	# 选项卡
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_tabs)

	# 行动页
	var action_scroll := ScrollContainer.new()
	action_scroll.name = "行动"
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(action_scroll)
	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 4)
	action_scroll.add_child(_content_box)

	# 局势页
	var sit_scroll := ScrollContainer.new()
	sit_scroll.name = "局势"
	sit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(sit_scroll)
	_situation_box = VBoxContainer.new()
	_situation_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_situation_box.add_theme_constant_override("separation", 4)
	sit_scroll.add_child(_situation_box)

	# 手牌页
	var hand_scroll := ScrollContainer.new()
	hand_scroll.name = "手牌"
	hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(hand_scroll)
	_hand_box = VBoxContainer.new()
	_hand_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_box.add_theme_constant_override("separation", 4)
	hand_scroll.add_child(_hand_box)

	# 日志页
	var log_scroll := ScrollContainer.new()
	log_scroll.name = "日志"
	_tabs.add_child(log_scroll)
	_log_label = RichTextLabel.new()
	_log_label.bbcode_enabled = true
	_log_label.fit_content = true
	_log_label.scroll_following = true
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.add_theme_font_size_override("normal_font_size", 13)
	log_scroll.add_child(_log_label)

	# 规则页
	var rules_scroll := ScrollContainer.new()
	rules_scroll.name = "规则"
	_tabs.add_child(rules_scroll)
	var rules := RichTextLabel.new()
	rules.bbcode_enabled = true
	rules.fit_content = true
	rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules.add_theme_font_size_override("normal_font_size", 13)
	rules.text = _rules_text()
	rules_scroll.add_child(rules)

func _rules_text() -> String:
	return """[b]《热月前夜 v3.0》核心流程[/b]
1. [b]A 时事[/b]：翻开 2 张时事卡立即结算。
2. [b]B 发牌与渐进混洗[/b]：五派【本命卡】回手（第 4 回合全面翻面进化）；第 3/5 回合混入中/晚期新牌；时代手牌补至 4 张（当权派 5 张）。
3. [b]C 行动[/b]：轮流打牌——【本命卡】可放独门大招或当 2 AP；【时代牌】可作行动点（他派牌自动触发对方事件）、作事件（★唯一名场面触发后移出本局）、或作[b]密谋（每回合限 1 次：拿 2 AP，或免费研究 1 次 + 1 AP）[/b]。
4. [b]D 议会[/b]：控制直通议会票（外省 2–3 票 + 巴黎区 1 票 + 立宪被动 2 票）→ 第 6 回合若恐怖轨 ≥3 触发[b]【热月政变表决】[/b] → 两场选人辩论 → 当权派法令[b]抽 2 选 1[/b]表决。
5. [b]E 战争[/b]：第 3 回合（1792）起开战；原版 10/12/14 三波决战；[b]有效国力 = 基础 2 + 共和实控外省 − 王党叛乱省×2 + 修正[/b]；推进轨=2 时王党可发动【复辟政变】。
6. [b]F 回合末[/b]：至多留 1 张隔夜牌蓄谋；第 2/4/6 回合记分（达 34 VP 且领先 ≥6 即【声望压倒】获胜）。

[b]极简五动作（3 地图 + 2 科学院）[/b]
· 铺设影响（1–2 AP 自动算费） · 宣传攻势（1 AP 掷骰转化 / 2 AP 稳拆） · 煽动暴动（3 AP 掀桌）
· 资助研究（1 AP，掷 ≤1 查遇难表） · 延揽学者（2 AP，双学者槽）

[b]五派非对称获胜路线[/b]
· [b]王党[/b]：王室否决/旺代叛乱牵制国力；法令否决、法军战败、稳守西部均赚反革命 VP，或冲【波旁复辟】。
· [b]立宪[/b]：宪政护盾保巴黎 + 平原派造王卖票；辩论获胜、和平立法赚宪政 VP，热月表决票效翻倍。
· [b]吉伦特[/b]：主战十字军冲【祖国救星】，或控 ≥3 外省并开【联邦自治】断中央国力赚联邦 VP。
· [b]雅各宾[/b]：俱乐部网络 + 特派员强征军工赚救国 VP，但须控恐怖轨防热月反噬。
· [b]埃贝尔[/b]：死锁巴黎四区吃多数分，趁民生危机与【武装围困】绑架议会赚街头公社 VP。"""

func _panel(color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	return p

## 主行动按钮（金框高亮），用于「开始对局 / 我准备好了 / 再来一局」
func _primary_button(text: String, height := 42) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.210, 0.175, 0.090)
	sb.border_color = GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", sb)
	var hv := sb.duplicate()
	hv.bg_color = Color(0.290, 0.240, 0.115)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_color_override("font_color", Color(0.97, 0.89, 0.64))
	b.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.75))
	b.add_theme_font_size_override("font_size", 17)
	return b

func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l

# =====================================================================
# 浮层（开局 / 交接 / 结算）
# =====================================================================
## 统一浮层：屏幕居中 + 深色面板，返回内部 VBox 供填充
func _open_overlay(min_size: Vector2, border_color: Color, border_w: int) -> VBoxContainer:
	_overlay_center = CenterContainer.new()
	_overlay_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay_center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.14)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(border_w)
	sb.border_color = border_color
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = min_size
	_overlay_center.add_child(panel)
	_overlay = panel
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	return v

func _show_start_overlay() -> void:
	_ensure_ui()
	_close_overlay()
	handoff_active = false
	var v: VBoxContainer = _open_overlay(Vector2(620, 400), Color(0.30, 0.32, 0.36), 1)

	var title := _label("热月前夜", 34, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := _label("法国大革命 1789–1794 · 轻量化非对称卡牌驱动桌游 v3.0", 14, DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(HSeparator.new())

	# —— 人数 ——
	v.add_child(_label("玩家人数", 15, TEXT))
	var cnt_box := HBoxContainer.new()
	cnt_box.add_theme_constant_override("separation", 6)
	v.add_child(cnt_box)
	for n in [2, 3, 4, 5]:
		var b := Button.new()
		b.text = ("● %d 人" if n == _cfg_players else "%d 人") % n
		b.custom_minimum_size = Vector2(104, 38)
		b.pressed.connect(_on_cfg_players.bind(n))
		cnt_box.add_child(b)

	var assigns: Dictionary = Variants.assignments(_cfg_players)
	var comp := _label("座次：" + _assignments_text(assigns), 11, GOLD)
	comp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(comp)
	if _cfg_players == 2:
		var px := _label("2 人局：埃贝尔派由「巴黎多数」持有者代打。", 12, DIM)
		px.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(px)

	v.add_child(HSeparator.new())

	# —— 模式 ——
	v.add_child(_label("对局模式", 15, TEXT))
	var mode_box := HBoxContainer.new()
	mode_box.add_theme_constant_override("separation", 6)
	v.add_child(mode_box)
	for m in [["single", "单人（你 + AI）"], ["hotseat_trust", "热座 · 信任"], ["hotseat_hidden", "热座 · 遮挡交接"]]:
		var b2 := Button.new()
		b2.text = ("● " if _cfg_mode == str(m[0]) else "") + str(m[1])
		b2.custom_minimum_size = Vector2(190, 38)
		b2.pressed.connect(_on_cfg_mode.bind(str(m[0])))
		mode_box.add_child(b2)

	# —— 单人：选座位 ——
	if _cfg_mode == "single":
		var seats: Array = assigns.keys()
		seats.sort_custom(func(a, b): return int(a) < int(b))
		var has_seat := false
		for pid in seats:
			if str(pid) == _cfg_seat:
				has_seat = true
		if not has_seat:
			_cfg_seat = str(seats[0])
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 6)
		srow.add_child(_label("你执掌：", 14, TEXT))
		for pid in seats:
			var b3 := Button.new()
			var label := "玩家%s" % str(int(pid) + 1)
			b3.text = ("● " + label) if _cfg_seat == str(pid) else label
			b3.custom_minimum_size = Vector2(92, 36)
			b3.pressed.connect(_on_cfg_seat.bind(str(pid)))
			srow.add_child(b3)
		v.add_child(srow)

	v.add_child(HSeparator.new())
	var start_btn := _primary_button("开始对局")
	start_btn.pressed.connect(_on_start_pressed)
	v.add_child(start_btn)

	var tip := _label("提示：地图可点击，点地区可筛选该地能做的动作。遮挡模式下换人前会先盖住手牌。", 12, DIM)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tip)

func _assignments_text(assigns: Dictionary) -> String:
	var ids: Array = assigns.keys()
	ids.sort_custom(func(a, b): return int(a) < int(b))
	var parts := []
	for pid in ids:
		var names := []
		for f in assigns[pid]:
			names.append(str(FACTION_NAMES.get(str(f), str(f))))
		parts.append("玩家%s：%s" % [str(int(pid) + 1), "、".join(names)])
	return " ｜ ".join(parts)

func _on_cfg_players(n: int) -> void:
	_cfg_players = n
	_cfg_seat = "0"
	_show_start_overlay()

func _on_cfg_mode(m: String) -> void:
	_cfg_mode = m
	_show_start_overlay()

func _on_cfg_seat(pid: String) -> void:
	_cfg_seat = pid
	_show_start_overlay()

func _on_start_pressed() -> void:
	_start_config(_cfg_mode, _cfg_players, _cfg_seat)

# —— 兼容旧入口（测试 / 截图脚本）——
func _start_single(faction: String) -> void:
	var idx := ["royalist", "constitutionalist", "girondin", "jacobin", "hebertist"].find(faction)
	_start_config("single", 5, str(maxi(0, idx)))

func _start_hotseat() -> void:
	_start_config("hotseat_trust", 5, "0")

func _start_config(mode: String, players: int, seat: String) -> void:
	play_mode = mode
	cfg_players = players
	human_player = seat
	_start_game()

func _start_game() -> void:
	_ensure_ui()
	_close_overlay()
	handoff_active = false
	revealed_player = ""
	handoff_player = ""
	session = Session.new()
	var seed_value := int(Time.get_unix_time_from_system()) % 1000000
	session.setup(seed_value, cfg_players)
	_setup_ai_factions()
	session.ai_factions = ai_factions
	_selected_area = ""
	_board.setup(session.state)
	_refresh()

func _setup_ai_factions() -> void:
	ai_factions = []
	human_factions = []
	if session == null:
		return
	if play_mode == "single":
		human_factions = Variants.factions_for_player(session.state, human_player)
		for f in session.state.FACTION_IDS:
			if f in human_factions:
				continue
			if session.player_count == 2 and f == "hebertist":
				continue    # 2 人局埃贝尔是动态代打，交给 _is_ai_faction 判
			ai_factions.append(f)
	else:
		human_factions = session.state.FACTION_IDS.duplicate()

## 该派系这一手是否由 AI 决定（含 2 人局代打）
func _is_ai_faction(faction: String) -> bool:
	if faction == "":
		return false
	if play_mode != "single":
		return false
	if faction in ai_factions:
		return true
	if session != null and session.player_count == 2 and faction == "hebertist":
		var owner := Variants.effective_owner_player(session.state, faction)
		return owner == "" or owner != human_player
	return false

## 交接遮挡浮层
func _show_handoff_overlay(pid: String) -> void:
	_close_overlay()
	handoff_active = true
	handoff_player = pid
	var v: VBoxContainer = _open_overlay(Vector2(470, 215), GOLD, 2)
	var title := _label("请把设备交给 玩家 %s" % str(int(pid) + 1), 22, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var facs: Array = Variants.factions_for_player(session.state, pid)
	var names := []
	for f in facs:
		names.append(str(FACTION_NAMES.get(str(f), str(f))))
	var sub := _label("你执掌：" + "、".join(names), 14, TEXT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	if session.player_count == 2:
		var px := _label("（若你此刻持有巴黎多数，埃贝尔派也由你代打）", 12, DIM)
		px.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(px)
	v.add_child(HSeparator.new())
	var tip := _label("点下面按钮之后，才会显示该玩家的手牌与可选项。", 13, DIM)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tip)
	var b := _primary_button("我准备好了")
	b.pressed.connect(_on_handoff_ready.bind(pid))
	v.add_child(b)

func _on_handoff_ready(pid: String) -> void:
	handoff_active = false
	revealed_player = pid
	handoff_player = ""
	_close_overlay()
	_refresh()

## 遮挡模式下是否需要先交接；返回 true 表示本次刷新暂停在交接界面
func _maybe_handoff() -> bool:
	if play_mode != "hotseat_hidden":
		return false
	if session == null or session.pending.is_empty() or session.is_over():
		return false
	var fac := str(session.pending.get("faction", ""))
	var owner := Variants.effective_owner_player(session.state, fac)
	if owner == "" or owner == revealed_player:
		return false
	_show_handoff_overlay(owner)
	return true

func _toggle_hidden() -> void:
	if play_mode == "hotseat_hidden":
		play_mode = "hotseat_trust"
	else:
		play_mode = "hotseat_hidden"
		revealed_player = ""
	_refresh()

func _close_overlay() -> void:
	if _overlay_center != null and is_instance_valid(_overlay_center):
		_overlay_center.queue_free()
	_overlay_center = null
	_overlay = null

func _show_endgame() -> void:
	_close_overlay()
	handoff_active = false
	var v: VBoxContainer = _open_overlay(Vector2(460, 340), GOLD, 2)

	var info: Dictionary = session.victory_info
	var w := str(info.get("winner", ""))
	var t := _label("对局结束", 27, GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var wl := _label("胜者：%s" % str(session.state.FACTION_NAMES.get(w, w or "无人")), 18, FACTION_COLORS.get(w, TEXT))
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(wl)
	var reason_map := {
		"patriot": "三波全胜 · 祖国救星",
		"savior_of_fatherland": "三波全胜 · 祖国救星",
		"royalist": "波旁王朝复辟",
		"bourbon_restoration": "波旁王朝复辟",
		"prestige_landslide": "声望达标 · 压倒性胜利",
	}
	var r := str(info.get("reason", ""))
	var rl := _label(reason_map.get(r, r if r != "" else "终局声望最高"), 12, DIM)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(rl)

	v.add_child(HSeparator.new())
	var scores: Dictionary = info.get("scores", Victory.final_scores(session.state))
	for f in session.state.FACTION_IDS:
		var row := HBoxContainer.new()
		var nm := _label(str(session.state.FACTION_NAMES.get(f, f)), 13, FACTION_COLORS[f].lightened(0.35))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		row.add_child(_label("VP %d" % int(scores.get(f, 0)), 13, TEXT))
		v.add_child(row)

	v.add_child(HSeparator.new())
	var again := _primary_button("再来一局", 38)
	again.pressed.connect(_show_start_overlay)
	v.add_child(again)

# =====================================================================
# 刷新
# =====================================================================
func _refresh() -> void:
	if session == null:
		return
	_refresh_top()
	_refresh_vp()
	_refresh_situation()
	_refresh_hand()
	_refresh_log()
	# 遮挡模式：先把画面停在交接界面，再决定渲染谁的选项
	var need_handoff := _maybe_handoff()
	_render_pending()
	_board.queue_redraw()
	if session.is_over():
		_show_endgame()
		return
	if need_handoff:
		return
	_maybe_schedule_ai()

func _refresh_top() -> void:
	for c in _top_left.get_children():
		c.queue_free()
	var st = session.state
	_top_left.add_child(_label("回合 %d/6" % st.round, 13, TEXT))
	_top_left.add_child(_label("当权：%s" % str(st.FACTION_NAMES.get(st.ruling, "-")), 13, FACTION_COLORS.get(st.ruling, TEXT).lightened(0.4)))
	_top_left.add_child(_label("国防：%s" % str(st.FACTION_NAMES.get(st.defense_leader, "-")), 13, DIM))
	_top_left.add_child(_label("干涉 %d/8" % st.interference, 12, DIM))
	_top_left.add_child(_label("推进 %d/3" % st.enemy_advance, 12, DIM))
	var ter_col := Color(0.95, 0.35, 0.32) if st.terror >= 3 else DIM
	_top_left.add_child(_label("恐怖 %d/5" % st.terror, 12, ter_col))
	_top_left.add_child(_label("国力 %d" % War.national_strength(st), 12, GOLD))
	var pm := AreaControl.paris_majority_holder(st)
	_top_left.add_child(_label("巴黎多数：%s" % str(st.FACTION_NAMES.get(pm, "无")), 12, FACTION_COLORS.get(pm, DIM).lightened(0.3)))
	if st.paris_shield != "":
		_top_left.add_child(_label("🛡护盾:%s" % _area_name(st.paris_shield), 11, FACTION_COLORS["constitutionalist"].lightened(0.4)))
	if st.federalist_autonomy:
		_top_left.add_child(_label("🏛联邦自治", 11, FACTION_COLORS["girondin"].lightened(0.4)))
	if st.war.get("at_war", false):
		_top_left.add_child(_label("⚔ 战争中 · 第 %d 波" % (int(st.war.get("fought", 0)) + 1), 12, Color(0.95, 0.45, 0.35)))
	if play_mode != "single":
		var tg := Button.new()
		tg.text = "遮挡：开" if play_mode == "hotseat_hidden" else "遮挡：关"
		tg.tooltip_text = "热座时是否隐藏非当前玩家手牌（切换后会重新要求交接）"
		tg.pressed.connect(_toggle_hidden)
		_top_left.add_child(tg)
	if play_mode == "single":
		var me := HBoxContainer.new()
		me.add_theme_constant_override("separation", 4)
		me.add_child(_label("你执掌：", 13, DIM))
		for f in human_factions:
			me.add_child(_label(str(FACTION_NAMES.get(str(f), str(f))), 11, FACTION_COLORS.get(str(f), TEXT).lightened(0.35)))
		_top_left.add_child(me)

func _refresh_vp() -> void:
	if _vp_value_labels.is_empty():
		return
	for faction in FACTION_ORDER:
		var value_label: Label = _vp_value_labels.get(faction)
		if value_label == null:
			continue
		value_label.text = str(session.state.get_vp(faction))

func _refresh_situation() -> void:
	for c in _situation_box.get_children():
		c.queue_free()
	var st = session.state

	_situation_box.add_child(_label("派系局势", 16, GOLD))
	var grid := GridContainer.new()
	grid.columns = 5
	_situation_box.add_child(grid)
	for h in ["派系", "民心", "VP", "卡牌", "议会票"]:
		grid.add_child(_label(h, 11, DIM))
	var seats: Dictionary = Parliament.allocate_seats(st)
	for f in st.FACTION_IDS:
		var nl := _label(str(st.FACTION_NAMES.get(f, f)), 11, FACTION_COLORS[f].lightened(0.35))
		grid.add_child(nl)
		grid.add_child(_label(str(st.get_popularity(f)), 11, TEXT))
		grid.add_child(_label(str(st.get_vp(f)), 11, TEXT))
		var hcnt := (st.hands.get(f, []) as Array).size()
		var home_mark := "👑+" if bool(st.home_ready.get(f, false)) else ""
		grid.add_child(_label("%s%d" % [home_mark, hcnt], 11, TEXT))
		grid.add_child(_label(str(int(seats.get(f, 0))), 11, TEXT))

	_situation_box.add_child(HSeparator.new())
	_situation_box.add_child(_label("议会席位分布", 16, GOLD))
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 18)
	_situation_box.add_child(bar)
	for f in st.FACTION_IDS:
		var n: int = int(seats.get(f, 0))
		if n <= 0:
			continue
		var seg := ColorRect.new()
		seg.color = FACTION_COLORS[f]
		seg.custom_minimum_size = Vector2(maxf(6.0, 10.0 * n), 18)
		seg.tooltip_text = "%s %d 席" % [str(st.FACTION_NAMES.get(f, f)), n]
		bar.add_child(seg)

	_situation_box.add_child(HSeparator.new())
	_situation_box.add_child(_label("人物算子", 16, GOLD))
	for f in st.FACTION_IDS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var nl := _label(str(st.FACTION_NAMES.get(f, f)), 11, FACTION_COLORS[f].lightened(0.35))
		nl.custom_minimum_size = Vector2(64, 0)
		row.add_child(nl)
		for pid in st.FACTION_PERSONS.get(f, []):
			var info: Dictionary = Factions.token_info(f, str(pid))
			var status := ""
			if not Factions.token_in_play(st, f, str(pid)):
				status = "（离场）"
			elif Factions.token_flipped(st, f, str(pid)):
				status = "（已用）"
			var t := _label("%s·辩%d%s" % [str(info.get("name", pid)), int(info.get("eloquence", 0)), status], 10, TEXT if status == "" else DIM)
			row.add_child(t)
		_situation_box.add_child(row)

	_situation_box.add_child(HSeparator.new())
	_situation_box.add_child(_label("科学院（双学者槽）", 16, GOLD))
	for f in st.FACTION_IDS:
		var slist: Array = Academy.scholars_of(st, f)
		if slist.is_empty():
			continue
		var items: Array = []
		for sid_raw in slist:
			var sid := str(sid_raw)
			var track: int = ScholarData.track_length(sid)
			var prog: int = int(st.scholar_research.get(sid, 0))
			var tag := ""
			if bool(st.scholar_completed.get(sid, false)):
				tag = " ✅"
			elif sid in st.scholar_exile:
				tag = " (流亡)"
			items.append("%s %d/%d%s" % [ScholarData.name_of(sid), prog, track, tag])
		_situation_box.add_child(_label("%s：%s" % [str(st.FACTION_NAMES.get(f, f)), " ｜ ".join(items)], 10, TEXT))
	if not st.scholar_display.is_empty():
		var names := []
		for sid in st.scholar_display:
			names.append(ScholarData.name_of(str(sid)))
		_situation_box.add_child(_label("待延揽（2 AP）：" + "、".join(names), 10, DIM))

	if not st.active_decrees.is_empty():
		_situation_box.add_child(HSeparator.new())
		_situation_box.add_child(_label("生效法令", 16, GOLD))
		var all: Dictionary = CardData.all_cards()
		for cid in st.active_decrees:
			_situation_box.add_child(_label("· " + str(all.get(str(cid), {}).get("name", cid)), 10, TEXT))

func _refresh_hand() -> void:
	if _hand_box == null or session == null:
		return
	for c in _hand_box.get_children():
		c.queue_free()
	var faction := str(session.pending.get("faction", ""))
	if faction == "":
		faction = str(session.state.ruling)
	if faction == "":
		return
	var who := str(session.state.FACTION_NAMES.get(faction, faction))
	var cards_all: Array = session.hand_cards(faction)
	var count: int = cards_all.size()
	var hidden := false
	var hidden_reason := ""
	if play_mode == "single":
		if _is_ai_faction(faction):
			hidden = true
			hidden_reason = "AI"
	elif play_mode == "hotseat_hidden":
		var owner := Variants.effective_owner_player(session.state, faction)
		if owner != revealed_player:
			hidden = true
			hidden_reason = "其他玩家"
	if hidden:
		_hand_box.add_child(_label("%s（%s）：手牌 %d 张，内容不可见" % [who, hidden_reason, count], 12, DIM))
		return
	var cards: Array = cards_all
	if cards.is_empty():
		_hand_box.add_child(_label("%s：手牌已空" % who, 12, DIM))
		return
	_hand_box.add_child(_label("%s：手牌 %d 张（点击可在选牌时直接打出）" % [who, count], 11, DIM))
	var idx := 0
	for card in cards:
		var cv := CardView.new()
		var owner_f := str(card.get("faction", ""))
		var fname := str(session.state.FACTION_NAMES.get(owner_f, "中立"))
		cv.setup(card, idx, FACTION_COLORS.get(owner_f, Color(0.5, 0.5, 0.55)), fname)
		cv.card_pressed.connect(_on_card_pressed)
		_hand_box.add_child(cv)
		idx += 1

func _refresh_log() -> void:
	var lines: Array = session.log_lines
	var start := maxi(0, lines.size() - 160)
	var s := ""
	for i in range(start, lines.size()):
		var l: Dictionary = lines[i]
		var f := str(l.get("faction", ""))
		var col := "#8e9299"
		if f != "":
			col = FACTION_COLORS[f].lightened(0.35).to_html(false)
		s += "[color=#63676e]R%d[/color] [color=#%s]%s[/color]\n" % [int(l.get("round", 0)), col, str(l.get("text", ""))]
	_log_label.text = s

func _render_pending() -> void:
	for c in _content_box.get_children():
		c.queue_free()
	if session.pending.is_empty():
		_prompt_label.text = "对局已结束" if session.is_over() else "等待中…"
		_detail_label.text = ""
		_board.set_highlight([])
		return

	var p: Dictionary = session.pending
	var kind := str(p.get("kind", ""))
	var faction := str(p.get("faction", ""))
	var who := str(session.state.FACTION_NAMES.get(faction, faction))
	if handoff_active:
		_prompt_label.text = "等待交接：请把设备交给 玩家 %s" % str(int(handoff_player) + 1)
		_prompt_label.add_theme_color_override("font_color", GOLD)
		_detail_label.text = "确认交接后才会显示该玩家的手牌与可选项"
		_board.set_highlight([])
		_content_box.add_child(_label("（交接界面打开中）", 14, DIM))
		return
	var is_ai := _is_ai_faction(faction)
	var ptxt := str(p.get("prompt", ""))
	var who_prefix := who + "："
	if ptxt.begins_with(who_prefix):
		ptxt = ptxt.substr(who_prefix.length())
	_prompt_label.text = "%s%s%s" % [who, "（AI）" if is_ai else "", (" · " + ptxt) if ptxt != "" else ""]
	_prompt_label.add_theme_color_override("font_color", FACTION_COLORS.get(faction, TEXT).lightened(0.45))
	_detail_label.text = str(p.get("detail", ""))

	# 高亮可点击地区（行动、事件/能力选点、辩论选区均高亮地图）
	var hl: Array = []
	if kind == "action" or kind == "choose_target" or kind == "debate":
		for o in p.get("options", []):
			var a := str(o.get("area", ""))
			if a != "" and not (a in hl):
				hl.append(a)
	_board.set_highlight(hl)

	if is_ai:
		# AI 回合：展示它在做什么，避免右侧空成一片
		var tip := _label("● AI 行动中…", 15, GOLD)
		_content_box.add_child(tip)
		_content_box.add_child(HSeparator.new())
		var shown := 0
		var lines: Array = session.log_lines
		var start := maxi(0, lines.size() - 9)
		for i in range(start, lines.size()):
			var l: Dictionary = lines[i]
			var lf := str(l.get("faction", ""))
			var col: Color = FACTION_COLORS.get(lf, DIM).lightened(0.4) if lf != "" else DIM
			var lab := _label(str(l.get("text", "")), 10, col)
			lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_content_box.add_child(lab)
			shown += 1
		if shown == 0:
			_content_box.add_child(_label("（暂无动作记录）", 12, DIM))
		return

	if kind == "pick_card":
		_render_hand_as_cards(p)
		return

	_render_options(p)

func _render_hand_as_cards(p: Dictionary) -> void:
	var faction := str(p.get("faction", ""))
	var cards: Array = session.hand_cards(faction)
	var idx := 0
	for card in cards:
		var cv := CardView.new()
		var fname := str(session.state.FACTION_NAMES.get(str(card.get("faction", "")), "中立"))
		cv.setup(card, idx, FACTION_COLORS.get(str(card.get("faction", "")), Color(0.5, 0.5, 0.55)), fname)
		cv.card_pressed.connect(_on_card_pressed)
		_content_box.add_child(cv)
		idx += 1
	# PASS 按钮
	var pass_btn := Button.new()
	pass_btn.text = "结束出牌（PASS）"
	pass_btn.custom_minimum_size = Vector2(0, 40)
	pass_btn.pressed.connect(_on_pass_pressed)
	_content_box.add_child(pass_btn)

func _render_options(p: Dictionary) -> void:
	var opts: Array = p.get("options", [])
	var filtered: Array = []
	for i in range(opts.size()):
		var o: Dictionary = opts[i]
		var area := str(o.get("area", ""))
		if _selected_area != "" and area != "" and area != _selected_area:
			continue
		filtered.append({"idx": i, "opt": o})
	if _selected_area != "":
		var bar := HBoxContainer.new()
		var info := _label("已筛选地区：%s" % _area_name(_selected_area), 11, GOLD)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_child(info)
		var clear := Button.new()
		clear.text = "清除筛选"
		clear.pressed.connect(_clear_filter)
		bar.add_child(clear)
		_content_box.add_child(bar)
	else:
		_content_box.add_child(_label("提示：点击地图上的地区，可只看该地区能做的动作", 12, DIM))

	if filtered.is_empty():
		_content_box.add_child(_label("该地区没有可执行的动作（点击地图其他地区或清除筛选）", 13, DIM))
		return

	for item in filtered:
		var o: Dictionary = item["opt"]
		var b := Button.new()
		b.text = str(o.get("label", "?"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_size_override("font_size", 14)
		b.set_meta("opt_index", int(item["idx"]))
		b.pressed.connect(_on_option_pressed.bind(int(item["idx"])))
		_content_box.add_child(b)

func _area_name(area_id: String) -> String:
	var st = session.state
	if st.REGIONS.has(area_id):
		return str(st.REGIONS[area_id]["name"])
	if st.DISTRICTS.has(area_id):
		return str(st.DISTRICTS[area_id]["name"])
	return area_id

# =====================================================================
# 交互
# =====================================================================
func _on_card_pressed(card_index: int) -> void:
	if handoff_active or session == null or session.pending.is_empty():
		return
	if str(session.pending.get("kind", "")) != "pick_card":
		return
	var faction := str(session.pending.get("faction", ""))
	if faction in ai_factions:
		return
	var cards: Array = session.hand_cards(faction)
	if card_index < 0 or card_index >= cards.size():
		return
	var cid := str(cards[card_index].get("id", ""))
	var opts: Array = session.pending.get("options", [])
	for i in range(opts.size()):
		if str(opts[i].get("card", "")) == cid:
			_selected_area = ""
			session.choose(i)
			_refresh()
			return

func _on_pass_pressed() -> void:
	if handoff_active or session == null or session.pending.is_empty():
		return
	var opts: Array = session.pending.get("options", [])
	for i in range(opts.size()):
		if str(opts[i].get("type", "")) == "pass":
			session.choose(i)
			_refresh()
			return

func _on_option_pressed(opt_index: int) -> void:
	if handoff_active or session == null or session.pending.is_empty():
		return
	var faction := str(session.pending.get("faction", ""))
	if _is_ai_faction(faction):
		return
	_selected_area = ""
	session.choose(opt_index)
	_refresh()

func _on_area_clicked(area_id: String) -> void:
	if handoff_active or session == null or session.pending.is_empty():
		return
	var kind := str(session.pending.get("kind", ""))
	var faction := str(session.pending.get("faction", ""))
	if _is_ai_faction(faction):
		return
	if kind == "choose_target":
		# 选点状态下：点击地图候选区直接一键选中该地区目标！
		var opts: Array = session.pending.get("options", [])
		var matches: Array = []
		for i in range(opts.size()):
			if str(opts[i].get("area", "")) == area_id:
				matches.append(i)
		if matches.size() == 1:
			_selected_area = ""
			session.choose(int(matches[0]))
			_refresh()
			return
	if kind != "action" and kind != "debate" and kind != "choose_target":
		return
	if _selected_area == area_id:
		_selected_area = ""
	else:
		_selected_area = area_id
	_render_pending()

func _clear_filter() -> void:
	_selected_area = ""
	_render_pending()

# =====================================================================
# AI
# =====================================================================
func _maybe_schedule_ai() -> void:
	if session == null or session.pending.is_empty() or session.is_over():
		return
	if _ai_timer == null or not is_inside_tree() or not _ai_timer.is_inside_tree():
		return    # headless 测试里由测试脚本手动驱动，不需要计时器
	var faction := str(session.pending.get("faction", ""))
	if _is_ai_faction(faction) and not _ai_busy:
		_ai_busy = true
		_ai_timer.start()

func _ai_step() -> void:
	_ai_busy = false
	if session == null or session.is_over() or session.pending.is_empty():
		return
	var faction := str(session.pending.get("faction", ""))
	if not _is_ai_faction(faction):
		return
	var idx := Ai.choose(session)
	session.choose(idx)
	_refresh()
