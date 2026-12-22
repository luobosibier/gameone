extends Control
## 版画在纸页内等比显示。子午线示意图与主地图共用 Lambert-93 坐标。
const France := preload("res://scenes/maps/france_1789.gd")
const RELIEF := preload("res://assets/maps/relief.jpg")
const PICTURES := {
	"louis":[preload("res://assets/portraits/louis.jpg"), "路易十六"],
	"lafayette":[preload("res://assets/portraits/lafayette.png"), "拉法耶特"],
	"brissot":[preload("res://assets/portraits/brissot.jpg"), "雅克-皮埃尔·布里索"],
	"robes":[preload("res://assets/portraits/robes.jpg"), "罗伯斯庇尔"],
	"hebert":[preload("res://assets/portraits/hebert.jpg"), "雅克-勒内·埃贝尔"],
	"bast":[preload("res://assets/chronicle/bast.jpg"), "攻占巴士底狱　·　1789"],
	"jeu":[preload("res://assets/chronicle/jeu.jpg"), "网球场宣誓　·　1789"],
	"valmy":[preload("res://assets/chronicle/valmy.jpg"), "瓦尔密战役　·　1792"],
	"fete":[preload("res://assets/chronicle/fete.jpg"), "全国结盟节　·　1790"],
	"marche":[preload("res://assets/chronicle/marche.jpg"), "妇女向凡尔赛进军　·　1789"],
	"assignat":[preload("res://assets/chronicle/assignat.jpg"), "五十里弗尔指券　·　1792"],
	"par":[preload("res://assets/chronicle/par.jpg"), "巴黎　·　马术厅议场"],
	"science":[preload("res://assets/chronicle/science.jpg"), "拉瓦锡夫妇　·　1788"],
	"paris":[preload("res://assets/maps/paris_1790.jpg"), "巴黎四十八区　·　1790"]
}
const INK := Color("#5c3c24")
const SEAL := Color("#8c3426")
const GOLD := Color("#b38c53")
const PAPER := Color("#f7edcd")
var plate := ""

func _draw() -> void:
	if plate == "":
		return
	_draw_binding()
	# 左下附图略微倾斜。地图的文字保持水平，方便阅读城市名称。
	var is_map := plate in ["meridian","france"]
	var center := Vector2(139,size.y-130)
	var caption := "法国省界　·　1789"
	var dim := Vector2(230,172)
	var tex: Texture2D
	if not is_map:
		tex = PICTURES[plate][0]
		caption = PICTURES[plate][1]
		var ratio := minf(dim.x/tex.get_width(),dim.y/tex.get_height())
		dim = (tex.get_size()*ratio).round()
		draw_set_transform(center,deg_to_rad(-2.5))
		center = Vector2.ZERO
	elif plate == "meridian":
		caption = "巴黎子午线测量　·　1792—1798"
	var image := Rect2((center-dim/2).round(),dim)
	var card := image.grow(5)
	card.size.y += 19
	for i in [5,3,1]:
		draw_rect(Rect2(card.position+Vector2(2,3),card.size).grow(i),Color(INK,.14))
	draw_rect(card,Color("#f6e6bd"))
	draw_rect(card,INK,false,1.2)
	if is_map:
		_map(image)
	else:
		draw_texture_rect(tex,image,false,Color("#fff3d9"))
	draw_rect(image,INK,false,1.5)
	draw_string(ThemeDB.fallback_font,Vector2(card.position.x,card.end.y-6),caption,HORIZONTAL_ALIGNMENT_CENTER,card.size.x,12,INK)
	draw_set_transform(Vector2.ZERO)

