extends SceneTree
## 阶段 0 冒烟自检（headless）。
## 运行：godot --headless --path . --script res://tests/smoke_test.gd
## 期望输出：SMOKE PASS；否则 SMOKE FAIL，并列出失败项。

const SeededRngScript := preload("res://core/seeded_rng.gd")
const GameLogScript := preload("res://core/game_log.gd")
const DecisionHubScript := preload("res://core/decision_hub.gd")

func _initialize() -> void:
	var failures: Array[String] = []

	# 1) RNG：同种子序列一致、d6 不出界
	var a = SeededRngScript.new()
	var b = SeededRngScript.new()
	a.setup(42)
	b.setup(42)
	var seq_a: Array[int] = []
	var seq_b: Array[int] = []
	for i in 10:
		seq_a.append(a.roll_d6())
		seq_b.append(b.roll_d6())
	if seq_a != seq_b:
		failures.append("RNG 同种子序列不一致")
	for v in seq_a:
		if v < 1 or v > 6:
			failures.append("d6 越界: " + str(v))
			break

	# 2) 2d6 范围
	var two := a.roll_2d6()
	if two < 2 or two > 12:
		failures.append("2d6 越界: " + str(two))

	# 3) GameLog
	var gl = GameLogScript.new()
	gl.add("第 1 回合")
	if gl.size() != 1:
		failures.append("GameLog 记录失败")
	if gl.to_text() != "第 1 回合":
		failures.append("GameLog 文本不一致")

	# 4) DecisionHub 桩
	var dh = DecisionHubScript.new()
	var req := dh.request("王党", "选择移除位置", ["西部", "中部"])
	if req.get("resolved") != false:
		failures.append("DecisionHub 桩行为异常")

	# 5) autoload Game（工程内运行时应有）
	var game := root.get_node_or_null("Game")
	if game == null:
		failures.append("autoload Game 不存在")
	else:
		if game.rng == null or game.log == null or game.decisions == null:
			failures.append("Game 未初始化 RNG/Log/Decisions")
		elif game.log.size() < 1:
			failures.append("Game 日志为空")

	# 6) 引擎版本
	if Engine.get_version_info()["major"] < 4:
		failures.append("需要 Godot 4.x")

	if failures.is_empty():
		print("SMOKE PASS")
		quit(0)
	else:
		for f in failures:
			print("SMOKE FAIL: " + f)
		quit(1)
