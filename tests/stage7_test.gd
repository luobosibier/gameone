extends SceneTree
## 阶段 7 / v3.0 自检：战争系统（内战牵制版国力、10/12/14 波次、王党 -2 干涉、主动宣战、复辟政变）。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const War := preload("res://core/war/war.gd")
const Factions := preload("res://core/factions.gd")

func _new_rng():
	var rng := SeededRng.new()
	rng.setup(20260905)
	return rng

func _initialize() -> void:
	War.wave_bonus = 0
	var failures: Array[String] = []
	_test_national_strength(failures)
	_test_war_determination(failures)
	_test_wave_battle(failures)
	_test_restoration_coup(failures)
	_test_three_wave_closure(failures)

	if failures.is_empty():
		print("STAGE7 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE7 FAIL: " + f)
		quit(1)

func _test_national_strength(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	# v3.0 内战牵制国力：基础 2 + 共和实控（西南2 + 东南3 + 东部3 = 8）− 王党叛乱牵制（西部 -2）= 8
	if War.national_strength(s) != 8:
		failures.append("默认内战牵制国力应为 8，实际 %d" % War.national_strength(s))
	# 若平定西部由雅各宾控制：2 + 8 + 3 = 13
	s.set_influence("west", "royalist", 0)
	s.set_influence("west", "jacobin", 2)
	if War.national_strength(s) != 13:
		failures.append("平定西部后国力应为 13，实际 %d" % War.national_strength(s))
	# 国力下限 1
	s.national_strength_mod = -20
	if War.national_strength(s) != 1:
		failures.append("国力下限应为 1")

func _test_war_determination(failures: Array[String]) -> void:
	# 王党当权：干涉轨 -2 且不开战
	var s = GameStateScript.create_default()
	s.ruling = "royalist"
	s.interference = 5
	var res: Dictionary = War.determine_war_start(s, _new_rng())
	if res.started or s.interference != 3:
		failures.append("王党当权应令干涉轨 -2 且不开战，实际干涉=%d" % s.interference)

	# 立宪当权、干涉 8、移除罗伯斯庇尔：阈值 8，首枚 2d6=8，开战
	var s2 = GameStateScript.create_default()
	s2.ruling = "constitutionalist"
	s2.interference = 8
	Factions.remove_person(s2, "jacobin", "robespierre")
	res = War.determine_war_start(s2, _new_rng())
	if not res.started or s2.defense_leader != "constitutionalist":
		failures.append("立宪当权干涉 8 应开战")

	# 雅各宾主动宣战限制（干涉 <5 且罗伯斯庇尔在场不可主动宣战，但例行判定仍正常掷骰）
	var s4 = GameStateScript.create_default()
	s4.ruling = "jacobin"
	s4.interference = 4
	if War.can_declare_war_actively(s4):
		failures.append("雅各宾干涉 4 且罗伯斯庇尔在场不应允许主动宣战")
	res = War.determine_war_start(s4, _new_rng())
	if res.started:
		failures.append("阈值 4-2=2 vs 2d6=8 不应开战")

func _test_wave_battle(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.war = {"at_war": true, "current_wave": 0, "waves": [10, 12, 14]}
	s.ruling = "constitutionalist"
	s.defense_leader = "constitutionalist"
	s.set_influence("west", "royalist", 0)
	s.set_influence("west", "constitutionalist", 3)
	var res: Dictionary = War.resolve_wave(s, _new_rng(), {}, {"royalist": 10})
	if s.enemy_advance != 1 or s.ruling == "constitutionalist" or s.get_vp("royalist") < 1:
		failures.append("战败推进、换帅或王党里程碑异常")

	# 三波全胜 -> 祖国救星
	var s3 = GameStateScript.create_default()
	s3.war = {"at_war": true, "current_wave": 0, "waves": [10, 12, 14]}
	s3.ruling = "girondin"
	s3.defense_leader = "girondin"
	for i in range(3):
		res = War.resolve_wave(s3, _new_rng(), {"jacobin": 18})
	if res.victory != "patriot" or res.winner != "girondin":
		failures.append("三波全胜应触发祖国救星")

	# 推进轨 3 -> 波旁复辟
	var s4 = GameStateScript.create_default()
	s4.war = {"at_war": true, "current_wave": 0, "waves": [10, 12, 14]}
	s4.ruling = "constitutionalist"
	s4.defense_leader = "constitutionalist"
	s4.enemy_advance = 2
	res = War.resolve_wave(s4, _new_rng())
	if res.victory != "royalist":
		failures.append("推进轨 3 应触发波旁复辟")

func _test_restoration_coup(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.enemy_advance = 2
	var res: Dictionary = War.restoration_coup(s, _new_rng())
	if res.victory != "":
		failures.append("无修正复辟政变（8+2=10<11）应失败")
	var s2 = GameStateScript.create_default()
	s2.enemy_advance = 2
	res = War.restoration_coup(s2, _new_rng(), 1)
	if res.victory != "royalist":
		failures.append("+1 修正复辟政变应成功")

func _test_three_wave_closure(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.war = {"at_war": true, "current_wave": 0, "waves": [10, 12, 14], "fought": 0}
	s.ruling = "constitutionalist"
	s.defense_leader = "constitutionalist"
	War.resolve_wave(s, _new_rng(), {"jacobin": 20})
	War.resolve_wave(s, _new_rng())
	War.resolve_wave(s, _new_rng())
	if bool(s.war.get("at_war", true)):
		failures.append("三波打完后战争应结束")