func _draw_binding() -> void:
	var mid := size.x/2
	for inset in [7,10]:
		draw_rect(Rect2(Vector2.ONE*inset,size-Vector2.ONE*inset*2),Color(INK,.67),false,1)
	for x in [14,size.x-14]:
		for y in [14,size.y-14]:
			draw_circle(Vector2(x,y),2.2,GOLD,true,-1,true)
	for x in [36,size.x-135]:
		draw_line(Vector2(x,77),Vector2(x+99,77),Color(INK,.52))
	# 顶部金属压条与法国三色帽徽
	draw_rect(Rect2(0,-5,size.x,9),Color("#38372d"))
	draw_line(Vector2(1,-4),Vector2(size.x-1,-4),Color("#807154"))
	draw_line(Vector2(0,4),Vector2(size.x,4),Color("#22160e"),2)
	var origin := Vector2(mid,3)
	for side in [-1,1]:
		var end := origin + Vector2(54*side,0)
		draw_line(origin,end,Color("#2d2d25"),12)
		draw_line(origin+Vector2.UP*4,end+Vector2.UP*4,GOLD,1)
		for i in range(5):
			var p := origin+Vector2(side*(35+4*i),0)
			draw_line(p+Vector2.UP*3,p+Vector2.DOWN*4,Color("#88734e"),1.5)
	draw_circle(origin+Vector2.DOWN*2,23,Color(INK,.4),true,-1,true)
	draw_circle(origin,22,Color("#30281b"),true,-1,true)
	draw_circle(origin,20,GOLD,true,-1,true)
	draw_circle(origin,18,SEAL,true,-1,true)
	draw_circle(origin,13,PAPER,true,-1,true)
	draw_circle(origin,9,Color("#2e465e"),true,-1,true)
	for i in range(32):
		var v := Vector2.RIGHT.rotated(TAU*i/32)
		draw_line(origin+v*5,origin+v*19,Color(INK,.32),1,true)
	draw_circle(origin,4,GOLD,true,-1,true)
	draw_circle(origin+Vector2(-1,-1),1.5,PAPER,true,-1,true)

func _map(rect: Rect2) -> void:
	var s := rect.size.y / 1260.0
	var offset := rect.get_center() - Vector2(665,552) * s
	var view := Transform2D(0,Vector2.ONE * s,0,offset)
	var source := Rect2((((rect.position - offset) / s) - Vector2(-550,-180)) * 1.5, rect.size / s * 1.5)
	draw_texture_rect_region(RELIEF,rect,source,Color("#fff4d4"))
	draw_rect(rect,Color("#ac7c3b24"))
	for pts in France.REGIONS.values():
		var poly := view * PackedVector2Array(pts)
		poly.append(poly[0])
		draw_polyline(poly, Color("#2c1d1380"), 1.2, true)
	for line in France.RIVERS:
		draw_polyline(view * PackedVector2Array(line),Color("#214856a8"),1,true)
	if plate != "meridian":
		return
	var cities := [Vector2(656,15),Vector2(652,259),Vector2(666,759),Vector2(630,1089)]
	var names := ["敦刻尔克","巴黎","罗德兹","巴塞罗那"]
	for i in range(3):
		var a: Vector2 = view * cities[i]
		var b: Vector2 = view * cities[i+1]
		draw_line(a,b,PAPER,4,true)
		draw_line(a,b,SEAL if i<2 else Color("#133e62"),2.5,true)
	for i in range(4):
		var p: Vector2 = view * cities[i]
		draw_circle(p,4,INK,true,-1,true)
		draw_circle(p,2,PAPER,true,-1,true)
		_map_label(names[i],p+Vector2(7,4),Color("#152d31"))
	_map_label("德朗布尔 · 北段",view*Vector2(656,470)-Vector2(99,-3),SEAL)
	_map_label("梅尚 · 南段",view*Vector2(630,927)-Vector2(87,-3),Color("#133e62"))

func _map_label(txt: String, p: Vector2, color: Color) -> void:
	var width := ThemeDB.fallback_font.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
	draw_rect(Rect2(p.round()-Vector2(3,12),Vector2(width+6,16)),Color(PAPER,.94))
	draw_string(ThemeDB.fallback_font,p.round(),txt,HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)
