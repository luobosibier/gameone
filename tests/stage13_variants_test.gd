extends SceneTree
## 阶段 13 验收（逻辑层）：人数变体的座次表、代打归属、序列化往返与自动对局。

const GameStateScript := preload("res://core/game_state.gd")
const Variants := preload("res://core/variants.gd")
const Session := preload("res://core/session.gd")
const Ai := preload("res://core/ai.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	_test_assignments(failures)
	_test_apply_and_serialize(failures)
	_test_effective_owner(failures)
	_test_ai_games(failures)

	if failures.is_empty():
		print("STAGE13-VARIANTS PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE13-VARIANTS FAIL: " + f)
		quit(1)

func _test_assignments(failures: Array[String]) -> void:
	for pc in [2, 3, 4, 5]:
		var assigns: Dictionary = Variants.assignments(pc)
		if assigns.size() != pc:
			failures.append("%d 人局座位数应为 %d，实际 %d" % [pc, pc, assigns.size()])
			continue
		var seen := {}
		for pid in assigns.keys():
			for f in assigns[pid]:
				if seen.has(f):
					failures.append("%d 人局派系重复分配：%s" % [pc, f])
				seen[f] = true
		# 2 人局埃贝尔由代打拥有，其余每个派系都要有人
		for f in ["royalist", "constitutionalist", "girondin", "jacobin", "hebertist"]:
			if pc == 2 and f == "hebertist":
				continue
			if not seen.has(f):
				failures.append("%d 人局漏分派：%s" % [pc, f])

func _test_apply_and_serialize(failures: Array[String]) -> void:
	for pc in [2, 4, 5]:
		var s = GameStateScript.create_default()
		Variants.setup(s, pc)
		if s.player_assignments.size() != pc:
			failures.append("%d 人局 setup 后座位数不对" % pc)
		# 快照往返必须保住座位表与代打标记
		var back = GameStateScript.from_dict(s.to_dict())
		if back.player_assignments != s.player_assignments:
			failures.append("%d 人局座位表序列化往返丢失" % pc)
		if str(back.hebertist_proxy) != str(s.hebertist_proxy):
			failures.append("%d 人局代打标记序列化往返丢失" % pc)

func _test_effective_owner(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	Variants.setup(s, 5)
	for f in s.FACTION_IDS:
		var owner := Variants.effective_owner_player(s, f)
		if owner == "":
			failures.append("5 人局 %s 无人拥有" % f)
	# 5 人局：一派一人
	if Variants.effective_owner_player(s, "jacobin") != "3":
		failures.append("5 人局雅各宾应属座位 3")

	# 2 人局：无巴黎多数时埃贝尔无人代打
	var s2 = GameStateScript.create_default()
	Variants.setup(s2, 2)
	if Variants.effective_owner_player(s2, "hebertist") != "":
		failures.append("2 人局无巴黎多数时埃贝尔不应有代打玩家")
	# 造一个巴黎多数：吉伦特控 2 区（吉伦特属座位 1）
	s2.set_influence("paris_tuileries", "girondin", 3)
	s2.set_influence("paris_commune", "girondin", 3)
	var owner2 := Variants.effective_owner_player(s2, "hebertist")
	if owner2 != "1":
		failures.append("2 人局巴黎多数（吉伦特）持有者应代打埃贝尔，实际座位 '%s'" % owner2)

func _test_ai_games(failures: Array[String]) -> void:
	for pc in [2, 3, 4]:
		var ses = Session.new()
		ses.setup(4000 + pc, pc)
		var res: Dictionary = Ai.play_full_game(ses)
		if not res.get("ok", false):
			failures.append("%d 人局自动对局未跑完（round=%d）" % [pc, int(ses.state.round)])
		if ses.state.player_assignments.size() != pc:
			failures.append("%d 人局对局中座位数异常" % pc)
