extends SceneTree
## 阶段 6 / v3.0 自检：直观代表票池 / 当权 / 热月政变表决 / 辩论 / 法令。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const Factions := preload("res://core/factions.gd")
const Parliament := preload("res://core/parliament/parliament.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	_test_seats_and_ruling(failures)
	_test_debate(failures)
	_test_decree(failures)
	_test_thermidor(failures)

	if failures.is_empty():
		print("STAGE6 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE6 FAIL: " + f)
		quit(1)

func _test_seats_and_ruling(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	# v3.0 直观票池：西部3 + 王宫1 + 立宪被动2 + 西南2 + 东南3 + 圣安托万1 + 东部3 = 15 票
	var seats := Parliament.allocate_seats(s)
	var total := 0
	for f in s.FACTION_IDS:
		total += int(seats[f])
	var expected_default := 15
	if total != expected_default:
		failures.append("默认议会总票数应为 %d，实际 %d" % [expected_default, total])
	if int(seats["constitutionalist"]) != 3:
		failures.append("立宪派开局应有 3 票（王宫区1 + 被动2），实际 %d" % int(seats["constitutionalist"]))

	# 虚拟票直接 1:1 计入议会票池
	Factions.add_modifier(s, "test_virtual", "virtual_seats", 4, "constitutionalist")
	var seats_after := Parliament.allocate_seats(s)
	if int(seats_after["constitutionalist"]) != 7:
		failures.append("虚拟票 +4 后立宪应为 7 票，实际 %d" % int(seats_after["constitutionalist"]))

	# 当权并列：现任连任；现任不在并列中则辩才总和高者
	var s2 = GameStateScript.create_default()
	var fixed := {"royalist": 7, "jacobin": 7, "constitutionalist": 3, "girondin": 2, "hebertist": 2}
	s2.ruling = "royalist"
	if Parliament.ruling_faction(s2, fixed) != "royalist":
		failures.append("当权并列时现任应连任")
	s2.ruling = "girondin"
	if Parliament.ruling_faction(s2, fixed) != "jacobin":
		failures.append("当权并列且现任不在其中时，应由辩才最高者（雅各宾）当权")

func _test_debate(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var seats := {"royalist": 1, "jacobin": 7, "hebertist": 5, "girondin": 6, "constitutionalist": 2}
	var order := Parliament.challenge_order(s, seats)
	if order.size() < 2 or order[0] != "royalist" or order[1] != "constitutionalist":
		failures.append("挑战顺序错误：%s" % str(order))

	# 拒绝辩论：挑战者 +1 民心
	var s2 = GameStateScript.create_default()
	s2.set_influence("paris_commune", "hebertist", 1)
	s2.set_influence("paris_commune", "constitutionalist", 1)
	var pop_before: int = s2.get_popularity("hebertist")
	var seats_refuse := {"hebertist": 1, "constitutionalist": 2, "royalist": 3, "girondin": 4, "jacobin": 11}
	var res: Array = Parliament.run_debates(s2, seats_refuse, SeededRng.new(), {"constitutionalist": true})
	if res.size() < 1 or not res[0].get("refused", false) or s2.get_popularity("hebertist") != pop_before + 1:
		failures.append("拒绝辩论结算异常")

	# 正常辩论：立宪胜并获宪政里程碑 +1 VP
	var s3 = GameStateScript.create_default()
	s3.ruling = "jacobin"
	s3.set_influence("west", "royalist", 1)
	s3.set_influence("west", "constitutionalist", 3)
	var rng := SeededRng.new()
	rng.setup(20260905)
	res = Parliament.run_debates(s3, seats, rng, {})
	if res.size() < 1 or res[0].get("winner", "") != "constitutionalist":
		failures.append("固定种子下辩论获胜方应为立宪派")
	if s3.get_vp("constitutionalist") < 1:
		failures.append("立宪辩论获胜应获宪政里程碑 +1 VP")

func _test_decree(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.ruling = "royalist"
	s.decree_draw = ["decree_relief_poor"]
	var seats := {"royalist": 5, "constitutionalist": 4, "girondin": 4, "jacobin": 4, "hebertist": 4}
	var res := Parliament.run_decree_vote(s, seats, SeededRng.new())
	if not res.ok or not res.passed:
		failures.append("救济穷人法令应通过")

	# 法令否决：当权 -1 民心，王党获反革命里程碑 +1 VP
	var s2 = GameStateScript.create_default()
	s2.ruling = "girondin"
	s2.decree_draw = ["decree_relief_poor"]
	res = Parliament.run_decree_vote(s2, seats, SeededRng.new(), {
		"royalist": false, "constitutionalist": false, "girondin": false, "jacobin": false, "hebertist": false,
	})
	if res.passed or s2.get_popularity("girondin") != 0 or s2.get_vp("royalist") != 1:
		failures.append("法令否决惩罚或王党里程碑异常")

	# 持续法令槽上限 2（draw_decree 从牌堆尾 pop_back，故按倒序放入）
	var s3 = GameStateScript.create_default()
	s3.ruling = "jacobin"
	s3.decree_draw = ["decree_price_cap", "decree_war_emergency", "decree_conscription"]
	Parliament.run_decree_vote(s3, seats, SeededRng.new())
	Parliament.run_decree_vote(s3, seats, SeededRng.new())
	Parliament.run_decree_vote(s3, seats, SeededRng.new())
	if s3.active_decrees.size() != 2 or s3.active_decrees[1] != "decree_price_cap":
		failures.append("持续法令槽替换异常: " + str(s3.active_decrees))

func _test_thermidor(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.round = 6
	s.terror = 4
	s.ruling = "jacobin"
	s.set_vp("jacobin", 15)
	var seats := {"jacobin": 8, "constitutionalist": 3, "girondin": 2, "royalist": 1, "hebertist": 1}
	# 反抗票 = 立宪 3*2(翻倍) + 吉伦特 2 + 王党 1 + 埃贝尔 1 = 10 > 8 → 推翻雅各宾！
	var tres := Parliament.resolve_thermidor_vote(s, seats)
	if not tres.get("overthrown", false) or s.ruling == "jacobin" or s.get_vp("jacobin") != 12 or s.terror != 0:
		failures.append("热月政变表决结算异常: " + str(tres))
