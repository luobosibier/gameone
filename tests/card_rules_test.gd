extends SceneTree
## 对照卡面，验证条件分支以及多派共同决策。
const S := preload("res://core/session.gd")
const Room := preload("res://server/room.gd")
const R := "royalist"
const C := "constitutionalist"
const G := "girondin"
const J := "jacobin"
const H := "hebertist"
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func fresh():
	var s := S.new()
	s.state = S.GameStateScript.create_default()
	s.rng = S.SeededRng.new()
	s.rng.setup(1021)
	S.DeckManager.initialize_decks(s.state, s.rng)
	s.state.round = 3
	s.state.phase = "C"
	return s

func play(s, actor: String, cid: String) -> void:
	s._cur = actor
	s._cur_card = cid
	if not S.CardData.is_home(cid):
		s.state.hands[actor].append(cid)
	s._play_card(S.CardUse.EVENT)

func decree(s, cid: String) -> Dictionary:
	return S.Parliament.run_decree_vote(s.state, S.Parliament.allocate_seats(s.state), s.rng, {}, cid)

func _initialize() -> void:
	_check_effects()
	_check_decrees()
	_check_choices()
	_check_harvest()
	print("card rules failures = ", failures)
	quit(1 if failures else 0)

func _check_effects() -> void:
	for bot in [false, true]:
		for situation in ["early", "war", "fail", "success"]:
			var s = fresh()
			var st = s.state
			st.round = 2 if situation == "early" else 3
			st.war.at_war = situation == "war"
			st.interference = 0
			if situation == "success":
				S.Factions.add_modifier(st, "test", "war_threshold", 12)
			if bot:
				s.ai_factions = [G]
			play(s, G, "home_girondin_front")
			check(st.get_popularity(G) == 2, "十字军民心应只加一次 " + situation)
			check(st.get_vp(G) == (1 if situation == "success" else 0), "十字军开战奖励异常")
			check(st.war.at_war == (situation in ["success","war"]), "十字军开战判定异常")
		var s = fresh()
		var st = s.state
		st.paris_shield = "paris_tuileries"
		if bot:
			s.ai_factions = [H, R]
		play(s, H, "home_hebertist_front")
		if not bot:
			s._step_choose_target()
			check(s.pending.options.size() == 3 and s.pending.options.all(func(o): return o.area != st.paris_shield), "不得在受保护的对手阵地触发空区奖励")
			s._resolve_target_choice({"target_area":"paris_saint_germain"})
			check(st.influence_in("paris_saint_germain", H) == 2, "真正的空区仍应增加 2 点")
		check(st.influence_in(st.paris_shield,H) == 0 and st.influence_in(st.paris_shield,C) == 2, "护盾未生效")
		st.set_influence("west", C, 1)
		st.set_influence("center", C, 1)
		play(s, R, "late_white_terror_list")
		check(st.influence_in("west", C) == 0 and st.influence_in("center", C) == 0 and st.influence_in("southeast", G) == 1, "白色恐怖应跨区移除且恰好两点")
	var trial = fresh()
	trial.state.set_influence("east", J, 0)
	trial.state.set_influence("north", J, 0)
	S.Factions.add_modifier(trial.state, "test", "virtual_seats", 5, H)
	play(trial, J, "mid_louis_trial")
	check(trial.state.get_vp(R) == 1 and trial.state.get_popularity(R) == 2 and S.Factions.token_in_play(trial.state, R, "louis16"), "审判应忽略虚拟票，否决给王党奖励")
	var food = fresh()
	food.state.popularity[C] = 0
	S.CardExecutor.resolve_neutral(food.state, "news_grain_price", C, food.rng)
	check(food.state.influence_in("paris_tuileries", C) == 1, "面包荒的零民心惩罚错误")
	var pact = fresh()
	play(pact, C, "late_thermidor_connection")
	pact.state.ruling = G
	for expected in [-2, -2, 0]:
		check(S.Factions.query_modifiers(pact.state, "debate", C) == expected and S.Factions.query_modifiers(pact.state, "debate", G) == 0, "热月密约目标或期限错误")
		S.TurnEngine._clear_turn_modifiers(pact.state)

