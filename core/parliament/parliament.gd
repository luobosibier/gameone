extends RefCounted
## 阶段 6 / v3.0：议会阶段（D）。
##   * 废除 21 席最大余数法小数计算 → 直观代表票池（外省价值 + 巴黎区 + 立宪被动 2 票 + 虚拟票）
##   * 第 6 回合且恐怖轨 ≥ 3 时触发【热月政变表决】（立宪平原派票效翻倍）
##   * 辩论支持选定人物、选定胜利奖励区域、拉格朗日/丹东免费重掷、孔多塞平局优先、埃贝尔巴黎奖励
##   * 法令支持当权派「抽 2 选 1 提案」、王室否决权（王党 +2 VP）、否决反革命里程碑（王党 +1 VP）

const AreaControl := preload("res://core/area_control.gd")
const Factions := preload("res://core/factions.gd")
const CardData := preload("res://core/cards/card_data.gd")
const CardExecutor := preload("res://core/cards/card_executor.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")

const CONSTITUTIONALIST_PASSIVE_VOTES := 2

# ---------- 直观代表票池 ----------
static func influence(state, faction: String) -> int:
	var total := 0
	for r in state.REGIONS.keys():
		if AreaControl.control_of(state, r) == faction:
			total += state.area_value(r)
	for d in state.DISTRICTS.keys():
		if AreaControl.control_of(state, d) == faction:
			total += 1
	if faction == "constitutionalist":
		total += CONSTITUTIONALIST_PASSIVE_VOTES
	total += Factions.query_modifiers(state, "virtual_seats", faction)
	return maxi(0, total)

static func allocate_seats(state) -> Dictionary:
	var seats := {}
	for f in state.FACTION_IDS:
		seats[f] = influence(state, f)
	return seats

static func ruling_faction(state, seats: Dictionary) -> String:
	var max_seats := 0
	for f in state.FACTION_IDS:
		max_seats = maxi(max_seats, int(seats.get(f, 0)))
	if max_seats <= 0:
		return state.ruling if state.ruling != "" else "constitutionalist"
	var top: Array = []
	for f in state.FACTION_IDS:
		if int(seats.get(f, 0)) == max_seats:
			top.append(f)
	if top.size() == 1:
		return str(top[0])
	if state.ruling in top:
		return state.ruling
	var best := ""
	var best_elo := -1
	for f in top:
		var elo: int = Factions.total_eloquence(state, str(f))
		if elo > best_elo:
			best_elo = elo
			best = str(f)
	return best

# ---------- 第 6 回合【热月政变表决】 ----------
static func should_run_thermidor(state) -> bool:
	return state.round == 6 and state.terror >= 3 and not state.thermidor_done and state.ruling != ""

static func resolve_thermidor_vote(state, seats: Dictionary, votes: Dictionary = {}) -> Dictionary:
	state.thermidor_done = true
	var tyrant: String = state.ruling
	var tyrant_votes: int = int(seats.get(tyrant, 0))
	var rebel_votes := 0
	var rebels_yes: Array = []

	for f in state.FACTION_IDS:
		if f == tyrant:
			continue
		var want_overthrow: bool = bool(votes.get(f, true))
		if want_overthrow:
			var w: int = int(seats.get(f, 0))
			if f == "constitutionalist":
				w *= 2  # 立宪“沼泽平原派”在热月表决中票效翻倍！
			rebel_votes += w
			rebels_yes.append(f)

	if rebel_votes > tyrant_votes:
		# 推翻当权独裁派！处决其首枚在场核心算子，扣 3 VP、1 民心，恐怖清零
		var executed_name := ""
		for pid in state.FACTION_PERSONS.get(tyrant, []):
			if Factions.token_in_play(state, tyrant, str(pid)):
				executed_name = str(Factions.token_info(tyrant, str(pid)).get("name", pid))
				Factions.remove_person(state, tyrant, str(pid))
				break
		state.set_vp(tyrant, maxi(0, state.get_vp(tyrant) - 3))
		_add_popularity(state, tyrant, -1)
		state.terror = 0
		state.terror_active = false

		var next_ruling := ""
		var best_s := -1
		for rf in rebels_yes:
			state.set_vp(str(rf), state.get_vp(str(rf)) + 1)
			if str(rf) == "constitutionalist":
				_add_popularity(state, "constitutionalist", 1)
			var rs: int = int(seats.get(rf, 0))
			if rs > best_s:
				best_s = rs
				next_ruling = str(rf)
		if next_ruling == "":
			next_ruling = "constitutionalist" if tyrant != "constitutionalist" else "girondin"
		state.ruling = next_ruling
		if state.war.get("at_war", false):
			state.defense_leader = next_ruling
		var exec_txt := ("，%s 被送上断头台" % executed_name) if executed_name != "" else ""
		return {
			"ok": true,
			"overthrown": true,
			"tyrant": tyrant,
			"new_ruling": next_ruling,
			"rebel_votes": rebel_votes,
			"tyrant_votes": tyrant_votes,
			"log": "【热月九日政变成功】（反抗票 %d vs 执政票 %d）：%s 倒台（-3 VP、-1 民心%s），倒戈各派 +1 VP，%s 接掌政权！" % [
				rebel_votes, tyrant_votes, state.FACTION_NAMES.get(tyrant, tyrant), exec_txt, state.FACTION_NAMES.get(next_ruling, next_ruling)
			],
		}
	else:
		state.set_vp(tyrant, state.get_vp(tyrant) + 2)
		return {
			"ok": true,
			"overthrown": false,
			"tyrant": tyrant,
			"rebel_votes": rebel_votes,
			"tyrant_votes": tyrant_votes,
			"log": "【热月弹劾被挫败】（反抗票 %d ≤ 执政票 %d）：%s 铁腕稳固政权（+2 VP）！" % [
				rebel_votes, tyrant_votes, state.FACTION_NAMES.get(tyrant, tyrant)
			],
		}

