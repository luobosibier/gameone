extends CanvasLayer
## 结算结果由 Session 提供，历史故事不参与规则或随机数生成。
signal confirmed
signal order_chosen(index: int)
signal encyclopedia_requested(entry_id: String)
const Texts := preload("res://scenes/chronicle_text.gd")
const Art := preload("res://scenes/chronicle_art.gd")
const State := preload("res://core/game_state.gd")
const INK := Color("#332619")
const RED := Color("#802f21")
const GOLD := Color("#eaca88")
const CREAM := Color("#fff1ca")
var _page := Control.new()
var _art := Art.new()
var _bell := AudioStreamPlayer.new()
var _title: Label
var _source: Label
var _hint: Label
var _body: Label
var _effect := RichTextLabel.new()
var _accent := RegEx.new()
var _actions := VBoxContainer.new()
var _accept := Button.new()
var _order_options: Array = []
var _card_effect := ""
var _tip_button: Button
var _tip_title: Label
var _wiki_btn := Button.new()
var _current_entry_id := ""
var _tip := PanelContainer.new()
var _serif := SystemFont.new()
var _dragging := false
var _grab_point := Vector2.ZERO
var _placement := Vector2(0.5,0.5)
const WIDTH := 696
const TEXT_TOP := 106
const FOOTER := 234
const TIP_WIDTH := 346

func _label(parent: Control, rect: Rect2, px: int, color: Color, centered := false) -> Label:
	var l := Label.new()
	l.position = rect.position
	l.size = rect.size
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",color)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _ready() -> void:
	layer = 8
	hide()
	_serif.font_names = ["STSong", "SimSun", "Noto Serif CJK SC", "Microsoft YaHei"]
	_bell.stream = preload("res://assets/chronicle/bell.wav")
	add_child(_bell)
	# 只有纸页截获输入，页外继续交给地图和菜单。
	add_child(_page)
	_page.mouse_filter = Control.MOUSE_FILTER_STOP
	_page.mouse_force_pass_scroll_events = false
	_page.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_page.gui_input.connect(_page_input)
	get_viewport().size_changed.connect(_place_page)
	get_window().focus_exited.connect(_end_drag)
	visibility_changed.connect(_end_drag)
	var shadow := Panel.new()
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := StyleBoxFlat.new()
	border.bg_color = Color("#221e17")
	border.border_color = Color("#554b38")
	border.set_border_width_all(2)
	border.set_corner_radius_all(4)
	border.shadow_size = 18
	border.shadow_offset = Vector2(0,8)
	border.shadow_color = Color("#080503bb")
	shadow.add_theme_stylebox_override("panel",border)
	_page.add_child(shadow)
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shadow.offset_left = -4
	shadow.offset_right = 4
	shadow.offset_top = -6
	shadow.offset_bottom = 5
	var sheet := ColorRect.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = preload("res://scenes/parchment.gdshader")
	sheet.material = material
	_page.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = _label(_page,Rect2(24,30,WIDTH-48,34),22,INK,true)
	_title.add_theme_font_override("font",_serif)
	_title.add_theme_constant_override("outline_size",1)
	_title.add_theme_color_override("font_outline_color",INK)
	_source = _label(_page,Rect2(24,66,WIDTH-48,22),14,RED,true)
	_body = _label(_page,Rect2(34,TEXT_TOP,WIDTH-68,0),16,INK)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.add_theme_constant_override("line_spacing",3)
	_body.add_theme_font_override("font",_serif)
	_wiki_btn.text = "百科"
	_wiki_btn.position = Vector2(WIDTH - 86, 22)
	_wiki_btn.size = Vector2(62, 26)
	_wiki_btn.tooltip_text = "在革命百科中查看该条目与相关词条"
	_wiki_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_wiki_btn.add_theme_font_size_override("font_size", 12)
	_wiki_btn.add_theme_color_override("font_color", CREAM)
	_wiki_btn.pressed.connect(func(): encyclopedia_requested.emit(_current_entry_id))
	_page.add_child(_wiki_btn)
	_build_actions()
	_build_tip()

func _travel() -> Vector2:
	# 避开顶栏、底栏和纸页上沿的帽徽。
	return (get_viewport().get_visible_rect().size - _page.size - Vector2(24,164)).max(Vector2.ZERO)

func _place_page() -> void:
	_page.position = (Vector2(12,88) + _travel() * _placement).round()
	_position_tip()

func reset_position() -> void:
	_placement = Vector2(0.5,0.5)
	if is_inside_tree():
		_place_page()

func _end_drag() -> void:
	_dragging = false

func _page_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_grab_point = event.position
		_tip.hide()
	elif event is InputEventMouseMotion and _dragging:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_end_drag()
			return
		var target: Vector2 = _page.position + event.position - _grab_point
		_placement = ((target - Vector2(12,88)) / _travel().max(Vector2.ONE)).clamp(Vector2.ZERO,Vector2.ONE)
		_place_page()
	_page.accept_event()

