extends Control
## 主图用 Lambert-93 投影。所有点击与标注共用同一个视图变换。
signal area_clicked(area_id: String)

const AreaControl := preload("res://core/area_control.gd")
const France := preload("res://scenes/maps/france_1789.gd")
const Paris := preload("res://scenes/maps/paris_1790.gd")
const RELIEF := preload("res://assets/maps/relief.jpg")
const REGION_ORDER := ["north", "east", "southeast", "southwest", "west", "center"]
const DISTRICT_ORDER := ["paris_tuileries", "paris_commune", "paris_saint_antoine", "paris_saint_germain"]
const INK := Color("#12232b")
const PAPER := Color("#fff0c9")
const GOLD := Color("#e2bc72")
const FACTION_COLORS := {
	"royalist": Color("#c2b5a2"), "constitutionalist": Color("#6198f2"),
	"girondin": Color("#57c987"), "jacobin": Color("#f26a57"), "hebertist": Color("#f2b445")
}
const CENTERS := {
	"north": Vector2(652,150), "east": Vector2(900,414), "west": Vector2(403,350),
	"center": Vector2(647,517), "southwest": Vector2(495,747), "southeast": Vector2(838,687),
	"paris_tuileries": Vector2(417,340), "paris_commune": Vector2(735,310),
	"paris_saint_antoine": Vector2(979,468), "paris_saint_germain": Vector2(579,700)
}
const CITIES := {
	"巴黎": Vector2(652,259), "里昂": Vector2(842,601), "波尔多": Vector2(417,698),
	"马赛": Vector2(892,873), "里尔": Vector2(704,61), "南特": Vector2(356,430),
	"斯特拉斯堡": Vector2(1050,278), "图卢兹": Vector2(574,841), "布雷斯特": Vector2(146,283)
}
const TERRAIN := Rect2(-550, -180, 2350, 1400)
var state = null
var highlight_areas: Array = []
var _polys := {}
var _extra: Array = []
var _holes: Array = []
var _hover := ""
var _inset: Rect2
var _expanded := true
var _large_paris := false
const PLAN := preload("res://assets/maps/paris_1790.jpg")
var _view := Transform2D.IDENTITY
var _zoom := 1.0
var _pan := Vector2.ZERO
var _dragging := false
var drawer_width := 0.0:
	set(value):
		drawer_width = value
		queue_redraw()

func _map_center() -> Vector2:
	# 预留巴黎小图右侧的空隙，使菜单展开时仍可点选东部与科西嘉。
	if drawer_width > 0:
		return Vector2((size.x - drawer_width + 160) * 0.5, size.y * 0.5)
	return size * 0.5


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)

func setup(p_state) -> void:
	state = p_state
	_expanded = true
	reset_view()

func reset_view() -> void:
	_pan = Vector2.ZERO
	_large_paris = false
	_zoom = 1.0
	_clear_hover()
	queue_redraw()

func set_highlight(areas: Array) -> void:
	highlight_areas = areas
	queue_redraw()

func _region_polygon(id: String) -> Array:
	return France.REGIONS[id]

func _clear_hover() -> void:
	_hover = ""
	_dragging = false
	tooltip_text = ""
	queue_redraw()

func _hit(point: Vector2) -> String:
	if _inset.has_point(point):
		for id in DISTRICT_ORDER:
			if _polys.has(id) and Geometry2D.is_point_in_polygon(point, _polys[id]):
				return id
		return ""
	for hole in _holes:
		if Geometry2D.is_point_in_polygon(point, hole):
			return ""
	for island in _extra:
		if Geometry2D.is_point_in_polygon(point, island[1]):
			return island[0]
	for id in REGION_ORDER:
		if _polys.has(id) and Geometry2D.is_point_in_polygon(point, _polys[id]):
			return id
	return ""

func _gui_input(event: InputEvent) -> void:
	if state == null:
		return
	if event is InputEventMouseMotion:
		if _dragging and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_pan += event.relative
			queue_redraw()
			return
		var id := _hit(event.position)
		if id != _hover:
			_hover = id
			tooltip_text = _describe(id) if id != "" else ""
			queue_redraw()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = event.pressed
		if not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _inset.has_point(event.position) and event.position.y < _inset.position.y + 38:
				if _expanded and event.position.x < _inset.end.x - 56:
					_large_paris = not _large_paris
				else:
					_expanded = not _expanded
					_large_paris = false
				_clear_hover()
				return
			var id := _hit(event.position)
			if id != "":
				area_clicked.emit(id)
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var old := _zoom
			_zoom = clampf(_zoom * (1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15), 1.0, 3.4)
			_pan += (event.position - _map_center() - _pan) * (1.0 - _zoom / old)
			if _zoom == 1.0:
				_pan = Vector2.ZERO
			_clear_hover()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			reset_view()