# ---------- 辩论 ----------
static func challenge_order(state, seats: Dictionary) -> Array:
	var order: Array = state.FACTION_IDS.duplicate()
	order.sort_custom(func(a, b):
		if int(seats.get(a, 0)) != int(seats.get(b, 0)):
			return int(seats.get(a, 0)) < int(seats.get(b, 0))
		return state.FACTION_IDS.find(a) < state.FACTION_IDS.find(b)
	)
	var out: Array = []
	for f in order:
		if out.is_empty() or out[0] != f:
			out.append(f)
		if out.size() >= 2:
			break
	return out

static func available_debaters(state, faction: String) -> Array:
	var out: Array = []
	for pid in state.FACTION_PERSONS.get(faction, []):
		if Factions.token_in_play(state, faction, str(pid)) and not Factions.token_debated(state, faction, str(pid)):
			out.append(str(pid))
	return out

static func _pick_debater(state, faction: String, preferred := "") -> String:
	var avail := available_debaters(state, faction)
	if avail.is_empty():
		return ""
	if preferred != "" and preferred in avail:
		return preferred
	# 默认派辩才最高的可用算子出场
	var best := str(avail[0])
	var best_elo := -1
	for pid in avail:
		var elo := Factions.token_eloquence(faction, str(pid))
		if elo > best_elo:
			best_elo = elo
			best = str(pid)
	return best

static func _find_debate_target(state, faction: String) -> Dictionary:
	for opp in state.FACTION_IDS:
		if opp == faction:
			continue
		for area in _candidate_areas(state, faction):
			if state.influence_in(area, opp) > 0:
				return {"opponent": opp, "area": area}
	return {}

static func _candidate_areas(state, faction: String) -> Array:
	var out: Array = []
	for r in state.REGIONS.keys():
		if state.influence_in(r, faction) > 0:
			out.append(r)
	for d in state.DISTRICTS.keys():
		if state.influence_in(d, faction) > 0:
			out.append(d)
	return out

static func _add_popularity(state, faction: String, n: int) -> void:
	if faction == "" or not (faction in state.FACTION_IDS):
		return
	var cap: int = Factions.popularity_cap(state, faction)
	state.popularity[faction] = clampi(int(state.popularity.get(faction, 1)) + n, 0, cap)

static func _place_influence_ignore_cap(state, area: String, faction: String) -> void:
	if area == "" or faction == "":
		return
	state.set_influence(area, faction, state.influence_in(area, faction) + 1)

static func _has_free_debate_reroll(state, faction: String) -> bool:
	return Factions.query_modifiers(state, "debate_reroll", faction) > 0 or Factions.query_modifiers(state, "nonwar_reroll", faction) > 0

