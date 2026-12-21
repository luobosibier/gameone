extends SceneTree
## 阶段 4 / v3.0 自检：63 张精炼历史卡 + 10 时事 + 12 法令 + 10 面本命卡、渐进混洗、★唯一事件移出、隔夜留 1 牌。

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const CardData := preload("res://core/cards/card_data.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const CardExecutor := preload("res://core/cards/card_executor.gd")

func _initialize() -> void:
	var failures: Array[String] = []

	# 1) v3.0 精炼卡库数量
	var era := CardData.era_cards()
	var early_n := 0
	var mid_n := 0
	var late_n := 0
	for id in era.keys():
		var e: String = era[id]["era"]
		if e == CardData.ERA_EARLY:
			early_n += 1
		elif e == CardData.ERA_MID:
			mid_n += 1
		elif e == CardData.ERA_LATE:
			late_n += 1
	if early_n != 21 or mid_n != 21 or late_n != 21:
		failures.append("早/中/晚期牌应各为 21 张（共 63 张），实际 %d/%d/%d" % [early_n, mid_n, late_n])
	if CardData.neutral_cards().size() != 10:
		failures.append("时事牌应为 10 张")
	if CardData.decree_cards().size() != 12:
		failures.append("法令牌应为 12 张")
	if CardData.home_cards().size() != 10:
		failures.append("五派双面本命卡应为 10 面")

	# 2) 渐进牌堆初始化
	var s = GameStateScript.create_default()
	var rng = SeededRng.new()
	rng.setup(20260905)
	DeckManager.initialize_decks(s, rng)
	if s.main_draw.size() != 21:
		failures.append("开局主抽牌堆应为早期 21 张，实际 %d" % s.main_draw.size())
	if s.neutral_draw.size() != 10 or s.decree_draw.size() != 12:
		failures.append("时事/法令牌堆初始化数量错误")

	# 3) 补牌上限：非当权派 4 张，当权派（立宪）5 张
	var drawn_j := DeckManager.draw_up(s, "jacobin", rng)
	var drawn_c := DeckManager.draw_up(s, "constitutionalist", rng)
	if drawn_j != 4 or s.hands["jacobin"].size() != 4:
		failures.append("非当权派应补至 4 张，实际 %d" % drawn_j)
	if drawn_c != 5 or s.hands["constitutionalist"].size() != 5:
		failures.append("当权派应补至 5 张，实际 %d" % drawn_c)

	# 4) 隔夜留 1 牌与渐进注入
	var kept := DeckManager.trim_overnight_hand(s, "jacobin")
	if kept == "" or s.hands["jacobin"].size() != 1:
		failures.append("回合末隔夜留牌应保留 1 张，实际 %d" % s.hands["jacobin"].size())
	var injected := DeckManager.inject_era(s, CardData.ERA_MID, rng)
	if injected != 21:
		failures.append("第 3 回合应注入 21 张中期牌，实际 %d" % injected)

	# 5) 时事卡执行（边境告急：干涉轨 +1）
	var s2 = GameStateScript.create_default()
	var inf_before: int = s2.interference
	var res := CardExecutor.resolve_neutral(s2, "news_border_crisis", "jacobin")
	if not res.ok or s2.interference != inf_before + 1:
		failures.append("时事边境告急执行异常")

	# 6) ★ 唯一历史事件作为事件触发后移出本局（进 removed_cards 而非 main_discard）
	var s3 = GameStateScript.create_default()
	s3.hands["hebertist"] = ["early_bastille"]
	res = CardExecutor.play_event(s3, "hebertist", "early_bastille", rng)
	if not res.ok or not ("early_bastille" in s3.removed_cards) or ("early_bastille" in s3.main_discard):
		failures.append("★唯一历史事件触发后应移出本局进入 removed_cards")

	# 7) 密谋与他派事件作为 AP 触发并移出
	var s4 = GameStateScript.create_default()
	s4.hands["royalist"] = ["early_bastille", "early_provincial_papers"]
	res = CardExecutor.play_plot(s4, "royalist", "early_provincial_papers")
	if not res.ok or res.ap != 2 or s4.plot_pile.size() != 1:
		failures.append("密谋用法异常")
	res = CardExecutor.play_for_ap(s4, "royalist", "early_bastille", rng)
	if not res.ok or not ("early_bastille" in s4.removed_cards):
		failures.append("他派 ★ 事件用作 AP 时应自动触发事件并移出本局")

	# 8) 序列化不丢主牌堆/移出堆/本命状态
	var snap: Dictionary = s3.snapshot()
	var s_restored = GameStateScript.from_dict(snap)
	if not ("early_bastille" in s_restored.removed_cards):
		failures.append("快照恢复后 removed_cards 丢失")

	if failures.is_empty():
		print("STAGE4 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE4 FAIL: " + f)
		quit(1)
