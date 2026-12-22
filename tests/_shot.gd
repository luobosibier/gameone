extends SceneTree
## 开发工具：真实渲染一帧并保存 PNG，用于人工检查 UI 布局。
## 用法（不要加 --headless，否则没有渲染结果）：
##   godot --path . --script res://tests/_shot.gd
## 环境变量：
##   SHOT_FACTION=派系id   直接开局并推进到该派系的「行动」决策
##   SHOT_MODE=start      只截开局面板
##   SHOT_TAB=0..4        截图前打开对应菜单（0 行动 / 1 局势 / 2 手牌 / 3 日志 / 4 规则）

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var ui = packed.instantiate()
	ui.show_chronicle = false
	root.add_child(ui)

	var mode := OS.get_environment("SHOT_MODE")
	if mode == "start":
		await process_frame
		var setup := OS.get_environment("SHOT_SETUP")
		if setup in ["single","hotseat_hidden"]:
			ui._open_setup(setup)
		for i in range(20):
			await process_frame
		_save(ui, "user_start")
		return

	if mode == "handoff":
		var pc := int(OS.get_environment("SHOT_PLAYERS")) if OS.get_environment("SHOT_PLAYERS") != "" else 4
		ui._start_config("hotseat_hidden", pc, "0")
		for i in range(25):
			await process_frame
		_save(ui, "handoff")
		return

	var faction := OS.get_environment("SHOT_FACTION")
	if faction == "":
		faction = "jacobin"
	ui._start_single(faction)

	# 推进到玩家第一次「行动」决策，这样截图能看到选项列表与地图高亮
	var guard := 0
	while not ui.session.is_over() and guard < 60:
		var p: Dictionary = ui.session.pending
		if p.is_empty():
			ui.session.advance()
			ui._refresh()
			guard += 1
			continue
		var kind := str(p.get("kind", ""))
		var fac := str(p.get("faction", ""))
		if kind == "action" and not (fac in ui.ai_factions):
			break
		if kind == "pick_card":
			ui._on_card_pressed(0)
		else:
			ui._on_option_pressed(0)
		guard += 1

	var tab := OS.get_environment("SHOT_TAB")
	if tab != "":
		ui._menu(int(tab))

	for i in range(30):
		await process_frame
	_save(ui, OS.get_environment("SHOT_NAME"))

func _save(ui, tag: String) -> void:
	var img: Image = root.get_texture().get_image()
	var name := "res://_shot_main.png"
	if tag != "":
		name = "res://_shot_%s.png" % tag
	img.save_png(name)
	print("[shot] saved ", name, " ", img.get_width(), "x", img.get_height())
	quit(0)
