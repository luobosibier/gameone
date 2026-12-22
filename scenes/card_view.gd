extends PanelContainer
## 单张手牌卡面（v3.0 支持双面进化【本命卡】金边徽标与 ★唯一历史事件标识）。

signal card_pressed(index: int)
signal encyclopedia_requested(card_id: String)

var card_index := 0
var card_data: Dictionary = {}
var _style: StyleBoxFlat
var _base_bg := Color(0.145, 0.155, 0.180)

func setup(p_card: Dictionary, p_index: int, faction_color: Color, faction_name: String) -> void:
	card_data = p_card
	card_index = p_index
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 106)

	var tags: Array = card_data.get("tags", [])
	var is_home := ("home" in tags) or str(card_data.get("era", "")) == "home"
	var is_evolved := ("evolved" in tags)
	var is_once := ("once" in tags)

	_base_bg = Color(0.185, 0.165, 0.115) if is_home else Color(0.145, 0.155, 0.180)
	_style = StyleBoxFlat.new()
	_style.bg_color = _base_bg
	_style.border_color = Color(0.92, 0.76, 0.34) if is_home else faction_color
	_style.set_border_width_all(2 if is_home else 1)
	_style.border_width_left = 5 if is_home else 4
	_style.set_corner_radius_all(5)
	_style.content_margin_left = 10
	_style.content_margin_right = 10
	_style.content_margin_top = 7
	_style.content_margin_bottom = 7
	add_theme_stylebox_override("panel", _style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	add_child(vbox)

	var head := HBoxContainer.new()
	vbox.add_child(head)

	var name_label := Label.new()
	name_label.text = str(card_data.get("name", "?"))
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color", Color(0.99, 0.91, 0.68) if is_home else Color(0.93, 0.94, 0.96))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	head.add_child(name_label)

	var ap_label := Label.new()
	ap_label.text = "%d AP" % int(card_data.get("ap", 0))
	ap_label.add_theme_font_size_override("font_size", 13)
	ap_label.add_theme_color_override("font_color", Color(0.86, 0.72, 0.36))
	head.add_child(ap_label)

	var text_label := Label.new()
	text_label.text = str(card_data.get("text", ""))
	text_label.add_theme_font_size_override("font_size", 12)
	text_label.add_theme_color_override("font_color", Color(0.80, 0.78, 0.72) if is_home else Color(0.68, 0.71, 0.76))
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.custom_minimum_size = Vector2(0, 52)
	text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(text_label)

	var foot_row := HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 6)
	vbox.add_child(foot_row)

	var footer := Label.new()
	var badge := ""
	if is_home:
		badge = " ｜ 👑本命卡（后期·回手）" if is_evolved else " ｜ 👑本命卡（早期·回手）"
	elif is_once:
		badge = " ｜ ★唯一事件（触发移出）"
	footer.text = "归属：%s%s" % [faction_name, badge]
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.clip_text = true
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", faction_color.lightened(0.35))
	foot_row.add_child(footer)

	var wiki_btn := Button.new()
	wiki_btn.text = "百科"
	wiki_btn.flat = true
	wiki_btn.custom_minimum_size = Vector2(36, 20)
	wiki_btn.tooltip_text = "在革命百科中查看此卡历史背景与关联词条"
	wiki_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	wiki_btn.add_theme_font_size_override("font_size", 11)
	wiki_btn.add_theme_color_override("font_color", Color(0.86, 0.72, 0.36))
	wiki_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.70))
	wiki_btn.pressed.connect(func(): encyclopedia_requested.emit(str(card_data.get("id", ""))))
	foot_row.add_child(wiki_btn)

	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))

func _on_hover(inside: bool) -> void:
	if _style == null:
		return
	_style.bg_color = _base_bg.lightened(0.14) if inside else _base_bg

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		card_pressed.emit(card_index)
		accept_event()
