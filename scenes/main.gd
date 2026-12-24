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
const PANEL := Color("#13212bf7")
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
const Home := preload("res://scenes/home.gd")
const EMPTY := 10
const ADD_PLAYER := 11
const ADD_AI := 12
var _home: Control
var _cfg_mode := "single"
var _slots := {}
var _selectors := {}
var _start_button: Button
var _net := preload("res://net/client.gd").new()
var _address: LineEdit
var _nickname: LineEdit
var _join_button: Button
var _online_status: Label
var _roster: Label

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
var _pop_value_labels: Dictionary = {}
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
const Settings := preload("res://scenes/settings.gd")
const Encyclopedia := preload("res://scenes/encyclopedia.gd")
var _settings := Settings.new()
var _encyclopedia := Encyclopedia.new()
var _chronicle := preload("res://scenes/chronicle_popup.gd").new()
var show_chronicle := DisplayServer.get_name() != "headless"
var _hud := Control.new()
var _drawer: PanelContainer
var _drawer_title: Label
var _menu_buttons: Array[Button] = []
var _action_hint: Button
var _privacy_button: Button
const MENUS := ["行动", "局势", "手牌", "日志", "规则"]

func _menu(index: int) -> void:
	if index == 0 and _chronicle.visible:
		return
	_drawer.visible = index >= 0
	_board.drawer_width = -_drawer.offset_left if _drawer.visible else 0.0
	if index >= 0:
		_tabs.current_tab = index
		_drawer_title.text = MENUS[index]
	for i in range(_menu_buttons.size()):
		_menu_buttons[i].set_pressed_no_signal(i == index)

func _toggle_menu(index: int) -> void:
	_menu(-1 if _drawer.visible and _tabs.current_tab == index else index)

