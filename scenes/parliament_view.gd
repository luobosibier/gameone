extends Control
## 议会视图：绘制 21 个席位标记，按当前席位分配着色。

const Parliament := preload("res://core/parliament/parliament.gd")

const FACTION_COLORS := {
	"royalist": Color(0.12, 0.12, 0.12),
	"constitutionalist": Color(0.22, 0.45, 0.9),
	"girondin": Color(0.2, 0.68, 0.32),
	"jacobin": Color(0.85, 0.2, 0.16),
	"hebertist": Color(0.95, 0.62, 0.12),
}

var _last_redraw := 0
var _game: Node = null

func _ready() -> void:
	_game = get_tree().root.get_node_or_null("Game")

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_redraw > 500:
		_last_redraw = now
		queue_redraw()

func _draw() -> void:
	var state = _game.state if _game != null else null
	if state == null:
		return
	var seats := Parliament.allocate_seats(state)
	var total: int = 0
	for n in seats.values():
		total += int(n)
	if total <= 0:
		return
	var font: Font = ThemeDB.fallback_font
	var cols := 7
	var rows := 3
	var margin := 6.0
	var seat_w := (size.x - margin * (cols + 1)) / cols
	var seat_h := (size.y - margin * (rows + 1)) / rows
	var min_size := mini(int(seat_w), int(seat_h))
	seat_w = min_size
	seat_h = min_size
	var start_x := (size.x - (seat_w * cols + margin * (cols - 1))) / 2.0
	var start_y := (size.y - (seat_h * rows + margin * (rows - 1))) / 2.0
	var idx := 0
	for f in state.FACTION_IDS:
		var n: int = int(seats.get(f, 0))
		var c: Color = FACTION_COLORS.get(f, Color.GRAY)
		for i in range(n):
			var col := idx % cols
			var row := idx / cols
			var x := start_x + col * (seat_w + margin)
			var y := start_y + row * (seat_h + margin)
			draw_rect(Rect2(x, y, seat_w, seat_h), c)
			draw_rect(Rect2(x, y, seat_w, seat_h), Color.WHITE, false, 1.0)
			idx += 1
	var title := "议会席位（%d）" % total
	draw_string(font, Vector2(margin, 16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