func _build_actions() -> void:
	_actions.size.x = WIDTH - 308
	_actions.add_theme_constant_override("separation",8)
	_page.add_child(_actions)
	_setup_button(_accept)
	_actions.add_child(_accept)
	_hint = _label(_page,Rect2(278,0,_actions.size.x,24),13,Color("#694827"),true)

func _setup_button(button: Button) -> void:
	button.custom_minimum_size.y = 46
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",17)
	for kind in ["normal","hover","pressed","focus"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(2)
		style.set_border_width_all(2 if kind != "focus" else 1)
		style.border_color = Color("#29261d") if kind != "focus" else Color("#ba995a")
		style.bg_color = {"normal":Color("#393a30"),"hover":Color("#57543a"),"pressed":Color("#282a24")}.get(kind,Color.TRANSPARENT)
		style.draw_center = kind != "focus"
		if style.draw_center:
			style.shadow_size = 4
			style.shadow_offset = Vector2(0,2)
			style.shadow_color = Color("#251b1199")
		button.add_theme_stylebox_override(kind,style)
	button.draw.connect(_draw_bevel.bind(button))
	button.add_theme_color_override("font_color",CREAM)
	button.add_theme_color_override("font_hover_color",Color.WHITE)
	button.add_theme_color_override("font_focus_color",CREAM)
	button.add_theme_color_override("font_outline_color",Color("#1c1c16"))
	button.add_theme_constant_override("outline_size",3)
	button.mouse_entered.connect(_show_effects.bind(button))
	button.mouse_exited.connect(_tip.hide)
	button.gui_input.connect(_button_input.bind(button))
	button.pressed.connect(_confirm.bind(button))
	button.item_rect_changed.connect(_position_tip)

func _draw_bevel(button: Button) -> void:
	var box := Rect2(Vector2.ZERO,button.size).grow(-3)
	button.draw_rect(box,Color("#bb9b60"),false,1)
	button.draw_rect(Rect2(box.position,Vector2(box.size.x,box.size.y*.45)),Color("#fff3cd0d"))
	for x in [16, button.size.x-16]:
		button.draw_circle(Vector2(x,button.size.y/2),2,Color("#d1b677"),true,-1,true)

func _build_tip() -> void:
	# 与纸页同级，提示可伸出纸边。子控件均不抢夺按钮的悬停。
	_accent.compile("[+-]\\d+|" + "|".join(State.FACTION_NAMES.values()))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#101211fc")
	style.border_color = Color("#998054")
	style.set_border_width_all(1)
	style.set_content_margin_all(14)
	style.shadow_size = 8
	style.shadow_color = Color("#00000099")
	_tip.add_theme_stylebox_override("panel",style)
	_tip.custom_minimum_size.x = TIP_WIDTH
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tip)
	var details := VBoxContainer.new()
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_theme_constant_override("separation",7)
	_tip.add_child(details)
	_tip_title = _label(details,Rect2(),15,GOLD)
	_effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effect.custom_minimum_size.x = TIP_WIDTH - 28
	_effect.size.x = _effect.custom_minimum_size.x
	_effect.fit_content = true
	_effect.scroll_active = false
	_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effect.add_theme_color_override("default_color",Color("#f3eee1"))
	_effect.add_theme_font_size_override("normal_font_size",16)
	_effect.add_theme_constant_override("line_separation",4)
	details.add_child(_effect)
	_tip.visibility_changed.connect(func(): _hint.visible = not _tip.visible)
	_tip.resized.connect(_position_tip)
	_page.item_rect_changed.connect(_position_tip)
	_tip.hide()

func _set_effects(value: String) -> void:
	_effect.clear()
	var start := 0
	for hit in _accent.search_all(value):
		_effect.add_text(value.substr(start,hit.get_start()-start))
		var word := hit.get_string()
		var color := GOLD
		if word.begins_with("+"):
			color = Color("#8ed987")
		elif word.begins_with("-"):
			color = Color("#ff8270")
		_effect.push_color(color)
		_effect.add_text(word)
		_effect.pop()
		start = hit.get_end()
	_effect.add_text(value.substr(start))

func choosing_order() -> bool:
	return visible and not _order_options.is_empty()

func present_order(p: Dictionary, card: Dictionary, round_no: int) -> void:
	var entry := {"id": p.card, "actor": p.faction, "owner": card.faction, "round": round_no,
		"title": card.name.trim_prefix("★"), "kind": "决定先后", "effect": p.detail}
	present(entry, 0, 0, p.options)

