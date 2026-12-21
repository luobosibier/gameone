extends SceneTree
## 阶段 10 验收：主场景可实例化，UI 跑完一局不崩溃，且 DecisionHub 可挂接默认解析器。

const TurnEngine := preload("res://core/turn_engine.gd")
const Victory := preload("res://core/victory.gd")
const MainScene := preload("res://scenes/main.tscn")

func _initialize() -> void:
	var failures: Array[String] = []
	var game: Node = root.get_node_or_null("Game")
	if game == null:
		failures.append("autoload Game 不存在")

	# 1) 主场景可加载
	var main = null
	main = MainScene.instantiate()
	if main == null:
		failures.append("主场景实例化失败")
	else:
		root.add_child(main)

	# 2) DecisionHub 默认解析器
	var decisions = game.decisions
	decisions.set_default_resolver(func(owner, prompt, options): return options[0])
	var req: Dictionary = decisions.request("test", "选择", ["a", "b"])
	if req.get("resolved") != true or req.get("choice") != "a":
		failures.append("DecisionHub 默认解析器异常")
	decisions.clear_default_resolver()

	# 3) 完整自动对局
	game.reset_game(20260910)
	var result := TurnEngine.run_game(game.state, game.rng, true)
	if not result.get("ok", false):
		failures.append("自动对局返回失败")
	var vic: Dictionary = result.get("victory", {})
	if vic.get("winner", "") == "":
		failures.append("对局结束后无胜者")

	# 4) UI 刷新方法存在且可调用（阶段 12 起 UI 改由 _refresh 驱动）
	if main != null and main.has_method("_refresh"):
		main._refresh()
	else:
		failures.append("主场景缺少 _refresh")

	if failures.is_empty():
		print("STAGE10 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE10 FAIL: " + f)
		quit(1)