func _describe(id: String) -> String:
	var info: Dictionary = state.REGIONS.get(id, state.DISTRICTS.get(id))
	var owner := AreaControl.control_of(state, id)
	var desc := "%s　控制方 %s　安定 %d" % [info.name, state.FACTION_NAMES.get(owner, "无"), state.area_stable(id)]
	if id in REGION_ORDER:
		desc += "　价值 %d" % state.area_value(id)
	for f in state.FACTION_IDS:
		var n: int = state.influence_in(id, f)
		if n > 0:
			desc += "\n%s　%d" % [state.FACTION_NAMES[f], n]
	return desc

func _draw() -> void:
	_polys.clear()
	_holes.clear()
	_extra.clear()
	var s := minf((size.y - 160) / 1070.0, (size.x - 330) / 1120.0)
	if drawer_width > 0:
		s = minf(s, (size.x - drawer_width - _map_center().x - 17) / 620.0)
	s *= _zoom
	var origin := _map_center() - Vector2(625, 538) * s
	var low := size - Vector2(drawer_width, 0) - TERRAIN.end * s - origin
	var high := -TERRAIN.position * s - origin
	_pan = _pan.clamp(low.min(Vector2.ZERO), high.max(Vector2.ZERO))
	_view = Transform2D(0, Vector2.ONE * s, 0, origin + _pan)
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	draw_texture_rect(RELIEF, _view * TERRAIN, false)
	if state == null:
		draw_rect(Rect2(Vector2.ZERO, size), Color(INK, 0.42))
		return
	for id in REGION_ORDER:
		_polys[id] = _view * PackedVector2Array(_region_polygon(id))
		_paint(id, _polys[id])
		for points in France.ISLANDS.get(id, []):
			var poly: PackedVector2Array = _view * PackedVector2Array(points)
			_extra.append([id, poly])
			_paint(id, poly)
	for points in France.ENCLAVES:
		var hole := _view * PackedVector2Array(points)
		_holes.append(hole)
		draw_colored_polygon(hole, Color(INK, 0.55))
		_outline(hole, PAPER, 1)
	for line in France.RIVERS:
		draw_polyline(_view * PackedVector2Array(line), Color("#326981cf"), 1.3 * sqrt(_zoom), true)
	_text("大　西　洋", _view * Vector2(85, 560), 24, Color("#a7ced6"))
	_text("地　中　海", _view * Vector2(947, 1006), 19, Color("#a7ced6"))
	_text("英 吉 利 海 峡", _view * Vector2(301, 83), 15, Color("#a7ced6"))
	_text("瑞 士 邦 联", _view * Vector2(1134, 482), 16, Color("#d3d1bc"))
	_text("奥 属 尼 德 兰", _view * Vector2(862, 74), 16, Color("#d3d1bc"))
	_text("西 班 牙", _view * Vector2(374, 1000), 18, Color("#d3d1bc"))
	if drawer_width == 0:
		_text("神 圣 罗 马 帝 国", _view * Vector2(1300, 238), 19, Color("#d3d1bc"))
		_text("科西嘉", _view * Vector2(1284, 963), 13, PAPER)
	for city in CITIES:
		var pos: Vector2 = _view * CITIES[city]
		var capital: bool = city == "巴黎"
		draw_circle(pos, 7 if capital else 4, INK, true, -1, true)
		draw_circle(pos, 5 if capital else 2.5, GOLD if capital else PAPER, true, -1, true)
		_text(city, pos + Vector2(31 if capital else 27, 0), 17 if capital else 12, PAPER)
	for id in REGION_ORDER:
		_marker(id, _view * CENTERS[id], false)
	_draw_paris()

func _outline(poly: PackedVector2Array, color: Color, width: float) -> void:
	var loop := poly.duplicate()
	loop.append(poly[0])
	draw_polyline(loop, color, width, true)

