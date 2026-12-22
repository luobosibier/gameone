extends Control
## 首页。沿用纪事中的攻占巴士底狱版画和三色帽徽。
signal single
signal hotseat
signal online

const PRINT := preload("res://assets/chronicle/bast.jpg")
const GOLD := Color("#d6b779")
const PAPER := Color("#f9ecca")
const NIGHT := Color("#0c161f")
var _shade := GradientTexture2D.new()
var _menu := VBoxContainer.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0,.17,.36,.55,.8,1])
	gradient.colors = PackedColorArray([NIGHT,NIGHT,Color("#0c161fdc"),Color("#0c161f57"),Color("#0c161f14"),Color("#0c161f35")])
	_shade.gradient = gradient
	_shade.width = 1024
	_shade.height = 1
	_shade.fill_to = Vector2.RIGHT
	add_child(_menu)
	_menu.add_theme_constant_override("separation",14)
	var serif := SystemFont.new()
	serif.font_names = ["STSong","SimSun","Noto Serif CJK SC","Microsoft YaHei"]
	var title := Label.new()
	title.text = "热 月 前 夜"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font",serif)
	title.add_theme_font_size_override("font_size",76)
	title.add_theme_color_override("font_color",PAPER)
	title.add_theme_color_override("font_outline_color",PAPER)
	title.add_theme_constant_override("outline_size",2)
	_menu.add_child(title)
	var period := Label.new()
	period.text = "法 国 大 革 命　　 1789 — 1794"
	period.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	period.add_theme_font_size_override("font_size",17)
	period.add_theme_color_override("font_color",GOLD)
	_menu.add_child(period)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 34
	_menu.add_child(spacer)
	_button("单人模式").pressed.connect(single.emit)
	_button("热座模式").pressed.connect(hotseat.emit)
	_button("联机模式").pressed.connect(online.emit)
	_button("退出").pressed.connect(func(): get_tree().quit())
	resized.connect(_layout)
	_layout()

func _button(caption: String) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(354,56)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",21)
	b.add_theme_color_override("font_color",PAPER)
	b.add_theme_color_override("font_disabled_color",Color("#888e90"))
	for mode in ["normal","hover","pressed","disabled","focus"]:
		var box := StyleBoxFlat.new()
		box.set_border_width_all(1)
		box.bg_color = Color("#142634eb")
		box.border_color = Color("#b39662")
		if mode == "hover" or mode == "pressed":
			box.bg_color = Color("#72372b") if mode == "hover" else Color("#4a261f")
			box.border_color = PAPER
		elif mode == "disabled":
			box.bg_color = Color("#101b22aa")
			box.border_color = Color("#45505a")
		elif mode == "focus":
			box.draw_center = false
			box.border_color = PAPER
		b.add_theme_stylebox_override(mode,box)
	_menu.add_child(b)
	return b

func _layout() -> void:
	_menu.size = _menu.get_combined_minimum_size()
	_menu.position = (size * Vector2(.255,.53) - _menu.size/2).round()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
	var source := Rect2(16,14,928,690)
	var dim := source.size * maxf(size.y/source.size.y, size.x*.835/source.size.x)
	draw_texture_rect_region(PRINT,Rect2(Vector2(size.x-dim.x,(size.y-dim.y)*.66),dim),source)
	draw_texture_rect(_shade,Rect2(Vector2.ZERO,size),false)
	draw_rect(Rect2(Vector2(15,15),size-Vector2(30,30)),Color(GOLD,.55),false,1)
	var p := Vector2(_menu.get_rect().get_center().x,_menu.position.y-42)
	for signum in [-1,1]:
		draw_line(p+Vector2(signum*36,0),p+Vector2(signum*174,0),Color(GOLD,.7))
		draw_circle(p+Vector2(signum*174,0),2.5,GOLD)
	draw_circle(p,24,GOLD,true,-1,true)
	draw_circle(p,22,Color("#942e24"),true,-1,true)
	draw_circle(p,16,PAPER,true,-1,true)
	draw_circle(p,10,Color("#22496b"),true,-1,true)
	for i in range(32):
		var v := Vector2.RIGHT.rotated(TAU*i/32)
		draw_line(p+v*4,p+v*22,Color(NIGHT,.3),1,true)
	draw_circle(p,4,GOLD,true,-1,true)