func _build_ui() -> void:
	_board = get_node("BoardView")
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.area_clicked.connect(_on_area_clicked)
	add_child(_net)
	_net.synced.connect(_online_sync)
	_net.failed.connect(_connection_failed)
	_net.reconnecting.connect(_reconnecting)
	add_child(_settings)
	_settings.home_requested.connect(_show_start_overlay)
	add_child(_encyclopedia)
	add_child(_chronicle)
	_chronicle.confirmed.connect(_next_chronicle)
	_chronicle.order_chosen.connect(_on_option_pressed)
	_chronicle.encyclopedia_requested.connect(_open_encyclopedia)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	var top := _panel(PANEL)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 66
	_hud.add_child(top)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	top.add_child(line)
	_top_left = HBoxContainer.new()
	_top_left.add_theme_constant_override("separation", 14)
	_top_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_top_left)
	line.add_child(VSeparator.new())
	var stat_head := Button.new()
	stat_head.text = "VP · ♥民心"
	stat_head.flat = true
	stat_head.tooltip_text = "点击查看【民心】与【声望 VP】百科说明\n民心用于：辩论落后自动重掷、非王党资敌代价、立宪阶段计分与第 6 回合 1:1 折算 VP"
	stat_head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	stat_head.add_theme_font_size_override("font_size", 13)
	stat_head.add_theme_color_override("font_color", GOLD)
	stat_head.pressed.connect(_open_encyclopedia.bind("concept_popularity"))
	line.add_child(stat_head)
	for faction in FACTION_ORDER:
		var cell := VBoxContainer.new()
		cell.custom_minimum_size.x = 84
		cell.add_theme_constant_override("separation", 0)
		var faction_name := _label(FACTION_NAMES[faction], 13, FACTION_COLORS[faction].lightened(0.28))
		faction_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(faction_name)
		var vals := HBoxContainer.new()
		vals.alignment = BoxContainer.ALIGNMENT_CENTER
		vals.add_theme_constant_override("separation", 5)
		var value := _label("—", 16, TEXT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vals.add_child(value)
		var pop_val := _label("♥—", 12, Color("#f2a4ac"))
		pop_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vals.add_child(pop_val)
		cell.add_child(vals)
		line.add_child(cell)
		_vp_value_labels[faction] = value
		_pop_value_labels[faction] = pop_val
	line.add_child(VSeparator.new())
	var wiki_btn := Button.new()
	wiki_btn.text = "  革命百科  "
	wiki_btn.tooltip_text = "打开文明 6 风格游戏内百科：查询人物、历史事件、科学家与规则术语"
	wiki_btn.pressed.connect(_open_encyclopedia.bind(""))
	line.add_child(wiki_btn)
	var settings_btn := Button.new()
	settings_btn.text = "  设置  Esc  "
	settings_btn.pressed.connect(_settings.toggle)
	line.add_child(settings_btn)

	var bottom := _panel(PANEL)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -64
	_hud.add_child(bottom)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bottom.add_child(bar)
	for i in range(MENUS.size()):
		var button := Button.new()
		button.text = MENUS[i]
		button.toggle_mode = true
		button.custom_minimum_size.x = 90
		button.add_theme_color_override("font_pressed_color", GOLD)
		button.pressed.connect(_toggle_menu.bind(i))
		_menu_buttons.append(button)
		bar.add_child(button)
	bar.add_child(VSeparator.new())
	_action_hint = _primary_button("", 42)
	_action_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_hint.clip_text = true
	_action_hint.pressed.connect(_menu.bind(0))
	bar.add_child(_action_hint)
	var reset := Button.new()
	reset.text = "  复位地图  "
	reset.tooltip_text = "滚轮缩放，按住右键拖动，中键复位。点击巴黎标题放大，点减号收起。"
	reset.pressed.connect(_board.reset_view)
	bar.add_child(reset)

	_drawer = _panel(PANEL)
	_drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_drawer.offset_left = -525
	_drawer.offset_right = 0
	_drawer.offset_top = 66
	_drawer.offset_bottom = -64
	_drawer.hide()
	_hud.add_child(_drawer)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	_drawer.add_child(right)
	var heading := HBoxContainer.new()
	right.add_child(heading)
	_drawer_title = _label("", 21, GOLD)
	_drawer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_drawer_title)
	var close := Button.new()
	close.text = "  收起  ×  "
	close.pressed.connect(_menu.bind(-1))
	heading.add_child(close)
	_tabs = TabContainer.new()
	_tabs.tabs_visible = false
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_tabs)

	# 行动页
	var action_scroll := ScrollContainer.new()
	action_scroll.name = "行动"
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(action_scroll)
	var action_box := VBoxContainer.new()
	action_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_scroll.add_child(action_box)
	_prompt_label = _label("", 16, TEXT)
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action_box.add_child(_prompt_label)
	_detail_label = _label("", 14, DIM)
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action_box.add_child(_detail_label)
	action_box.add_child(HSeparator.new())
	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 4)
	action_box.add_child(_content_box)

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
	return """[b]地图操作[/b]
滚轮缩放，按住右键拖动，中键复位。点击巴黎标题放大城区，点减号收起。悬停可查看控制方、影响力、价值和安定度。各色圆点内是对应派别的影响力。点击地区筛选行动，点击底栏提示查看当前决策。

[b]《热月前夜 v3.0》核心流程[/b]
1. [b]A 时事[/b]：逐张结算 2 张时事卡。遇到《外省丰收》时，五派依次选区。
2. [b]B 发牌与渐进混洗[/b]：五派【本命卡】回手（第 4 回合全面翻面进化）；第 3/5 回合混入中/晚期新牌；时代手牌补至 4 张（当权派 5 张）。
3. [b]C 行动[/b]：轮流打牌——【本命卡】可放独门大招或当 2 AP；【时代牌】可作行动点、作事件（★唯一名场面触发后移出本局）、或作[b]密谋（每回合限 1 次：拿 2 AP，或免费研究 1 次 + 1 AP）[/b]。用他派牌拿 AP 时，你决定先触发事件还是先行动。事件中的选区和分支由归属派决定。
4. [b]D 议会[/b]：控制直通议会票（外省 2–3 票 + 巴黎区 1 票 + 立宪固定 2 票 + 虚拟票）→ 第 6 回合若恐怖轨 ≥3 触发[b]【热月政变表决】[/b] → 两场选人辩论 → 当权派法令[b]抽 2 选 1[/b]表决。
5. [b]E 战争[/b]：第 3 回合（1792）起开战；联军三波基础强度 10/12/14，法军连胜两波时第三波增至 19；[b]有效国力 = 基础 2 + 共和实控外省 − 王党叛乱省×2 + 修正[/b]；推进轨=2 时王党可发动【复辟政变】。
6. [b]F 回合末[/b]：至多留 1 张隔夜牌蓄谋；第 2、4、6 回合计分。仅第 2、4 回合计分后，达 34 VP 且领先 ≥6 即【声望压倒】获胜。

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
	sb.bg_color = Color("#101c26f9")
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

# 裁切框使用原图像素坐标，保留馆藏原件与版画题注。
const PORTRAITS := {
	"royalist": [preload("res://assets/portraits/louis.jpg"), Rect2(0, 0, 442, 442), "路易十六",
		"王室、保王贵族和部分教士希望保住波旁王朝。他们反对削弱王权，力图恢复国王对政府的控制。"],
	"constitutionalist": [preload("res://assets/portraits/lafayette.png"), Rect2(173, 58, 494, 494), "拉法耶特",
		"温和改革派主张用宪法限制国王，以议会保障公民权利和财产。他们希望保留君主，阻止革命继续激化。"],
	"girondin": [preload("res://assets/portraits/brissot.jpg"), Rect2(154, 123, 200, 200), "布里索",
		"以外省议员为骨干的共和派主张对外作战，捍卫革命。他们重视商业自由，反对巴黎街头左右全国议会。"],
	"jacobin": [preload("res://assets/portraits/robes.jpg"), Rect2(56, 73, 390, 390), "罗伯斯庇尔",
		"激进共和派主张人民主权和政治平等。面对战争与内乱，他们要求集中权力，管制粮价，打击反革命。"],
	"hebertist": [preload("res://assets/portraits/hebert.jpg"), Rect2(68, 29, 354, 354), "雅克-勒内·埃贝尔",
		"扎根巴黎公社和无套裤汉运动的激进派要求严惩囤积者，保障平民面包供应，并削弱教会的社会影响。"]
}

func _faction_card(f: String) -> Control:
	var single := _cfg_mode == "single"
	var entry: Array = PORTRAITS[f]
	var card := _panel(Color("#1c2c36"))
	var style: StyleBoxFlat = card.get_theme_stylebox("panel")
	style.border_color = Color("#51616a")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	card.custom_minimum_size.x = 244
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	card.add_child(col)
	var title := _label(FACTION_NAMES[f], 22, FACTION_COLORS[f].lightened(0.32))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var atlas := AtlasTexture.new()
	atlas.atlas = entry[0]
	atlas.region = entry[1]
	var photo := TextureRect.new()
	photo.texture = atlas
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.custom_minimum_size.y = 213
	col.add_child(photo)
	var name_label := _label(entry[2], 18, GOLD)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name_label)
	var intro := _label(entry[3], 15, TEXT)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.y = 124
	intro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(intro)
	if single:
		var label := _label("执掌" + FACTION_NAMES[f],17,GOLD)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.y = 42
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		col.add_child(label)
		var pick := Button.new()
		pick.flat = true
		pick.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pick.pressed.connect(_start_single.bind(f))
		pick.mouse_entered.connect(func(): style.border_color = GOLD)
		pick.mouse_exited.connect(func(): style.border_color = Color("#51616a"))
		card.add_child(pick)
	else:
		var selector := OptionButton.new()
		selector.custom_minimum_size.y = 42
		selector.add_theme_font_size_override("font_size",17)
		selector.item_selected.connect(_select_slot.bind(f))
		_selectors[f] = selector
		col.add_child(selector)
	return card

func _show_start_overlay() -> void:
	_ensure_ui()
	_net.leave()
	_settings.online = false
	play_mode = ""
	_cfg_mode = ""
	_close_overlay()
	_ai_timer.stop()
	_ai_busy = false
	_chronicle.dismiss()
	_encyclopedia.close_panel()
	_settings.in_game = false
	_slots.clear()
	_selectors.clear()
	session = null
	handoff_active = false
	revealed_player = ""
	handoff_player = ""
	_hud.hide()
	_board.setup(null)
	_board.hide()
	_home = Home.new()
	_home.single.connect(_open_setup.bind("single"))
	_home.hotseat.connect(_open_setup.bind("hotseat_hidden"))
	_home.online.connect(_open_join)
	add_child(_home)

func _open_join() -> void:
	_close_overlay()
	_board.show()
	_cfg_mode = "join"
	var v := _open_overlay(Vector2(520,0),GOLD,1)
	v.add_theme_constant_override("separation",14)
	v.add_child(_label("联机模式",28,GOLD))
	v.add_child(_label("服务器地址",16,TEXT))
	_address = LineEdit.new()
	_address.placeholder_text = "IP:端口号"
	_address.text = _net.address
	_address.custom_minimum_size.y = 44
	v.add_child(_address)
	v.add_child(_label("你的昵称",16,TEXT))
	_nickname = LineEdit.new()
	_nickname.text = _net.nickname
	_nickname.max_length = 12
	_nickname.placeholder_text = "1 至 12 个字符"
	_nickname.custom_minimum_size.y = 44
	v.add_child(_nickname)
	_online_status = _label("输入相同的服务器地址即可进入同一房间。",15,DIM)
	_online_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_online_status)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation",12)
	v.add_child(bar)
	var back := Button.new()
	back.text = "返回首页"
	back.custom_minimum_size.x = 142
	back.pressed.connect(_show_start_overlay)
	bar.add_child(back)
	_join_button = _primary_button("进入房间",46)
	_join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_button.pressed.connect(_join)
	bar.add_child(_join_button)
	_address.text_submitted.connect(func(_text): _nickname.grab_focus())
	_nickname.text_submitted.connect(func(_text): _join())
	_nickname.grab_focus()

func _join() -> void:
	if _join_button.disabled:
		return
	_join_button.disabled = true
	_online_status.text = "正在连接…"
	_online_status.modulate = Color.WHITE
	_net.join_room(_address.text,_nickname.text)

func _connection_failed(problem: String) -> void:
	if _cfg_mode != "join":
		if _settings.visible:
			_settings.toggle()
		_show_start_overlay()
		_open_join()
	_online_status.text = problem
	_online_status.modulate = Color("#ff947d")
	_join_button.disabled = false

func _refresh_room() -> void:
	_slots = _net.slots.duplicate()
	var names := []
	for id in _net.players:
		names.append(str(_net.players[id]) + ("（你）" if id == _net.pid else ""))
	_roster.text = "%d / 5　　%s" % [names.size(),"　·　".join(names)]
	_roster.tooltip_text = _roster.text
	for f in FACTION_ORDER:
		var box: OptionButton = _selectors[f]
		box.clear()
		box.add_item("空位",EMPTY)
		for id in _net.players:
			box.add_item(_net.players[id],int(id))
		box.add_item("AI",ADD_AI)
		var owner: String = _slots.get(f,"")
		box.select(box.get_item_index(EMPTY if owner == "" else (ADD_AI if owner == "ai" else int(owner))))
		box.add_theme_color_override("font_color",GOLD if owner == _net.pid else (DIM if owner == "" else TEXT))
		box.disabled = _net.busy
	_start_button.disabled = _net.busy or _slots.size() != FACTION_ORDER.size()
	_start_button.text = "开始对局" if _slots.size() == FACTION_ORDER.size() else "分配席位　%d / 5" % _slots.size()
	_online_status.text = "所有人都可以分配席位和开始对局。"
	_online_status.modulate = Color.WHITE

func _online_sync(packet: Dictionary) -> void:
	if not packet.has("game"):
		if _cfg_mode != "online":
			_open_setup("online")
		_refresh_room()
		if packet.error != "":
			_online_status.text = packet.error
			_online_status.modulate = Color("#ff947d")
		return
	var data: Dictionary = packet.game
	_slots = _net.slots.duplicate()
	if session == null:
		_close_overlay()
		play_mode = "online"
		_settings.online = true
		_settings.in_game = true
		_hud.show()
		_menu(-1)
		_chronicle.reset_position()
		session = Session.new()
		session.state = Session.GameStateScript.new()
		_board.setup(session.state)
	# 网络客户端只更新显示用视图，不调用 setup、advance 或 choose。
	session.state.load_dict(data.state)
	session.pending = data.pending
	session.log_lines = data.logs
	session.over = data.over
	session.victory_info = data.victory
	human_player = _net.pid
	human_factions = Variants.factions_for_player(session.state,human_player)
	ai_factions = FACTION_ORDER.filter(func(f): return _net.slots.get(f) == "ai")
	if show_chronicle:
		session.chronicle.queue.append_array(data.events)
	_selected_area = ""
	_refresh()
	if packet.error != "" and not _chronicle.visible:
		_action_hint.text = packet.error + "　·　" + _action_hint.text

func _reconnecting() -> void:
	_selected_area = ""
	if _chronicle.choosing_order():
		_chronicle.dismiss()
	if not _chronicle.visible:
		_render_pending()
	_action_hint.text = "连接中断，正在重连…"

func _submit_choice(index: int) -> void:
	if play_mode == "online":
		if session.current_faction() in human_factions and _net.submit({"op":"choose","index":index}):
			_render_pending()
		return
	session.choose(index)
	_refresh()

func _open_setup(mode: String) -> void:
	_close_overlay()
	_board.show()
	_cfg_mode = mode
	_slots.clear()
	_selectors.clear()
	var single := mode == "single"
	var v := _open_overlay(Vector2(1320,0),Color("#bc9c62"),1)
	v.add_theme_constant_override("separation",15)
	var heading := HBoxContainer.new()
	v.add_child(heading)
	var online := mode == "online"
	heading.add_child(_label("联机房间" if online else ("单人模式" if single else "热座模式"),30,GOLD))
	var subtitle := _label("　" + _net.address if online else ("　选择派别" if single else "　分配席位"),18,TEXT)
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(subtitle)
	if online:
		_roster = _label("",16,GOLD)
		_roster.clip_text = true
		_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_roster.size_flags_stretch_ratio = 3
		_roster.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		heading.add_child(_roster)
	elif not single:
		var privacy := CheckButton.new()
		privacy.text = "交接时遮挡手牌"
		privacy.button_pressed = true
		privacy.toggled.connect(func(on): _cfg_mode = "hotseat_hidden" if on else "hotseat_trust")
		heading.add_child(privacy)
	v.add_child(HSeparator.new())
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation",14)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(cards)
	for f in FACTION_ORDER:
		cards.add_child(_faction_card(f))
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",20)
	v.add_child(footer)
	var back := Button.new()
	back.text = "返回首页"
	back.custom_minimum_size = Vector2(145,46)
	back.pressed.connect(_show_start_overlay)
	footer.add_child(back)
	var hint := _label("点击肖像开始对局，其余四派由 AI 控制。" if single else "同一玩家可以执掌多个派别。",16,DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)
	if online:
		_online_status = hint
	if not single:
		_start_button = _primary_button("开始对局",46)
		_start_button.custom_minimum_size.x = 224
		_start_button.pressed.connect(_start_custom)
		footer.add_child(_start_button)
		_refresh_slots()

func _refresh_slots() -> void:
	if _cfg_mode == "online":
		_refresh_room()
		return
	var used := _slots.values()
	var next := _next_player()
	for f in FACTION_ORDER:
		var selector: OptionButton = _selectors[f]
		selector.clear()
		selector.add_item("空位",EMPTY)
		for i in range(FACTION_ORDER.size()):
			if str(i) in used:
				selector.add_item("玩家 %d" % (i+1),i)
		if next >= 0:
			selector.add_item("添加玩家",ADD_PLAYER)
		selector.add_item("AI" if _slots.get(f) == "ai" else "添加 AI",ADD_AI)
		var value: String = _slots.get(f,"")
		var selected := EMPTY if value == "" else (ADD_AI if value == "ai" else int(value))
		selector.select(selector.get_item_index(selected))
		selector.add_theme_color_override("font_color",DIM if value == "" else (TEXT if value == "ai" else GOLD))
	_start_button.disabled = _slots.size() < FACTION_ORDER.size()
	_start_button.mouse_default_cursor_shape = Control.CURSOR_ARROW if _start_button.disabled else Control.CURSOR_POINTING_HAND
	_start_button.text = "开始对局" if not _start_button.disabled else "分配席位　%d / 5" % _slots.size()

func _next_player() -> int:
	for i in range(FACTION_ORDER.size()):
		if str(i) not in _slots.values():
			return i
	return -1

func _select_slot(index: int, faction: String) -> void:
	var id: int = _selectors[faction].get_item_id(index)
	if _cfg_mode == "online":
		var value := "" if id == EMPTY else ("ai" if id == ADD_AI else str(id))
		_net.submit({"op":"seat","faction":faction,"owner":value})
		_refresh_room()
		return
	match id:
		EMPTY:
			_slots.erase(faction)
		ADD_PLAYER:
			_slots[faction] = str(_next_player())
		ADD_AI:
			_slots[faction] = "ai"
		_:
			_slots[faction] = str(id)
	_refresh_slots()

func _start_custom() -> void:
	if _slots.size() != FACTION_ORDER.size():
		return
	if _cfg_mode == "online":
		_net.submit({"op":"start"})
		_refresh_room()
		return
	play_mode = _cfg_mode
	_start_game(_slots)

# —— 兼容旧入口（测试 / 截图脚本）——
func _start_single(faction: String) -> void:
	var idx := FACTION_ORDER.find(faction)
	_start_config("single", 5, str(maxi(0, idx)))

func _start_hotseat() -> void:
	_start_config("hotseat_trust", 5, "0")

func _start_config(mode: String, players: int, seat: String) -> void:
	play_mode = mode
	cfg_players = players
	human_player = seat
	_start_game()

func _start_game(slots: Dictionary = {}) -> void:
	_ensure_ui()
	_settings.in_game = true
	_board.show()
	_hud.show()
	_menu(-1)
	_close_overlay()
	handoff_active = false
	revealed_player = ""
	handoff_player = ""
	_ai_timer.stop()
	_ai_busy = false
	_chronicle.hide()
	_chronicle.reset_position()
	_encyclopedia.close_panel()
	session = Session.new()
	session.chronicle.enabled = show_chronicle
	var seed_value := int(Time.get_unix_time_from_system()) % 1000000
	session.setup(seed_value, cfg_players, slots)
	if slots.is_empty():
		_setup_ai_factions()
		session.ai_factions = ai_factions
	else:
		cfg_players = session.player_count
		ai_factions = session.ai_factions
		human_factions = FACTION_ORDER.filter(func(f): return f not in ai_factions)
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
	if faction in ai_factions:
		return true
	if play_mode != "single":
		return false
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
	if session.state.hebertist_proxy == "paris_majority":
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
	if _is_ai_faction(fac):
		return false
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

# 先移出容器，确保同一帧连续刷新或换人时只有新内容可以被访问。
func _discard(control: Node) -> void:
	control.get_parent().remove_child(control)
	if is_node_ready():
		control.queue_free()
	else:
		# 初始化期间还没有帧末清理，连续推进决策时立即回收旧控件。
		control.free()

func _close_overlay() -> void:
	if is_instance_valid(_home):
		_discard(_home)
		_home = null
	if _overlay_center != null and is_instance_valid(_overlay_center):
		_discard(_overlay_center)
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
	var again := _primary_button("返回首页", 38)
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
	_board.queue_redraw()
	if _chronicle.visible:
		return
	_next_chronicle()

func _next_chronicle() -> void:
	var queue: Array = session.chronicle.queue
	var ordering: bool = session.pending.get("kind") == "event_order" and _chronicle.is_node_ready() and not _is_ai_faction(session.current_faction())
	var block_actions := not queue.is_empty() or ordering
	if is_instance_valid(_privacy_button):
		_privacy_button.disabled = block_actions
	_menu_buttons[0].disabled = block_actions
	_action_hint.disabled = block_actions
	if block_actions:
		# 保留查阅页，暂时收起行动，确认后恢复玩家选中的面板。
		if _tabs.current_tab == 0:
			_drawer.hide()
			_board.drawer_width = 0.0
		_board.set_highlight([])
		_ai_timer.stop()
		_ai_busy = false
	if not queue.is_empty():
		_action_hint.text = "革命纪事　·　等待确认"
		_action_hint.tooltip_text = ""
		var entry: Dictionary = queue.pop_front()
		_chronicle.present(entry, queue.size(), _settings.bell_volume.value)
		return
	_drawer.visible = _menu_buttons[_tabs.current_tab].button_pressed and not (ordering and _tabs.current_tab == 0)
	_board.drawer_width = -_drawer.offset_left if _drawer.visible else 0.0
	# 遮挡模式：先把画面停在交接界面，再决定渲染谁的选项
	var need_handoff := _maybe_handoff()
	_render_pending()
	if session.is_over():
		_show_endgame()
		return
	if need_handoff:
		return
	if ordering:
		if play_mode != "online" or not _net.busy:
			_chronicle.present_order(session.pending, CardData.all_cards()[session.pending.card], session.state.round)
		return
	_maybe_schedule_ai()

func _sync_prompt() -> void:
	_action_hint.text = _prompt_label.text + "　›"
	_action_hint.tooltip_text = _prompt_label.text + "\n" + _detail_label.text

func _refresh_top() -> void:
	for c in _top_left.get_children():
		_discard(c)
	var st = session.state
	_top_left.add_child(_label("热月前夜", 20, GOLD))
	_top_left.add_child(_label("回合  %d / 6" % st.round, 15, TEXT))
	_top_left.add_child(VSeparator.new())
	_top_left.add_child(_label("当权  " + str(st.FACTION_NAMES.get(st.ruling, "无")), 14, TEXT))
	_top_left.add_child(_label("国力  %d" % War.national_strength(st), 14, GOLD))
	_top_left.add_child(_label("恐怖  %d / 5" % st.terror, 14, Color.SALMON if st.terror >= 3 else DIM))
	if st.war.get("at_war", false):
		_top_left.add_child(_label("战争  第 %d 波" % (int(st.war.get("fought", 0)) + 1), 14, Color.SALMON))
	if play_mode == "online":
		var me := _label("你 · " + _net.nickname,14,GOLD)
		me.clip_text = true
		me.custom_minimum_size.x = 94
		me.tooltip_text = _net.nickname
		_top_left.add_child(me)
	elif play_mode == "single":
		_top_left.add_child(VSeparator.new())
		for f in human_factions:
			_top_left.add_child(_label("你 · " + FACTION_NAMES[f], 14, FACTION_COLORS[f].lightened(0.35)))
	else:
		var tg := Button.new()
		tg.text = "遮挡：开" if play_mode == "hotseat_hidden" else "遮挡：关"
		_privacy_button = tg
		tg.pressed.connect(_toggle_hidden)
		_top_left.add_child(tg)

func _refresh_vp() -> void:
	if _vp_value_labels.is_empty():
		return
	for faction in FACTION_ORDER:
		var value_label: Label = _vp_value_labels.get(faction)
		var vp_val: int = session.state.get_vp(faction)
		var pop_val: int = session.state.get_popularity(faction)
		var pop_cap: int = Factions.popularity_cap(session.state, faction)
		var tip := "%s：累计 %d VP ｜ 民心 %d/%d\n民心作用：①辩论落后自动耗 1 重掷 ②非王党资敌耗 1 ③立宪≥2 阶段计分+3 VP ④第 6 回合 1:1 计入 VP" % [
			FACTION_NAMES[faction], vp_val, pop_val, pop_cap
		]
		if value_label != null:
			value_label.text = str(vp_val)
			value_label.tooltip_text = tip
		var pop_label: Label = _pop_value_labels.get(faction)
		if pop_label != null:
			pop_label.text = "♥%d" % pop_val
			pop_label.add_theme_color_override("font_color", Color("#f2a4ac") if pop_val >= 2 else (Color("#d48a72") if pop_val == 1 else DIM))
			pop_label.tooltip_text = tip

func _refresh_situation() -> void:
	for c in _situation_box.get_children():
		_discard(c)
	var st = session.state
	if play_mode == "online":
		for f in FACTION_ORDER:
			var pid: String = _net.slots[f]
			var who: String = _net.players.get(pid,"AI")
			_situation_box.add_child(_label("%s　%s%s" % [FACTION_NAMES[f],who,"（断线）" if pid in _net.away else ""],15,FACTION_COLORS[f].lightened(.35)))
		_situation_box.add_child(HSeparator.new())

	_situation_box.add_child(_label("国防领袖  %s　干涉 %d / 8　敌军推进 %d / 3" % [
		st.FACTION_NAMES.get(st.defense_leader, "无"), st.interference, st.enemy_advance], 15, TEXT))
	if st.paris_shield != "":
		_situation_box.add_child(_label("巴黎护盾　" + _area_name(st.paris_shield), 14, TEXT))
	if st.federalist_autonomy:
		_situation_box.add_child(_label("联邦自治", 14, TEXT))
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
	_situation_box.add_child(_label("人物算子（点击人名查百科）", 16, GOLD))
	for f in st.FACTION_IDS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var nl := _label(str(st.FACTION_NAMES.get(f, f)), 11, FACTION_COLORS[f].lightened(0.35))
		nl.custom_minimum_size = Vector2(58, 0)
		row.add_child(nl)
		for pid in st.FACTION_PERSONS.get(f, []):
			var info: Dictionary = Factions.token_info(f, str(pid))
			var status := ""
			if not Factions.token_in_play(st, f, str(pid)):
				status = "（离场）"
			elif Factions.token_flipped(st, f, str(pid)):
				status = "（已用）"
			var tb := Button.new()
			tb.flat = true
			tb.text = "%s·辩%d%s" % [str(info.get("name", pid)), int(info.get("eloquence", 0)), status]
			tb.tooltip_text = "%s\n（点击打开革命百科）" % str(info.get("ability", ""))
			tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			tb.add_theme_font_size_override("font_size", 11)
			tb.add_theme_color_override("font_color", TEXT if status == "" else DIM)
			tb.add_theme_color_override("font_hover_color", GOLD)
			tb.pressed.connect(_open_encyclopedia.bind(str(pid)))
			row.add_child(tb)
		_situation_box.add_child(row)

	_situation_box.add_child(HSeparator.new())
	_situation_box.add_child(_label("科学院 · 双学者槽（点击学者查百科）", 16, GOLD))
	for f in st.FACTION_IDS:
		var slist: Array = Academy.scholars_of(st, f)
		if slist.is_empty():
			continue
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 6)
		var flab := _label(str(st.FACTION_NAMES.get(f, f)) + "：", 11, FACTION_COLORS[f].lightened(0.35))
		flab.custom_minimum_size = Vector2(58, 0)
		srow.add_child(flab)
		for sid_raw in slist:
			var sid := str(sid_raw)
			var track: int = ScholarData.track_length(sid)
			var prog: int = int(st.scholar_research.get(sid, 0))
			var tag := ""
			if bool(st.scholar_completed.get(sid, false)):
				tag = " ✅"
			elif sid in st.scholar_exile:
				tag = " (流亡)"
			var sb_btn := Button.new()
			sb_btn.flat = true
			sb_btn.text = "%s %d/%d%s" % [ScholarData.name_of(sid), prog, track, tag]
			sb_btn.tooltip_text = "点击查看【%s】百科与研究成果" % ScholarData.name_of(sid)
			sb_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			sb_btn.add_theme_font_size_override("font_size", 11)
			sb_btn.add_theme_color_override("font_color", TEXT)
			sb_btn.add_theme_color_override("font_hover_color", GOLD)
			sb_btn.pressed.connect(_open_encyclopedia.bind(sid))
			srow.add_child(sb_btn)
		_situation_box.add_child(srow)
	if not st.scholar_display.is_empty():
		var drow := HBoxContainer.new()
		drow.add_theme_constant_override("separation", 4)
		drow.add_child(_label("待延揽（2 AP）：", 11, DIM))
		for sid in st.scholar_display:
			var db := Button.new()
			db.flat = true
			db.text = ScholarData.name_of(str(sid))
			db.tooltip_text = "点击查看【%s】百科" % ScholarData.name_of(str(sid))
			db.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			db.add_theme_font_size_override("font_size", 11)
			db.add_theme_color_override("font_color", DIM)
			db.add_theme_color_override("font_hover_color", GOLD)
			db.pressed.connect(_open_encyclopedia.bind(str(sid)))
			drow.add_child(db)
		_situation_box.add_child(drow)

	if not st.active_decrees.is_empty():
		_situation_box.add_child(HSeparator.new())
		_situation_box.add_child(_label("生效法令（点击查百科）", 16, GOLD))
		var all: Dictionary = CardData.all_cards()
		for cid in st.active_decrees:
			var dec_b := Button.new()
			dec_b.flat = true
			dec_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			dec_b.text = "· " + str(all.get(str(cid), {}).get("name", cid))
			dec_b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			dec_b.add_theme_font_size_override("font_size", 11)
			dec_b.add_theme_color_override("font_color", TEXT)
			dec_b.add_theme_color_override("font_hover_color", GOLD)
			dec_b.pressed.connect(_open_encyclopedia.bind(str(cid)))
			_situation_box.add_child(dec_b)

func _refresh_hand() -> void:
	if _hand_box == null or session == null:
		return
	for c in _hand_box.get_children():
		_discard(c)
	var faction := str(session.pending.get("faction", ""))
	if play_mode == "online":
		if human_factions.is_empty():
			_hand_box.add_child(_label("观战中，未分配派别。",15,DIM))
			return
		var mine := human_factions.duplicate()
		if faction in mine:
			mine.erase(faction)
			mine.push_front(faction)
		for f in mine:
			_append_hand(f,f == faction and session.pending.get("kind") == "pick_card")
		return
	_append_hand(faction)

func _append_hand(faction: String, playable := true) -> void:
	if faction == "":
		faction = str(session.state.ruling)
	if faction == "":
		return
	var who := str(session.state.FACTION_NAMES.get(faction, faction))
	var cards_all: Array = session.hand_cards(faction)
	var count: int = cards_all.size()
	var hidden := false
	var hidden_reason := ""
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
	_hand_box.add_child(_label("%s：手牌 %d 张%s" % [who,count,"（选牌时点击打出）" if playable else ""],13,GOLD if playable else DIM))
	var idx := 0
	for card in cards:
		var cv := CardView.new()
		var owner_f := str(card.get("faction", ""))
		var fname := str(session.state.FACTION_NAMES.get(owner_f, "中立"))
		cv.setup(card, idx, FACTION_COLORS.get(owner_f, Color(0.5, 0.5, 0.55)), fname)
		cv.encyclopedia_requested.connect(_open_encyclopedia)
		if playable:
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
	_fill_actions()
	var actions := _tabs.get_tab_control(0) as ScrollContainer
	actions.scroll_vertical = 0
	_sync_prompt()

func _fill_actions() -> void:
	for c in _content_box.get_children():
		_discard(c)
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
	if play_mode == "online" and (_net.busy or kind == "waiting"):
		var pid: String = _net.slots.get(faction,"")
		var actor: String = _net.players.get(pid,"AI")
		_prompt_label.text = "等待 %s · %s 行动" % [actor,who]
		if pid in _net.away:
			_prompt_label.text = "%s 已断线，等待重连或 AI 接管" % actor
		if _net.busy:
			_prompt_label.text = "等待服务器同步…"
		_prompt_label.add_theme_color_override("font_color",GOLD)
		_detail_label.text = ""
		_board.set_highlight([])
		return
	var ptxt := str(p.get("prompt", ""))
	var who_prefix := who + "："
	if ptxt.begins_with(who_prefix):
		ptxt = ptxt.substr(who_prefix.length())
	var owner := Variants.effective_owner_player(session.state,faction)
	if play_mode == "online":
		who = "你 · " + who
	elif play_mode != "single" and not is_ai and owner != "":
		who = "玩家 %d · %s" % [int(owner)+1,who]
	_prompt_label.text = "%s%s%s" % [who, "（AI）" if is_ai else "", (" · " + ptxt) if ptxt != "" else ""]
	_prompt_label.add_theme_color_override("font_color", FACTION_COLORS.get(faction, TEXT).lightened(0.45))
	if kind == "event_order" and not is_ai and _chronicle.is_node_ready():
		# 顺序选择只在纪事弹窗中呈现，效果由各选项的悬停提示显示。
		_detail_label.text = ""
		_board.set_highlight([])
		return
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
		cv.encyclopedia_requested.connect(_open_encyclopedia)
		_content_box.add_child(cv)
		idx += 1
	# PASS 按钮
	var pass_btn := Button.new()
	pass_btn.text = "结束出牌（PASS）"
	pass_btn.custom_minimum_size = Vector2(0, 40)
	pass_btn.pressed.connect(_on_pass_pressed)
	_content_box.add_child(pass_btn)

func _render_options(p: Dictionary) -> void:
	var kind := str(p.get("kind", ""))
	var opts: Array = p.get("options", [])
	var cur_cid := str(p.get("card", session._cur_card if session != null else ""))
	if kind == "pick_use" and cur_cid != "":
		var cur_wiki := Button.new()
		cur_wiki.text = "查看此卡百科与历史背景 →"
		cur_wiki.flat = true
		cur_wiki.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cur_wiki.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cur_wiki.add_theme_font_size_override("font_size", 12)
		cur_wiki.add_theme_color_override("font_color", GOLD)
		cur_wiki.pressed.connect(_open_encyclopedia.bind(cur_cid))
		_content_box.add_child(cur_wiki)

	var local_items: Array = []
	var global_items: Array = []
	for i in range(opts.size()):
		var o: Dictionary = opts[i]
		var area := str(o.get("area", ""))
		if _selected_area != "":
			if area == _selected_area:
				local_items.append({"idx": i, "opt": o})
			elif area == "":
				global_items.append({"idx": i, "opt": o})
		else:
			local_items.append({"idx": i, "opt": o})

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
	elif kind in ["action", "debate", "choose_target"]:
		_content_box.add_child(_label("提示：点击地图上的地区，可只看该地区能做的动作", 12, DIM))

	if local_items.is_empty() and global_items.is_empty():
		_content_box.add_child(_label("该地区没有可执行的动作（点击地图其他地区或清除筛选）", 13, DIM))
		return

	if _selected_area != "" and local_items.is_empty():
		_content_box.add_child(_label("（%s 当前无可执行的局部动作）" % _area_name(_selected_area), 12, DIM))
	for item in local_items:
		_add_option_row(item)
	if _selected_area != "" and not global_items.is_empty():
		_content_box.add_child(_label("── 全局能力与通用选项（不按所选地区生效）──", 11, GOLD))
		for item in global_items:
			_add_option_row(item)

func _option_wiki_id(o: Dictionary) -> String:
	var cid := str(o.get("card", ""))
	if cid != "":
		return cid
	var v: Dictionary = o.get("value", {})
	if v.has("ability"):
		return str(v.get("ability", ""))
	if v.has("token"):
		return str(v.get("token", ""))
	if v.has("faction_skill"):
		return str(v.get("faction_skill", ""))
	var act: Dictionary = v.get("action", {})
	if act.has("scholar"):
		return str(act.get("scholar", ""))
	return ""

func _add_option_row(item: Dictionary) -> void:
	var o: Dictionary = item["opt"]
	var b := Button.new()
	b.text = str(o.get("label", "?"))
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 14)
	b.set_meta("opt_index", int(item["idx"]))
	b.pressed.connect(_on_option_pressed.bind(int(item["idx"])))
	var wid := _option_wiki_id(o)
	if wid != "" and _encyclopedia.has_entry(wid):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.add_child(b)
		var wb := Button.new()
		wb.text = "百科"
		wb.custom_minimum_size = Vector2(46, 40)
		wb.tooltip_text = "查看该条目的革命百科详情"
		wb.add_theme_font_size_override("font_size", 12)
		wb.add_theme_color_override("font_color", GOLD)
		wb.pressed.connect(_open_encyclopedia.bind(wid))
		row.add_child(wb)
		_content_box.add_child(row)
	else:
		_content_box.add_child(b)

func _open_encyclopedia(entry_id := "") -> void:
	if _encyclopedia != null:
		_encyclopedia.open_entry(entry_id)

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
	if _chronicle.visible or handoff_active or session == null or session.pending.is_empty():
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
			_submit_choice(i)
			return

func _on_pass_pressed() -> void:
	if _chronicle.visible or handoff_active or session == null or session.pending.is_empty():
		return
	if _is_ai_faction(session.current_faction()):
		return
	var opts: Array = session.pending.get("options", [])
	for i in range(opts.size()):
		if str(opts[i].get("type", "")) == "pass":
			_submit_choice(i)
			return

func _on_option_pressed(opt_index: int) -> void:
	if _chronicle.visible or handoff_active or session == null or session.pending.is_empty():
		return
	var faction := str(session.pending.get("faction", ""))
	if _is_ai_faction(faction):
		return
	_selected_area = ""
	_submit_choice(opt_index)

func _on_area_clicked(area_id: String) -> void:
	if _chronicle.visible or handoff_active or session == null or session.pending.is_empty():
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
			_submit_choice(int(matches[0]))
			return
	if kind != "action" and kind != "debate" and kind != "choose_target":
		return
	_menu(0)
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
	if play_mode == "online":
		return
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
	if play_mode == "online":
		return
	if _chronicle.visible:
		return
	if session == null or session.is_over() or session.pending.is_empty():
		return
	var faction := str(session.pending.get("faction", ""))
	if not _is_ai_faction(faction):
		return
	var idx := Ai.choose(session)
	session.choose(idx)
	_refresh()
