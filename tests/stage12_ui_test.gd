extends SceneTree
## 阶段 12 UI 集成测试：真实实例化 main.tscn，用「模拟点击」把整局打完。
## 目的：确保 UI 渲染路径 + 交互回调 + 会话状态机串起来不炸。

const SessionScript := preload("res://core/session.gd")

func _initialize() -> void:
	var failures: Array[String] = []

	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		print("STAGE12-UI FAIL: 无法加载 main.tscn")
		quit(1)
		return
	var ui = packed.instantiate()
	root.add_child(ui)

	ui._start_hotseat()
	if ui.session == null:
		failures.append("热座开局后 session 为空")
		_report(failures)
		return

	var steps := 0
	var rendered_frames := 0
	var kinds := {}
	while not ui.session.is_over() and steps < 6000:
		var p: Dictionary = ui.session.pending
		if p.is_empty():
			ui.session.advance()
			ui._refresh()
			steps += 1
			continue
		var kind := str(p.get("kind", ""))
		kinds[kind] = int(kinds.get(kind, 0)) + 1

		# 每次渲染后检查「行动页」确实有可点内容
		if ui._content_box.get_child_count() > 0:
			rendered_frames += 1

		match kind:
			"pick_card":
				# 交替：一半出牌、一半 PASS，覆盖两条路径
				if int(kinds[kind]) % 4 == 0:
					ui._on_pass_pressed()
				else:
					ui._on_card_pressed(0)
			"action":
				# 先试着点地图筛选，再执行第一个选项
				var hl: Array = ui._board.highlight_areas
				if not hl.is_empty() and int(kinds[kind]) % 3 == 1:
					ui._on_area_clicked(str(hl[0]))
					ui._clear_filter()
				ui._on_option_pressed(0)
			_:
				ui._on_option_pressed(0)
		steps += 1

	if not ui.session.is_over():
		failures.append("UI 驱动下对局未结束（steps=%d round=%d）" % [steps, int(ui.session.state.round)])
	if rendered_frames < 50:
		failures.append("行动页渲染次数过少：%d" % rendered_frames)
	if ui._overlay == null:
		failures.append("对局结束后未弹出结算面板")

	# 地图几何：六个地区 + 四个巴黎区都必须能生成闭合多边形
	if ui._board.get("_polys") == null:
		failures.append("地图未初始化区域多边形容器")
	for area_id in ui._board.REGION_ORDER:
		var poly: Array = ui._board._region_polygon(area_id)
		if poly.size() < 5:
			failures.append("区域多边形点数过少: " + str(area_id))
	for area_id in ui._board.DISTRICT_ORDER:
		if not (area_id in ["paris_tuileries", "paris_commune", "paris_saint_antoine", "paris_saint_germain"]):
			failures.append("巴黎区定义异常: " + str(area_id))

	print("[ui] 步数=%d 渲染=%d 决策类型=%s 胜者=%s" % [steps, rendered_frames, str(kinds), str(ui.session.winner)])
	_report(failures)

func _report(failures: Array) -> void:
	if failures.is_empty():
		print("STAGE12-UI PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE12-UI FAIL: " + f)
		quit(1)
