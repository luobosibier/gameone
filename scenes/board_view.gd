extends Control
## 正式地图视图：按法国真实轮廓绘制六边形版图，右下角方形内嵌巴黎城区图。
##
## 几何做法：整条国境线是一条共享折线（COAST），六个区域各自取一段海岸/边境
## + 与中部共享的五边形边，因此相邻区域严格共边、不会出现缝隙。
## 坐标全部归一化（x 向东、y 向南，0..1），绘制时统一映射并允许轻微横向拉伸（≤1.15）
## 以更充分地利用宽屏空间。

signal area_clicked(area_id: String)

const AreaControl := preload("res://core/area_control.gd")

const FACTION_COLORS := {
	"royalist": Color(0.64, 0.60, 0.54),
	"constitutionalist": Color(0.28, 0.52, 0.95),
	"girondin": Color(0.24, 0.72, 0.38),
	"jacobin": Color(0.88, 0.24, 0.20),
	"hebertist": Color(0.97, 0.66, 0.16),
}
const FACTION_SHORT := {
	"royalist": "王", "constitutionalist": "宪", "girondin": "吉",
	"jacobin": "雅", "hebertist": "埃",
}

const BG := Color(0.072, 0.082, 0.102)
const SEA := Color(0.080, 0.100, 0.128)
const LAND := Color(0.152, 0.168, 0.190)
const LAND_DIM := Color(0.128, 0.140, 0.160)
const BORDER := Color(0.40, 0.43, 0.48)
const GOLD := Color(0.86, 0.72, 0.36)
const TEXT := Color(0.92, 0.93, 0.95)
const TEXT_DIM := Color(0.62, 0.66, 0.72)
const RIVER := Color(0.28, 0.46, 0.68)

# ---------------- 国境线（顺时针，自敦刻尔克起） ----------------
const COAST := [
	Vector2(0.620, 0.030),  # 0  敦刻尔克
	Vector2(0.550, 0.062),  # 1  加来
	Vector2(0.470, 0.095),  # 2  布洛涅
	Vector2(0.400, 0.135),  # 3  迪耶普
	Vector2(0.380, 0.200),  # 4  勒阿弗尔
	Vector2(0.310, 0.140),  # 5  科唐坦（瑟堡）
	Vector2(0.225, 0.245),  # 6  圣马洛
	Vector2(0.160, 0.275),  # 7  北布列塔尼
	Vector2(0.065, 0.315),  # 8  布列斯特
	Vector2(0.090, 0.380),  # 9  南布列塔尼
	Vector2(0.145, 0.440),  # 10 洛里昂
	Vector2(0.205, 0.470),  # 11 南特
	Vector2(0.205, 0.550),  # 12 拉罗谢尔
	Vector2(0.225, 0.650),  # 13 波尔多
	Vector2(0.220, 0.760),  # 14 比亚里茨
	Vector2(0.330, 0.820),  # 15 西比利牛斯
	Vector2(0.470, 0.845),  # 16 中比利牛斯
	Vector2(0.520, 0.830),  # 17 佩皮尼昂
	Vector2(0.620, 0.750),  # 18 蒙彼利埃
	Vector2(0.700, 0.700),  # 19 马赛
	Vector2(0.760, 0.670),  # 20 土伦
	Vector2(0.830, 0.615),  # 21 尼斯
	Vector2(0.880, 0.550),  # 22 南阿尔卑斯
	Vector2(0.860, 0.470),  # 23 北阿尔卑斯
	Vector2(0.780, 0.400),  # 24 日内瓦
	Vector2(0.800, 0.350),  # 25 汝拉
	Vector2(0.830, 0.310),  # 26 巴塞尔
	Vector2(0.850, 0.250),  # 27 斯特拉斯堡
	Vector2(0.800, 0.180),  # 28 洛林
	Vector2(0.720, 0.120),  # 29 卢森堡
	Vector2(0.660, 0.080),  # 30 阿登
]

# 中部五边形（相邻两区的交点，由五个区域共享）
const V_NW := Vector2(0.380, 0.300)
const V_NE := Vector2(0.650, 0.290)
const V_E := Vector2(0.700, 0.520)
const V_S := Vector2(0.520, 0.690)
const V_W := Vector2(0.310, 0.520)

const REGION_ORDER := ["north", "east", "southeast", "southwest", "west", "center"]
const DISTRICT_ORDER := ["paris_tuileries", "paris_commune", "paris_saint_antoine", "paris_saint_germain"]

var state = null
var highlight_areas: Array = []
var _polys: Dictionary = {}
var _hover := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

func setup(p_state) -> void:
	state = p_state
	queue_redraw()

func set_highlight(areas: Array) -> void:
	highlight_areas = areas.duplicate()
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		if _hover != "":
			_hover = ""
			queue_redraw()