static func _resolve_debate(state, challenger: String, defender: String, area: String, seats: Dictionary, rng, allow_reroll := false, c_choice := "", d_choice := "", defer_place := false) -> Dictionary:
	var c_token: String = _pick_debater(state, challenger, c_choice)
	var d_token: String = _pick_debater(state, defender, d_choice)
	if c_token == "" or d_token == "":
		return {"ok": false, "log": "无可用辩论人物算子", "cancelled": true}

	Factions.set_token_debated(state, challenger, c_token, true)
	Factions.set_token_debated(state, defender, d_token, true)

	var c_elo: int = Factions.token_eloquence(challenger, c_token)
	var d_elo: int = Factions.token_eloquence(defender, d_token)
	var c_seat_mod: int = int(seats.get(challenger, 0)) / 4
	var d_seat_mod: int = int(seats.get(defender, 0)) / 4
	var c_fac_mod: int = Factions.debate_mod(state, challenger, state.round)
	var d_fac_mod: int = Factions.debate_mod(state, defender, state.round)

	var c_roll: int = rng.roll_d6()
	var d_roll: int = rng.roll_d6()
	var c_total: int = c_roll + c_elo + c_seat_mod + c_fac_mod
	var d_total: int = d_roll + d_elo + d_seat_mod + d_fac_mod

	var c_rerolled := false
	var d_rerolled := false
	# 1) 免费重掷（拉格朗日 / 拉普拉斯 / 丹东）
	if c_total < d_total and _has_free_debate_reroll(state, challenger):
		c_roll = rng.roll_d6()
		c_total = c_roll + c_elo + c_seat_mod + c_fac_mod
		c_rerolled = true
	elif allow_reroll and c_total < d_total and state.get_popularity(challenger) > 1:
		c_roll = rng.roll_d6()
		c_total = c_roll + c_elo + c_seat_mod + c_fac_mod
		c_rerolled = true
		_add_popularity(state, challenger, -1)

	if d_total < c_total and _has_free_debate_reroll(state, defender):
		d_roll = rng.roll_d6()
		d_total = d_roll + d_elo + d_seat_mod + d_fac_mod
		d_rerolled = true
	elif allow_reroll and d_total < c_total and state.get_popularity(defender) > 1:
		d_roll = rng.roll_d6()
		d_total = d_roll + d_elo + d_seat_mod + d_fac_mod
		d_rerolled = true
		_add_popularity(state, defender, -1)

	var winner: String = ""
	if c_total > d_total:
		winner = challenger
	elif d_total > c_total:
		winner = defender
	else:
		# 平局：孔多塞【理性之光】与立宪【中庸之道】；冲突时挑战者优先
		var c_cond := Factions.query_modifiers(state, "condorcet_tie_win", challenger) > 0
		var d_cond := Factions.query_modifiers(state, "condorcet_tie_win", defender) > 0
		if c_cond:
			winner = challenger
		elif challenger == "constitutionalist":
			winner = "constitutionalist"
		elif d_cond:
			winner = defender
		elif defender == "constitutionalist":
			winner = "constitutionalist"

	var vp_gained := 0
	if winner != "":
		if not defer_place:
			_place_influence_ignore_cap(state, area, winner)
		_add_popularity(state, winner, 1)
		var loser: String = defender if winner == challenger else challenger
		if loser == state.ruling:
			_add_popularity(state, winner, 1)
		# 立宪专属【宪政秩序里程碑】；雅各宾山岳派演说里程碑（击败当权派或共和国期辩论获胜 +1 VP）
		if winner == "constitutionalist":
			vp_gained = state.award_milestone_vp("constitutionalist", 1)
		elif winner == "jacobin" and (loser == state.ruling or state.round >= 3):
			vp_gained = state.award_milestone_vp("jacobin", 1)
		# 埃贝尔算子额外奖励：获胜在巴黎 +1
		if winner == "hebertist" and Factions.query_modifiers(state, "hebert_debate_win_paris", "hebertist") > 0:
			var pd := CardEffects._pick_best_place_area(state, "hebertist", Array(state.DISTRICTS.keys()))
			_place_influence_ignore_cap(state, pd, "hebertist")

	return {
		"ok": true,
		"challenger": challenger,
		"defender": defender,
		"c_token": c_token,
		"d_token": d_token,
		"area": area,
		"c_roll": c_roll,
		"d_roll": d_roll,
		"c_total": c_total,
		"d_total": d_total,
		"winner": winner,
		"vp_gained": vp_gained,
		"rerolled": {"challenger": c_rerolled, "defender": d_rerolled},
	}

static func run_debates(state, seats: Dictionary, rng, refusers := {}) -> Array:
	var order: Array = challenge_order(state, seats)
	var logs: Array = []
	for challenger in order:
		if available_debaters(state, challenger).is_empty():
			continue
		var target: Dictionary = _find_debate_target(state, challenger)
		if target.is_empty():
			logs.append({"ok": false, "log": "%s 找不到辩论议题" % challenger})
			continue
		var defender: String = target["opponent"]
		var area: String = target["area"]
		if refusers.get(defender, false) or available_debaters(state, defender).is_empty():
			_add_popularity(state, challenger, 1)
			logs.append({"ok": true, "challenger": challenger, "defender": defender, "refused": true, "winner": challenger})
			continue
		var res: Dictionary = _resolve_debate(state, challenger, defender, area, seats, rng, false)
		logs.append(res)
	return logs

