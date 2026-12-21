extends SceneTree
## 阶段 11 验收：科学院设置/研究/完成/遇难；人数变体设置。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const Academy := preload("res://core/academy/academy.gd")
const ScholarData := preload("res://core/academy/scholar_data.gd")
const Variants := preload("res://core/variants.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const TurnEngine := preload("res://core/turn_engine.gd")

func _initialize() -> void:
    var failures: Array[String] = []
    _test_setup(failures)
    _test_research_completion(failures)
    _test_research_progress(failures)
    _test_mishap(failures)
    _test_recruit(failures)
    _test_variants(failures)
    _test_full_game_with_academy(failures)

    if failures.is_empty():
        print("STAGE11 PASS")
        quit(0)
    else:
        for f in failures:
            print("STAGE11 FAIL: " + f)
        quit(1)

func _fresh_state():
    var s = GameStateScript.create_default()
    var rng := SeededRng.new()
    rng.setup(20260911)
    return [s, rng]

func _test_setup(failures: Array[String]) -> void:
    var pair = _fresh_state()
    var s = pair[0]
    var rng = pair[1]
    Academy.setup(s, rng)
    for f in s.FACTION_IDS:
        var sid: String = s.scholars_assigned.get(f, "")
        if sid == "":
            failures.append("学派未分配: " + f)
            return
    if s.scholar_display.size() != 3:
        failures.append("科学院区应为 3 张，实际 %d" % s.scholar_display.size())

func _test_research_completion(failures: Array[String]) -> void:
    var pair = _fresh_state()
    var s = pair[0]
    var rng = pair[1]
    Academy.setup(s, rng)
    var f := "jacobin"
    var sid: String = s.scholars_assigned[f]
    var vp_before: int = s.get_vp(f)
    Academy.new()._complete_scholar(s, f, sid)
    if not bool(s.scholar_completed.get(sid, false)):
        failures.append("学者未完成")
    if s.get_vp(f) <= vp_before:
        failures.append("学者完成未加 VP")

func _test_research_progress(failures: Array[String]) -> void:
    var pair = _fresh_state()
    var s = pair[0]
    var rng = pair[1]
    Academy.setup(s, rng)
    var f := "jacobin"
    var sid: String = s.scholars_assigned[f]
    var usage := {}
    var before: int = int(s.scholar_research.get(sid, 0))
    var res: Dictionary = Academy.research(s, f, sid, usage, rng, false)
    if not res.get("ok", false):
        failures.append("研究检定失败")
    if int(s.scholar_research.get(sid, before)) == before and res.get("gain", 0) > 0:
        failures.append("研究进度未增加")

func _test_mishap(failures: Array[String]) -> void:
    var pair = _fresh_state()
    var s = pair[0]
    var rng = pair[1]
    Academy.setup(s, rng)
    var f := "jacobin"
    var sid: String = s.scholars_assigned[f]
    var res := Academy.mishap(s, f, sid, rng)
    if not res.has("removed") and not res.has("exiled") and not res.has("nothing"):
        failures.append("遇难表返回异常")

func _test_recruit(failures: Array[String]) -> void:
    var pair = _fresh_state()
    var s = pair[0]
    var rng = pair[1]
    Academy.setup(s, rng)
    var f := "royalist"
    var usage := {}
    if not Academy.can_recruit(s, f, usage):
        failures.append("首回合应可延揽学者")
    var before: int = s.scholar_display.size()
    Academy.recruit(s, f, usage)
    if s.scholar_display.size() != before - 1:
        failures.append("延揽后科学院区数量未减")

func _test_variants(failures: Array[String]) -> void:
    var pair = _fresh_state()
    var s = pair[0]
    Variants.setup_2p(s)
    if s.player_assignments.size() != 2:
        failures.append("2 人变体应有 2 名玩家")
    if s.hebertist_proxy != "paris_majority":
        failures.append("2 人变体埃贝尔代打标记异常")

    Variants.setup_3p(s)
    if s.player_assignments.size() != 3:
        failures.append("3 人变体应有 3 名玩家")

    Variants.setup_4p(s)
    if s.player_assignments.size() != 4:
        failures.append("4 人变体应有 4 名玩家")

func _test_full_game_with_academy(failures: Array[String]) -> void:
    var pair = _fresh_state()
    var s = pair[0]
    var rng = pair[1]
    Academy.setup(s, rng)
    Variants.setup(s, 5)
    DeckManager.initialize_decks(s, rng)
    var res: Dictionary = TurnEngine.run_game(s, rng, true)
    if not res.get("ok", false):
        failures.append("含科学院完整对局运行失败")
    if res.get("victory", {}).get("winner", "") == "" and s.round != 7:
        failures.append("对局未正常结束")