func _process(_delta: float) -> void:
	var mp := get_local_mouse_position()
	var hit := ""
	for area_id in _polys.keys():
		if Geometry2D.is_point_in_polygon(mp, _polys[area_id]):
			hit = str(area_id)
			break
	if hit != _hover:
		_hover = hit
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = event.position
		for area_id in _polys.keys():
			if Geometry2D.is_point_in_polygon(pos, _polys[area_id]):
				area_clicked.emit(str(area_id))
				accept_event()
				return

# =====================================================================
# 绘制
# =====================================================================
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	var font: Font = ThemeDB.fallback_font
	_polys = {}

	var w: float = size.x
	var h: float = size.y
	var paris_h: float = clampf(h * 0.30, 210.0, 268.0)
	var map_h: float = h - paris_h - 18.0

	# 归一化 -> 屏幕：等比 + 允许最多 1.15 倍横向拉伸
	var bmin := Vector2(0.055, 0.020)
	var bmax := Vector2(0.895, 0.860)
	var base: float = minf((w - 20.0) / (bmax.x - bmin.x), (map_h - 14.0) / (bmax.y - bmin.y))
	var sx: float = minf(base * 1.15, (w - 20.0) / (bmax.x - bmin.x))
	var sy: float = base
	var off := Vector2(
		(w - (bmax.x - bmin.x) * sx) * 0.5 - bmin.x * sx,
		8.0 - bmin.y * sy
	)

	var to_screen := func(p: Vector2) -> Vector2:
		return Vector2(p.x * sx + off.x, p.y * sy + off.y)

	# 海面 + 国土轮廓铺底
	draw_rect(Rect2(0, 0, w, map_h + 10.0), SEA)
	var coast_screen := PackedVector2Array()
	for p in COAST:
		coast_screen.append(to_screen.call(p))
	draw_colored_polygon(coast_screen, LAND_DIM)
	var outline := coast_screen.duplicate()
	outline.append(coast_screen[0])
	draw_polyline(outline, Color(0.46, 0.50, 0.56, 0.8), 2.0, true)

	# 六个区域
	for area_id in REGION_ORDER:
		var screen := PackedVector2Array()
		for p in _region_polygon(area_id):
			screen.append(to_screen.call(p))
		_polys[area_id] = screen
		_draw_region(font, screen, area_id, false)

	# 巴黎内嵌
	_draw_paris(font, Rect2(4.0, map_h + 10.0, w - 8.0, paris_h))

	# 图例（左上角海面）
	_draw_legend(font, Vector2(14.0, 26.0))

func _region_polygon(area_id: String) -> Array:
	match area_id:
		"north":
			return [COAST[5], COAST[4], COAST[3], COAST[2], COAST[1], COAST[0], COAST[30], V_NE, V_NW]
		"west":
			return [COAST[5], COAST[6], COAST[7], COAST[8], COAST[9], COAST[10], COAST[11], V_W, V_NW]
		"southwest":
			return [COAST[11], COAST[12], COAST[13], COAST[14], COAST[15], COAST[16], COAST[17], V_S, V_W]
		"southeast":
			return [COAST[17], COAST[18], COAST[19], COAST[20], COAST[21], COAST[22], COAST[23], V_E, V_S]
		"east":
			return [COAST[23], COAST[24], COAST[25], COAST[26], COAST[27], COAST[28], COAST[29], COAST[30], V_NE, V_E]
		"center":
			return [V_NW, V_NE, V_E, V_S, V_W]
	return []