# ---------- 法令 ----------
static func _is_persistent_decree(card_id: String) -> bool:
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	return "persistent" in card.get("tags", []) or str(card.get("effect_params", {}).get("duration", "")) == "persistent"

static func _clear_decree_modifiers(state, decree_id: String) -> void:
	Factions.remove_modifier_source(state, decree_id)
	Factions.remove_modifier_source(state, decree_id + "_ns")
	Factions.remove_modifier_source(state, decree_id + "_debate")

static func run_decree_vote(state, seats: Dictionary, rng, votes := {}, chosen_id := "") -> Dictionary:
	var chosen := chosen_id
	if chosen == "":
		chosen = DeckManager.draw_decree(state, rng)
	if chosen == "":
		return {"ok": true, "passed": false, "log": "无法令可抽"}

	var yes_seats := 0
	var no_seats := 0
	for f in state.FACTION_IDS:
		if bool(votes.get(f, true)):
			yes_seats += int(seats.get(f, 0))
		else:
			no_seats += int(seats.get(f, 0))
	var passed := yes_seats > no_seats
	var vetoed := false
	var royal_vp := 0

	# 王室否决权：作废已通过法令，干涉 +1，王党获反革命里程碑 +2 VP
	if passed and Factions.query_modifiers(state, "decree_veto", "royalist") > 0:
		passed = false
		vetoed = true
		Factions.remove_modifier_source(state, "early_royal_veto")
		Factions.remove_modifier_source(state, "home_royal_veto")
		Factions.remove_modifier_source(state, "abil_louis16_veto")
		state.interference = clampi(state.interference + 1, 0, 8)
		royal_vp = state.award_milestone_vp("royalist", 2)

	if passed:
		var dres: Dictionary = CardExecutor.resolve_decree(state, chosen)
		# 处理法令附带的抽牌/自损决策
		for d in dres.get("decisions", []):
			if str(d.get("type", "")) == "draw":
				for i in range(int(d.get("n", 0))):
					DeckManager.draw_one(state, str(d.get("faction", "")), rng)
			elif str(d.get("type", "")) == "self_remove_influence":
				CardEffects._remove_spread(state, str(d.get("faction", "")), int(d.get("n", 0)))
		if _is_persistent_decree(chosen):
			if state.active_decrees.size() >= 2:
				var old_id := str(state.active_decrees.pop_front())
				_clear_decree_modifiers(state, old_id)
			state.active_decrees.append(chosen)
		# 专属里程碑：和平宪政期立法通过 → 立宪 +1 VP；雅各宾执政通过法令 → 雅各宾 +1 VP
		if state.terror <= 2 and chosen != "decree_constitution":
			state.award_milestone_vp("constitutionalist", 1)
		if state.ruling == "jacobin":
			state.award_milestone_vp("jacobin", 1)
		# 持续嫌疑犯法令生效：当权派令手牌最多的对手弃 1 牌
		if Factions.query_modifiers(state, "decree_discard_after_parliament") > 0:
			var target := CardEffects._richest_opponent(state, state.ruling, true)
			if target != "":
				var th: Array = state.hands.get(target, [])
				if not th.is_empty():
					DeckManager.discard_hand_card(state, target, str(th[0]))
		return {"ok": true, "passed": true, "card": chosen, "yes_seats": yes_seats, "no_seats": no_seats, "vetoed": false, "log": dres.get("log", "")}
	else:
		state.decree_discard.append(chosen)
		if not vetoed:
			_add_popularity(state, state.ruling, -1)
			royal_vp = state.award_milestone_vp("royalist", 1)
		return {"ok": true, "passed": false, "card": chosen, "yes_seats": yes_seats, "no_seats": no_seats, "vetoed": vetoed, "royal_vp": royal_vp}

static func run_phase(state, rng) -> Dictionary:
	Factions.reset_debated(state)
	var seats: Dictionary = allocate_seats(state)
	var thermidor := {}
	if should_run_thermidor(state):
		# 先对第 6 回合实际执政的原当权派进行热月政变表决，避免未执政者刚凭最高票上台即被斩首
		thermidor = resolve_thermidor_vote(state, seats)
		seats = allocate_seats(state)
	else:
		var new_ruling: String = ruling_faction(state, seats)
		state.ruling = new_ruling
		if state.war.get("at_war", false):
			state.defense_leader = new_ruling
	var debates: Array = run_debates(state, seats, rng)
	var decree: Dictionary = run_decree_vote(state, seats, rng)
	return {"ok": true, "seats": seats, "ruling": state.ruling, "thermidor": thermidor, "debates": debates, "decree": decree}
