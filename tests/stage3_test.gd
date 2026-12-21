extends SceneTree
## 阶段 3 自检：人物算子状态 / 修饰符注册表 / 内置辩论·战争修正 / 民心上限。

const GameStateScript := preload("res://core/game_state.gd")
const Factions := preload("res://core/factions.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	var s = GameStateScript.create_default()

	# 1) 每派 3 枚算子，初始都在场且未翻面
	for f in s.FACTION_IDS:
		var ids := Factions.token_ids(s, f)
		if ids.size() != 3:
			failures.append("每派应为 3 算子：" + f)
		for id in ids:
			if not Factions.token_in_play(s, f, id):
				failures.append("算子应初始在场：" + f + "/" + id)
			if Factions.token_flipped(s, f, id):
				failures.append("算子应初始未翻面：" + f + "/" + id)

	# 2) 辩才读取
	if Factions.token_eloquence("jacobin", "robespierre") != 5:
		failures.append("罗伯斯庇尔辩才应为 5")
	if Factions.token_eloquence("royalist", "louis16") != 2:
		failures.append("路易十六辩才应为 2")

	# 3) 翻面与移除
	Factions.set_person_flipped(s, "jacobin", "marat", true)
	if not Factions.token_flipped(s, "jacobin", "marat"):
		failures.append("翻面状态未写入")
	Factions.remove_person(s, "jacobin", "robespierre")
	if Factions.token_in_play(s, "jacobin", "robespierre"):
		failures.append("移除后不应在场")
	if Factions.war_determination_mod(s) != 0:
		failures.append("罗伯斯庇尔移除后战争判定修正应为 0")

	# 4) 快照持久化：新状态恢复后翻面/移除仍在
	var snap: Dictionary = s.snapshot()
	var s2 = GameStateScript.from_dict(snap)
	if not Factions.token_flipped(s2, "jacobin", "marat"):
		failures.append("快照后翻面丢失")
	if Factions.token_in_play(s2, "jacobin", "robespierre"):
		failures.append("快照后移除丢失")

	# 5) 默认（未移除罗伯斯庇尔）战争判定修正 -2
	var s3 = GameStateScript.create_default()
	if Factions.war_determination_mod(s3) != -2:
		failures.append("罗伯斯庇尔在场战争判定应为 -2")

	# 6) 辩论修正：雅各宾 +1；王党第 4 回合起 -1
	if Factions.debate_mod(s3, "jacobin", 1) != 1:
		failures.append("雅各宾辩论应 +1")
	if Factions.debate_mod(s3, "royalist", 3) != 0:
		failures.append("王党第 3 回合辩论不应减")
	if Factions.debate_mod(s3, "royalist", 4) != -1:
		failures.append("王党第 4 回合辩论应 -1")

	# 7) 修饰符增删与查询
	Factions.add_modifier(s3, "test_debate", "debate", 2, "hebertist")
	if Factions.debate_mod(s3, "hebertist", 1) != 2:
		failures.append("修饰符未生效（hebertist debate +2）")
	if Factions.debate_mod(s3, "jacobin", 1) != 1:
		failures.append("修饰符误作用于他派")
	Factions.remove_modifier_source(s3, "test_debate")
	if Factions.debate_mod(s3, "hebertist", 1) != 0:
		failures.append("修饰符删除失败")

	# 8) 民心上限（默认 5；+1 后 6）
	if Factions.popularity_cap(s3, "royalist") != 5:
		failures.append("民心上限应为 5")
	Factions.add_modifier(s3, "lamarck", "popularity_cap", 1, "royalist")
	if Factions.popularity_cap(s3, "royalist") != 6:
		failures.append("民心上限 +1 未生效")
	if Factions.popularity_cap(s3, "jacobin") != 5:
		failures.append("民心上限不应全局 +1")

	if failures.is_empty():
		print("STAGE3 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE3 FAIL: " + f)
		quit(1)