func _paint(id: String, poly: PackedVector2Array, local := false) -> void:
	var owner := AreaControl.control_of(state, id)
	var tint: Color = FACTION_COLORS.get(owner, Color("#c2ac82"))
	if local:
		draw_colored_polygon(poly, Color("#7b61352a"))
	if owner != "":
		draw_colored_polygon(poly, Color(tint, 0.38 if local else 0.24))
	if _hover == id:
		draw_colored_polygon(poly, Color(PAPER, 0.28))
	var edge := Color("#fbd884") if id in highlight_areas else Color("#e1d3afbe")
	_outline(poly, Color(INK, 0.8), 3.5 if local else 4)
	_outline(poly, Color.WHITE if id == _hover else edge, 2.2 if id in highlight_areas else 1.25)

func _text(txt: String, pos: Vector2, px: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var p := (pos + Vector2(-90, (font.get_ascent(px) - font.get_descent(px)) * 0.5)).round()
	draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_CENTER, 180, px, 5, Color(INK, 0.92))
	draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_CENTER, 180, px, color)

func _marker(id: String, pos: Vector2, local: bool) -> void:
	var info: Dictionary = state.REGIONS.get(id, state.DISTRICTS.get(id))
	var owner := AreaControl.control_of(state, id)
	var color: Color = FACTION_COLORS.get(owner, PAPER)
	_text(info.name, pos - Vector2(0, 9), 14 if local else 22, Color.WHITE if _hover == id else PAPER)
	var present := []
	for f in state.FACTION_IDS:
		if state.influence_in(id, f) > 0:
			present.append(f)
	var spacing := 17 if local else 22
	var y := 12 if local else 18
	var w := maxi(1, present.size()) * spacing + 8
	var box := Rect2(pos + Vector2(-w * 0.5, y - spacing * 0.5 - 3), Vector2(w, spacing + 6))
	draw_rect(box, Color(INK, 0.94))
	draw_rect(box, color, false, 1.5)
	if present.is_empty():
		_text("–", pos + Vector2(0, y), 12, PAPER)
	for i in range(present.size()):
		var f: String = present[i]
		var p := pos + Vector2((i - (present.size() - 1) * 0.5) * spacing, y)
		draw_circle(p, spacing * 0.44, FACTION_COLORS[f], true, -1, true)
		draw_string(ThemeDB.fallback_font, (p + Vector2(-12, 5)).round(), str(state.influence_in(id, f)), HORIZONTAL_ALIGNMENT_CENTER, 24, 12 if local else 14, Color.BLACK)

func _draw_paris() -> void:
	var w := 826 if _large_paris else 350
	var h := 657 if _large_paris else (309 if _expanded else 38)
	_inset = Rect2(19, size.y - 82 - h, w, h)
	var corner := _inset.position
	draw_rect(_inset, Color("#142730fa"))
	draw_rect(_inset, GOLD, false, 1.5)
	var holder := AreaControl.paris_majority_holder(state)
	_text("巴黎  1790", corner + Vector2(61,19), 17, GOLD)
	_text("多数 " + str(state.FACTION_NAMES.get(holder, "无")), corner + Vector2(171,19), 14, PAPER)
	if _expanded:
		_text("缩小" if _large_paris else "放大", corner + Vector2(w - 83,19), 14, GOLD)
	_text("−" if _expanded else "+", corner + Vector2(w - 26,18), 22, GOLD)
	if not _expanded:
		return
	# 原图的内框范围与四个交互多边形共享像素坐标。
	var src := Rect2(105, 105, 1086, 811)
	var dest := Rect2(corner + Vector2(6,38), Vector2(w - 12, h - 44))
	var scale_xy := dest.size / src.size
	var view := Transform2D(0, scale_xy, 0, dest.position - src.position * scale_xy)
	draw_texture_rect_region(PLAN, dest, src)
	for id in DISTRICT_ORDER:
		_polys[id] = view * PackedVector2Array(Paris.DISTRICTS[id])
		_paint(id, _polys[id], true)
	draw_polyline(view * PackedVector2Array(Paris.SEINE), Color("#39778dbb"), 7 if _large_paris else 3.5, true)
	for id in DISTRICT_ORDER:
		_marker(id, view * CENTERS[id], not _large_paris)
