extends SceneTree
## 阶段 8 / v3.0 自检：六回合总机 A–F（渐进混洗、本命进化、手牌上限、记分与胜负）。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const Factions := preload("res://core/factions.gd")
const TurnEngine := preload("res://core/turn_engine.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	_test_full_game(failures)
	_test_era_injection_and_evolution(failures)
	_test_hand_limit(failures)
	_test_scoring(failures)
	_test_clear_turn_modifiers(failures)
	_test_victory_check(failures)

	if failures.is_empty():
		print("STAGE8 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE8 FAIL: " + f)
		quit(1)

func _test_full_game(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var rng := SeededRng.new()
	rng.setup(20260905)
	DeckManager.initialize_decks(s, rng)
	var res: Dictionary = TurnEngine.run_game(s, rng, true)
	if not res.ok or res.logs.size() < 1:
		failures.append("完整对局运行失败")
	else:
		var vic: Dictionary = res.get("victory", {})
		if vic.get("winner", "") == "":
			failures.append("完整对局未产生胜者")

func _test_era_injection_and_evolution(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var rng := SeededRng.new()
	rng.setup(20260905)
	DeckManager.initialize_decks(s, rng)
	s.round = 3
	TurnEngine.run_B(s, rng, true)
	if not s.era_draw["mid"].is_empty():
		failures.append("第 3 回合应将中期牌全部注入主牌堆")
	s.round = 4
	TurnEngine.run_B(s, rng, true)
	for f in s.FACTION_IDS:
		if not bool(s.home_evolved.get(f, false)):
			failures.append("第 4 回合所有派系本命卡应进化至背面: " + f)

func _test_hand_limit(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var rng := SeededRng.new()
	rng.setup(20260905)
	DeckManager.initialize_decks(s, rng)
	s.hands["jacobin"] = ["early_jacobin_club", "early_cafe_jacobin", "early_mountain_emerges", "early_robespierre_first_speech", "early_bastille", "early_women_march", "early_cordeliers"]
	TurnEngine._enforce_hand_limits(s, rng, true)
	if s.hands["jacobin"].size() > DeckManager.HARD_HAND_CAP:
		failures.append("手牌硬上限未生效：%d" % s.hands["jacobin"].size())

func _test_scoring(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.round = 2
	for r in s.REGIONS.keys():
		s.set_influence(r, "jacobin", 0)
	for d in s.DISTRICTS.keys():
		s.set_influence(d, "jacobin", 0)
	s.set_influence("east", "jacobin", 3)
	s.set_influence("paris_commune", "jacobin", 3)
	var vp_before: int = s.get_vp("jacobin")
	TurnEngine._score(s)
	# 东部 3 + 巴黎市政区 1 + 雅各宾城乡同盟 3 = 7
	if s.get_vp("jacobin") - vp_before != 7:
		failures.append("第 2 回合记分错误，期望 +7，实际 +%d" % (s.get_vp("jacobin") - vp_before))

func _test_clear_turn_modifiers(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.modifiers.append({"source": "test_turn", "kind": "debate", "value": 1, "faction": "jacobin", "duration": "turn"})
	TurnEngine._clear_turn_modifiers(s)
	if Factions.query_modifiers(s, "debate", "jacobin") != 0:
		failures.append("回合末未清除 turn 修饰符")

func _test_victory_check(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.enemy_advance = 3
	if TurnEngine.check_victory(s).get("winner", "") != "royalist":
		failures.append("推进轨 3 应判定王党胜利")
	var s2 = GameStateScript.create_default()
	s2.war = {"at_war": true, "current_wave": 3, "waves": [10, 12, 14]}
	s2.defense_leader = "constitutionalist"
	if TurnEngine.check_victory(s2).get("winner", "") != "constitutionalist":
		failures.append("三波全胜应判定国防领袖胜利")