func _check_decrees() -> void:
	var s = fresh()
	var st = s.state
	var base := S.War.national_strength(st)
	decree(s, "decree_conscription")
	check(S.War.national_strength(st) == base + 2 and st.national_strength_mod == 0, "征兵应仅在法令有效时增加国力")
	st.hands[R] = ["early_royal_priest", "early_royal_veto"]
	decree(s, "decree_suspects")
	check(st.hands[R].size() == 1 and S.War.national_strength(st) == base + 2, "嫌疑犯未在通过当次生效")
	decree(s, "decree_constitution")
	check(st.hands[R].is_empty() and S.War.national_strength(st) == base and st.influence_in("west",R) == 3, "法令替换不应撤销即时影响或保留征兵加成")
	st.ruling = G
	check(S.Factions.query_modifiers(st, "virtual_seats", C) == 2, "宪法颁布应只在通过时检查立宪执政")
	st.hands[R] = ["early_royal_priest"]
	decree(s, "decree_price_cap")
	check(st.hands[R].size() == 1, "被替换的嫌疑犯不应生效")
	decree(s, "decree_war_emergency")
	check(S.Factions.query_modifiers(st, "virtual_seats", C) == 0, "宪法票数在法令失效后仍然保留")

func _check_choices() -> void:
	var s = fresh()
	s.ai_factions = [J]
	play(s, J, "neutral_total_mobilization")
	s._step_choose_target()
	check(s.current_faction() == C and s.pending.options.size() == 2, "AI 打出的动员令须交给真人当权派")
	s._resolve_target_choice({"target_area":"east"})
	check(s.state.influence_in("east", C) == 1, "动员令影响归属错误")
	var bot = fresh()
	bot.ai_factions = [C]
	play(bot, J, "neutral_total_mobilization")
	check(bot._target_queue.is_empty(), "AI 当权时应自动结算动员令")
	for card in S.CardData.all_cards().values():
		if card.era not in ["early","mid","late"] or card.faction == "neutral":
			continue
		s._cur_card = card.id
		s._cur = R if card.faction != R else C
		s._choose_event_order(card.faction)
		for option in s.pending.options:
			check("·" not in option.label and "AP" not in option.label and "AP" in option.hint, "顺序信息只能出现在提示中 " + card.id)

func _check_harvest() -> void:
	var room := Room.new()
	room.join("A", "")
	room.join("B", "")
	room.slots = {R:"0", C:"1", G:"ai", J:"0", H:"1"}
	var s = fresh()
	room.game = s
	s.chronicle.enabled = true
	s.ai_factions = [G]
	s.state.neutral_draw = ["news_market_day", "news_good_harvest"]
	s._step_round_start()
	s.advance()
	for f in s.state.FACTION_IDS:
		var pid: String = room.slots[f]
		check(s.current_faction() == f and s.pending.options.size() == 3, "丰收选区顺序错误")
		check(room.events.is_empty() and s.state.neutral_draw.size() == 1, "丰收未完成就公布结果或翻下一张牌")
		var outsider := "0" if pid != "0" else "1"
		var req := {"op":"choose","index":1,"rev":room.rev}
		check(room.view(outsider,0).game.pending.options.is_empty() and room.apply(outsider,req,0) != "", "丰收允许越权代选")
		if pid == "ai":
			room.tick(room.ai_at)
		else:
			check(room.apply(pid,req,0) == "" and s.state.influence_in("center",f) == 1, "丰收选择失效")
	check(room.events.size() == 2 and room.events[0].id == "news_good_harvest" and room.events[1].id == "news_market_day" and s.pending.kind == "pick_card", "丰收后应正常翻第二张时事并补牌")
