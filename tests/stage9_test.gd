extends SceneTree
## 阶段 9 自检：胜负判定与终局记分（v1/v2 双轨）。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const Victory := preload("res://core/victory.gd")
const TurnEngine := preload("res://core/turn_engine.gd")
const Factions := preload("res://core/factions.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	_test_v2_final_winner(failures)
	_test_v1_final_winner(failures)
	_test_tie_break(failures)
	_test_instant_victory(failures)
	_test_endgame_summary(failures)
	_test_full_game_modes(failures)

	if failures.is_empty():
		print("STAGE9 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE9 FAIL: " + f)
		quit(1)

func _test_v2_final_winner(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.scoring_mode = "v2"
	s.set_vp("jacobin", 25)
	s.set_vp("royalist", 20)
	s.set_vp("constitutionalist", 22)
	s.set_vp("girondin", 18)
	s.set_vp("hebertist", 15)
	var res: Dictionary = Victory.final_winner(s)
	if res.get("winner", "") != "jacobin":
		failures.append("v2 终局 VP 最高者应获胜，实际 %s" % res.get("winner", ""))

func _test_v1_final_winner(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.scoring_mode = "v1"
	# 清空影响后重新布置
	for r in s.REGIONS.keys():
		for f in s.FACTION_IDS:
			s.set_influence(r, f, 0)
	for d in s.DISTRICTS.keys():
		for f in s.FACTION_IDS:
			s.set_influence(d, f, 0)
	s.set_influence("west", "royalist", 3)
	s.set_influence("paris_tuileries", "royalist", 2)
	s.set_popularity("royalist", 4)
	s.set_popularity("jacobin", 2)
	var res: Dictionary = Victory.final_winner(s)
	if res.get("winner", "") != "royalist":
		failures.append("v1 终局控制+民心最高者应获胜，实际 %s" % res.get("winner", ""))
	var expected_score: int = 3 + 1 + 4
	if res.get("scores", {}).get("royalist", 0) != expected_score:
		failures.append("v1 王党分数应为 %d，实际 %d" % [expected_score, res.get("scores", {}).get("royalist", 0)])

func _test_tie_break(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.scoring_mode = "v2"
	# 立宪与雅各宾同分，雅各宾拿下巴黎多数
	s.set_vp("constitutionalist", 20)
	s.set_vp("jacobin", 20)
	s.set_influence("paris_commune", "jacobin", 2)
	s.set_influence("paris_saint_antoine", "jacobin", 3)
	s.set_influence("paris_tuileries", "constitutionalist", 1)
	s.set_influence("paris_saint_germain", "royalist", 1)
	var res: Dictionary = Victory.final_winner(s)
	if res.get("winner", "") != "jacobin":
		failures.append("同分应优先巴黎多数持有者，实际 %s" % res.get("winner", ""))

func _test_instant_victory(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.enemy_advance = 3
	var vic: Dictionary = Victory.instant_winner(s)
	if vic.get("winner", "") != "royalist":
		failures.append("推进轨 3 应即时王党胜利")

	var s2 = GameStateScript.create_default()
	s2.war = {"at_war": true, "current_wave": 3, "waves": [10, 12, 14]}
	s2.defense_leader = "constitutionalist"
	vic = Victory.instant_winner(s2)
	if vic.get("winner", "") != "constitutionalist":
		failures.append("三波全胜应即时国防领袖胜利")

func _test_endgame_summary(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.scoring_mode = "v2"
	s.set_vp("jacobin", 30)
	var summary: Dictionary = Victory.endgame_summary(s)
	if summary.get("winner", "") != "jacobin":
		failures.append("终局摘要胜者错误")
	if not summary.has("scores") or not summary.has("controls"):
		failures.append("终局摘要缺少 scores/controls")

func _test_full_game_modes(failures: Array[String]) -> void:
	# v2 完整对局
	var s = GameStateScript.create_default()
	var rng := SeededRng.new()
	rng.setup(20260905)
	DeckManager.initialize_decks(s, rng)
	var res: Dictionary = TurnEngine.run_game(s, rng, true)
	if not res.ok or res.get("victory", {}).get("winner", "") == "":
		failures.append("v2 完整对局未产生胜者")

	# v1 完整对局
	var s2 = GameStateScript.create_default()
	s2.scoring_mode = "v1"
	var rng2 := SeededRng.new()
	rng2.setup(20260905)
	DeckManager.initialize_decks(s2, rng2)
	var res2: Dictionary = TurnEngine.run_game(s2, rng2, true)
	if not res2.ok or res2.get("victory", {}).get("winner", "") == "":
		failures.append("v1 完整对局未产生胜者")
