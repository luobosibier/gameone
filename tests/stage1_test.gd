extends SceneTree
## 阶段 1 自检（headless）：游戏状态模型——快照/恢复、JSON 往返、默认设置数据。
## 运行：godot --headless --path . --script res://tests/stage1_test.gd

const GameStateScript := preload("res://core/game_state.gd")

func _initialize() -> void:
	var failures: Array[String] = []

	# 1) 默认状态数据（对齐 v2.1 设置表）
	var s = GameStateScript.create_default()
	if s.round != 1 or s.interference != 1 or s.enemy_advance != 0 or s.national_strength_mod != 0:
		failures.append("默认轨道值错误")
	if s.ruling != "constitutionalist" or s.defense_leader != "":
		failures.append("默认当权/国防领袖错误")
	if s.phase != "SETUP":
		failures.append("默认阶段错误")
	for f in GameStateScript.FACTION_IDS:
		if s.get_popularity(f) != 1:
			failures.append("民心初始应为 1：" + str(f))
		if s.get_vp(f) != 0:
			failures.append("VP 初始应为 0：" + str(f))
	# 初始影响力
	var expect := {
		"west|royalist": 2, "paris_tuileries|constitutionalist": 2, "north|constitutionalist": 1,
		"southwest|girondin": 2, "southeast|girondin": 1, "paris_commune|jacobin": 1,
		"east|jacobin": 1, "north|jacobin": 1, "paris_saint_antoine|hebertist": 2,
		"paris_commune|hebertist": 1,
	}
	for key in expect.keys():
		var parts := String(key).split("|")
		if s.influence_in(parts[0], parts[1]) != expect[key]:
			failures.append("初始影响力错误：" + str(key))
	# 地区/巴黎区数量与安定值
	if GameStateScript.REGIONS.size() != 6 or GameStateScript.DISTRICTS.size() != 4:
		failures.append("地区/巴黎区数量错误")
	if s.area_stable("west") != 3 or s.area_stable("paris_commune") != 2:
		failures.append("安定值错误")
	# 战争初始
	if s.war["at_war"] != false or s.war["waves"] != [10, 12, 14]:
		failures.append("战争初始/波次错误（v2.1 应为 10/12/14）")

	# 2) 快照 / 恢复
	s.set_influence("north", "jacobin", 3)
	s.set_influence("east", "girondin", 2)
	s.round = 3
	s.set_popularity("royalist", 2)
	s.set_vp("hebertist", 4)
	var snap: Dictionary = s.snapshot()
	# 快照后再乱改
	s.set_influence("north", "jacobin", 0)
	s.round = 6
	s.set_popularity("royalist", 0)
	s.set_vp("hebertist", 99)
	s.ruling = "jacobin"
	s.restore(snap)
	if s.round != 3 or s.ruling != "constitutionalist":
		failures.append("恢复后回合/当权错误")
	if s.influence_in("north", "jacobin") != 3 or s.influence_in("east", "girondin") != 2:
		failures.append("恢复后影响力错误")
	if s.get_popularity("royalist") != 2 or s.get_vp("hebertist") != 4:
		failures.append("恢复后民心/VP 错误")

	# 3) JSON 往返（真正的序列化验证）
	var json_text := JSON.stringify(s.to_dict())
	var parsed = JSON.parse_string(json_text)
	if parsed == null:
		failures.append("JSON 解析失败")
	else:
		var s2 = GameStateScript.from_dict(parsed)
		if JSON.stringify(s2.to_dict()) != JSON.stringify(s.to_dict()):
			failures.append("JSON 往返后状态不一致")
		if s2.influence_in("paris_saint_antoine", "hebertist") != 2:
			failures.append("JSON 往返后默认影响丢失")
		if s2.get_popularity("constitutionalist") != 1:
			failures.append("JSON 往返后民心丢失")

	# 4) autoload Game 挂载默认状态（工程内运行时）
	var game := root.get_node_or_null("Game")
	if game != null:
		if game.state == null:
			failures.append("Game.state 未挂载")
		elif game.state.round != 1:
			failures.append("Game.state 非默认状态")

	if failures.is_empty():
		print("STAGE1 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE1 FAIL: " + f)
		quit(1)