func present(entry: Dictionary, remaining: int, bell_volume: float, order_options: Array = []) -> void:
	_order_options = order_options
	_card_effect = entry.effect
	var choosing := not _order_options.is_empty()
	_tip_title.text = "结算顺序" if choosing else "本次结算"
	while _actions.get_child_count() > 1:
		var old := _actions.get_child(1)
		_actions.remove_child(old)
		old.queue_free()
	var id: String = entry.id
	_current_entry_id = id
	var story: Array = Texts.STORIES[id]
	var plate: String = story[0]
	var body_text: String = story[2]
	if id == "thermidor":
		var actor_plates := {
			"royalist": "louis", "constitutionalist": "lafayette",
			"girondin": "brissot", "jacobin": "robes", "hebertist": "hebert",
		}
		plate = actor_plates.get(str(entry.actor), "par")
		if str(entry.actor) != "jacobin" and str(entry.actor) in State.FACTION_IDS:
			var fname := str(State.FACTION_NAMES[entry.actor])
			body_text = "历史上的共和二年热月九日，国民公会推翻了罗伯斯庇尔主导的恐怖政府。在本局中，恐怖高压已达临界点，议会各派正向现任当权派【%s】发起倒阁表决——今天的结局将由各派票数决定。" % fname
	_art.plate = plate
	_art.queue_redraw()
	_tip.hide()
	_hint.text = "悬停查看结算顺序" if choosing else "悬停查看结算"
	if remaining > 0:
		_hint.text += "　·　另有 %d 则" % remaining
	var who: String = State.FACTION_NAMES.get(entry.actor,"全国时事")
	var owner: String = entry.get("owner","")
	if owner in State.FACTION_IDS and owner != entry.actor:
		who += " 打出　·　" + str(State.FACTION_NAMES[owner]) + "事件"
	elif entry.kind == "法令表决":
		who += " 提案　·　" + str(entry.effect).get_slice("　",0)
	elif entry.kind == "研究完成":
		who += " 资助　·　科学院"
	elif entry.kind == "政变表决":
		who += " 执政　·　" + str(entry.effect).get_slice("　",0)
	elif entry.kind == "前线战报":
		who += " 领军"
	elif entry.kind == "人物行动":
		who += "　·　" + str(entry.title)
	_title.text = story[1] if story[1] != "" else entry.title
	var kind: String = "" if who == "全国时事" or _title.text == entry.kind else entry.kind + "　·　"
	_source.text = "第 %d 回合　·　%s%s" % [entry.round,kind,who]
	_body.text = body_text
	_body.size.y = _body.get_minimum_size().y
	var footer_y := TEXT_TOP + maxf(72,_body.size.y)
	_page.size = Vector2(WIDTH,footer_y + FOOTER)
	_place_page()
	_actions.position = Vector2(278,footer_y + (30 if choosing else 48))
	_tip_button = _accept
	if choosing:
		var later := Button.new()
		_setup_button(later)
		_actions.add_child(later)
		_accept.text = order_options[0].label
		later.text = order_options[1].label
	else:
		_accept.text = story[3]
		_set_effects(entry.effect)
	_hint.position.y = _actions.position.y + 54 * _actions.get_child_count()
	show()
	_accept.grab_focus()
	if bell_volume > 0 and DisplayServer.get_name() != "headless":
		_bell.volume_db = linear_to_db(bell_volume/100.0) - 3.0
		_bell.play()

func _button_input(event: InputEvent, button: Button) -> void:
	# 连续两页共用同一按钮，鼠标可能并未移出。
	if event is InputEventMouseMotion:
		_show_effects(button)

func _show_effects(button: Button) -> void:
	if visible and not _dragging and (not _tip.visible or button != _tip_button):
		_tip_button = button
		if choosing_order():
			_set_effects(_order_options[button.get_index()].hint + "\n\n" + _card_effect)
		_tip.show()
		_tip.reset_size()
		_position_tip()

func _position_tip() -> void:
	if not visible or not _tip.visible:
		return
	var button := _tip_button.get_global_rect()
	if choosing_order():
		button = button.merge(_actions.get_global_rect())
	var limit := get_viewport().get_visible_rect().end - Vector2(12,12)
	var pos := Vector2(button.get_center().x + 24,button.end.y + 6)
	if pos.y + _tip.size.y > limit.y:
		# 拖到下沿时向上翻转，超长战报放在可容纳它的一侧。
		pos.y = button.position.y - _tip.size.y - 6
		if pos.y < 12:
			pos.x = button.end.x + 8 if button.end.x + 8 + _tip.size.x <= limit.x else button.position.x - _tip.size.x - 8
			pos.y = maxf(12,limit.y - _tip.size.y)
	_tip.position = Vector2(minf(pos.x,limit.x-_tip.size.x),pos.y).round()

func dismiss() -> void:
	_bell.stop()
	hide()
	_tip.hide()

func _confirm(button: Button) -> void:
	if not visible:
		return
	var choosing := choosing_order()
	hide()
	_tip.hide()
	if choosing:
		order_chosen.emit(button.get_index())
	else:
		confirmed.emit()
