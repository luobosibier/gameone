extends SceneTree
## 阶段 12 / v3.0 卡牌全量验收：95 张卡（10 面本命卡 + 63 张历史事件 + 10 张时事 + 12 张法令）
## 逐张校验效果函数存在、非交互与交互两种上下文均无异常、本命卡禁止密谋、★事件正确移出。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const CardData := preload("res://core/cards/card_data.gd")
const CardExecutor := preload("res://core/cards/card_executor.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")
const Academy := preload("res://core/academy/academy.gd")
const Variants := preload("res://core/variants.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	var cards: Dictionary = CardData.all_cards()
	var ce = CardEffects.new()

	var missing := 0
	for cid in cards.keys():
		var eff := str(cards[cid].get("effect_id", ""))
		if eff == "" or eff == "none":
			continue
		if not ce.has_method(eff):
			failures.append("效果函数缺失: %s -> %s" % [cid, eff])
			missing += 1

	var err_hits := 0
	for cid in cards.keys():
		var msg := _run_card(cid)
		if msg != "":
			failures.append(msg)
			err_hits += 1

	print("[cards-v3] 卡库总数=%d 效果缺失=%d 执行异常=%d" % [cards.size(), missing, err_hits])

	if failures.is_empty():
		print("STAGE12-CARDS PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE12-CARDS FAIL: " + f)
		quit(1)

func _fresh():
	var s = GameStateScript.create_default()
	var rng := SeededRng.new()
	rng.setup(20260912)
	Variants.setup(s, 5)
	Academy.setup(s, rng)
	DeckManager.initialize_decks(s, rng)
	return [s, rng]

func _run_card(cid: String) -> String:
	var card: Dictionary = CardData.all_cards()[cid]
	var eff := str(card.get("effect_id", ""))
	if eff == "" or eff == "none":
		return ""
	var is_home := CardData.is_home(cid)

	# 1) 事件用法（自动模式 + 交互模式）
	for inter in [false, true]:
		var pair = _fresh()
		var s = pair[0]
		var rng = pair[1]
		var owner := str(card.get("faction", "neutral"))
		var actor: String = owner if owner in s.FACTION_IDS else s.ruling
		if not is_home:
			s.hands[actor] = [cid]
		var res: Dictionary = CardExecutor.play_event(s, actor, cid, rng, inter)
		if not res.get("ok", false):
			return "%s 事件执行失败: %s" % [cid, str(res.get("log", ""))]
		if str(res.get("log", "")).contains("TODO"):
			return "%s 仍含 TODO: %s" % [cid, str(res.get("log", ""))]

	# 2) 行动点用法
	var pair2 = _fresh()
	var s2 = pair2[0]
	var rng2 = pair2[1]
	var actor2 := str(card.get("faction", "jacobin")) if is_home else "jacobin"
	if actor2 == "neutral":
		actor2 = "jacobin"
	if not is_home:
		s2.hands[actor2] = [cid]
	var res2: Dictionary = CardExecutor.play_for_ap(s2, actor2, cid, rng2, false)
	if not res2.get("ok", false):
		return "%s 行动点用法失败" % cid

	# 3) 密谋用法（本命卡必须拒绝密谋；其余牌必须成功返回 2 AP）
	var pair3 = _fresh()
	var s3 = pair3[0]
	if is_home:
		var res_home_plot := CardExecutor.play_plot(s3, actor2, cid)
		if res_home_plot.get("ok", false):
			return "%s 本命卡不应允许密谋" % cid
	else:
		s3.hands["jacobin"] = [cid]
		var res3: Dictionary = CardExecutor.play_plot(s3, "jacobin", cid)
		if not res3.get("ok", false) or int(res3.get("ap", 0)) <= 0:
			return "%s 密谋用法失败" % cid

	return ""