func _centroid(poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / float(maxi(1, poly.size()))

func _draw_region(font: Font, poly: PackedVector2Array, area_id: String, small: bool) -> void:
	var controller := ""
	if state != null:
		controller = AreaControl.control_of(state, area_id)
	var is_hover: bool = _hover == area_id
	var is_valid: bool = area_id in highlight_areas

	draw_colored_polygon(poly, LAND)
	if is_valid and highlight_areas.size() <= 6:
		draw_colored_polygon(poly, Color(GOLD.r, GOLD.g, GOLD.b, 0.10))
	if is_hover:
		draw_colored_polygon(poly, Color(1, 1, 1, 0.07))

	var border := BORDER
	var bw := 1.6
	if controller != "":
		border = FACTION_COLORS[controller]
		bw = 3.2
	if is_valid:
		border = GOLD
		bw = 3.2
	var closed := poly.duplicate()
	closed.append(poly[0])
	draw_polyline(closed, border, bw, true)

	var c := _centroid(poly)
	var name: String = ""
	var meta: String = ""
	if state != null:
		if state.REGIONS.has(area_id):
			name = str(state.REGIONS[area_id]["name"])
			meta = "价值 %d · 安定 %d" % [state.area_value(area_id), state.area_stable(area_id)]
		else:
			name = str(state.DISTRICTS[area_id]["name"])
			meta = "安定 %d" % state.area_stable(area_id)
	else:
		name = str({"north": "北部", "east": "东部", "southeast": "东南", "southwest": "西南", "west": "西部", "center": "中部"}.get(area_id, area_id))

	draw_string(font, c + Vector2(-70, -2), name, HORIZONTAL_ALIGNMENT_CENTER, 140, 20 if not small else 12, TEXT)
	if not small:
		draw_string(font, c + Vector2(-70, 18), meta, HORIZONTAL_ALIGNMENT_CENTER, 140, 12, TEXT_DIM)

	if state == null:
		return

	var chips: Array = []
	for f in state.FACTION_IDS:
		var n: int = state.influence_in(area_id, f)
		if n > 0:
			chips.append({"f": f, "n": n})
	if chips.is_empty():
		return
	var r := 13.0 if not small else 8.0
	var gap := 6.0 if not small else 4.0
	var total := 0.0
	for ch in chips:
		total += r * 2.0 + gap
	total -= gap
	var cx := c.x - total * 0.5 + r
	var cy := c.y + (32.0 if not small else 17.0)
	for ch in chips:
		var col: Color = FACTION_COLORS[str(ch["f"])]
		draw_circle(Vector2(cx, cy), r, col)
		draw_arc(Vector2(cx, cy), r, 0.0, TAU, 24, Color(0, 0, 0, 0.55), 1.4)
		draw_string(font, Vector2(cx - r, cy + (5.0 if not small else 3.5)), str(ch["n"]), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 13 if not small else 9, Color.WHITE)
		cx += r * 2.0 + gap

func _draw_paris(font: Font, rect: Rect2) -> void:
	draw_rect(rect, Color(0.112, 0.122, 0.142))
	draw_rect(rect, Color(0.34, 0.37, 0.42), false, 1.2)

	var majority := ""
	if state != null:
		majority = AreaControl.paris_majority_holder(state)
	var head := "巴黎"
	if majority != "" and state != null:
		head += "　多数：%s" % str(state.FACTION_NAMES.get(majority, majority))
	draw_string(font, rect.position + Vector2(14, 24), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD if majority != "" else TEXT)
	draw_string(font, rect.position + Vector2(rect.size.x - 268, 24), "控制 ≥2 区且严格最多 → 记分 +3", HORIZONTAL_ALIGNMENT_RIGHT, 256, 12, TEXT_DIM)

	# 左侧方形城区图，右侧文字说明
	var pad_top := 34.0
	var side: float = minf(rect.size.y - pad_top - 8.0, 224.0)
	var origin := rect.position + Vector2(14, pad_top)
	var city := Rect2(origin, Vector2(side, side))

	var quads := {
		"paris_tuileries": [Vector2(0.02, 0.04), Vector2(0.49, 0.10), Vector2(0.49, 0.47), Vector2(0.02, 0.41)],
		"paris_commune": [Vector2(0.49, 0.10), Vector2(0.98, 0.02), Vector2(0.98, 0.41), Vector2(0.49, 0.47)],
		"paris_saint_germain": [Vector2(0.02, 0.41), Vector2(0.49, 0.47), Vector2(0.49, 0.96), Vector2(0.02, 0.88)],
		"paris_saint_antoine": [Vector2(0.49, 0.47), Vector2(0.98, 0.41), Vector2(0.98, 0.92), Vector2(0.49, 0.96)],
	}
	# 塞纳河（横向穿过四个区）
	var river := PackedVector2Array()
	for rp in [Vector2(-0.02, 0.44), Vector2(0.49, 0.455), Vector2(1.02, 0.39)]:
		river.append(city.position + Vector2(rp.x * city.size.x, rp.y * city.size.y))

	for area_id in DISTRICT_ORDER:
		var screen := PackedVector2Array()
		for p in quads[area_id]:
			screen.append(city.position + Vector2(p.x * city.size.x, p.y * city.size.y))
		_polys[area_id] = screen
		_draw_region(font, screen, area_id, true)
	draw_polyline(river, RIVER, 7.0, true)

	# 右侧说明
	var tx := city.end.x + 22.0
	var ty := origin.y + 18.0
	if state != null:
		draw_string(font, Vector2(tx, ty), "各区控制", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT_DIM)
		ty += 24.0
		for area_id in DISTRICT_ORDER:
			var ctl := AreaControl.control_of(state, area_id)
			var nm := str(state.DISTRICTS[area_id]["name"])
			var who := "争夺中"
			var col := TEXT_DIM
			if ctl != "":
				who = str(state.FACTION_NAMES.get(ctl, ctl))
				col = FACTION_COLORS[ctl].lightened(0.35)
			draw_string(font, Vector2(tx, ty), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT_DIM)
			draw_string(font, Vector2(tx + 116, ty), who, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
			ty += 20.0

func _draw_legend(font: Font, pos: Vector2) -> void:
	var x := pos.x
	for f in ["royalist", "constitutionalist", "girondin", "jacobin", "hebertist"]:
		draw_circle(Vector2(x + 6, pos.y - 4), 6.0, FACTION_COLORS[f])
		var label: String = str({"royalist": "王党", "constitutionalist": "立宪", "girondin": "吉伦特", "jacobin": "雅各宾", "hebertist": "埃贝尔"}.get(f, f))
		draw_string(font, Vector2(x + 17, pos.y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT_DIM)
		x += 88.0
