extends RefCounted
## 阶段 8 / v3.0：六回合总机（A–F）。
##   A 时事 → B 渐进注入/本命卡进化回手/补至 4(5) 张 → C 行动 → D 议会(含热月表决) → E 战争 → F 留 1 牌/记分/达标即胜检查。

const DeckManager := preload("res://core/cards/deck_manager.gd")
const CardData := preload("res://core/cards/card_data.gd")
const CardExecutor := preload("res://core/cards/card_executor.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")
const ActionPhase := preload("res://core/actions/action_phase.gd")
const Parliament := preload("res://core/parliament/parliament.gd")
const War := preload("res://core/war/war.gd")
const Factions := preload("res://core/factions.gd")
const AreaControl := preload("res://core/area_control.gd")
const Victory := preload("res://core/victory.gd")

const HAND_LIMIT := DeckManager.HARD_HAND_CAP

static func run_game(state, rng, auto := true) -> Dictionary:
	var logs := []
	while state.round <= 6:
		var snap_before: Dictionary = state.snapshot()
		var round_log := run_round(state, rng, auto)
		round_log["snapshot_before"] = snap_before
		logs.append(round_log)
		var rvic: Dictionary = round_log.get("victory", {})
		if str(rvic.get("winner", "")) != "":
			return {"ok": true, "logs": logs, "victory": rvic}
		var vic: Dictionary = Victory.instant_winner(state)
		if vic.get("winner", "") != "":
			return {"ok": true, "logs": logs, "victory": vic}
	var final: Dictionary = Victory.final_winner(state, rng)
	return {"ok": true, "logs": logs, "victory": final}

static func run_round(state, rng, auto := true) -> Dictionary:
	var log := {"round": state.round, "phases": []}
	var a_res := run_A(state, rng, auto)
	log["phases"].append(a_res)
	var b_res := run_B(state, rng, auto)
	log["phases"].append(b_res)
	var c_res := run_C(state, rng, auto)
	log["phases"].append(c_res)
	var d_res := run_D(state, rng, auto)
	log["phases"].append(d_res)
	var e_res := run_E(state, rng, auto)
	log["phases"].append(e_res)
	if str(e_res.get("victory", {}).get("winner", "")) != "":
		log["victory"] = e_res["victory"]
		return log
	var f_res := run_F(state, rng, auto)
	log["phases"].append(f_res)
	if str(f_res.get("victory", {}).get("winner", "")) != "":
		log["victory"] = f_res["victory"]
	return log

static func check_victory(state) -> Dictionary:
	return Victory.instant_winner(state)

# ---------- A 时事 ----------
static func run_A(state, rng, _auto := true) -> Dictionary:
	var events := []
	for i in range(2):
		var card_id: String = DeckManager.draw_neutral(state, rng)
		if card_id == "":
			events.append({"log": "时事牌堆为空"})
			break
		var res: Dictionary = CardExecutor.resolve_neutral(state, card_id, state.ruling, rng)
		_resolve_decisions(state, rng, res.get("decisions", []))
		events.append({"card": card_id, "result": res})
	return {"phase": "A", "ok": true, "events": events}

# ---------- B 渐进混洗与发牌 ----------
static func run_B(state, rng, auto := true) -> Dictionary:
	if state.round == 3:
		DeckManager.inject_era(state, CardData.ERA_MID, rng)
	elif state.round == 5:
		DeckManager.inject_era(state, CardData.ERA_LATE, rng)
	DeckManager.refresh_home_cards(state)
	for f in state.FACTION_IDS:
		DeckManager.draw_up(state, f, rng)
	_enforce_hand_limits(state, rng, auto)
	return {"phase": "B", "ok": true}

static func _enforce_hand_limits(state, _rng = null, _auto := true) -> void:
	var limit: int = DeckManager.HARD_HAND_CAP
	for f in state.FACTION_IDS:
		var hand: Array = state.hands.get(f, [])
		while hand.size() > limit:
			var cid: String = str(hand[0])
			DeckManager.discard_hand_card(state, f, cid)
			hand = state.hands.get(f, [])

static func _draw_n(state, faction: String, n: int, rng) -> int:
	var drawn := 0
	for i in range(n):
		if DeckManager.draw_one(state, faction, rng) == "":
			break
		drawn += 1
	_enforce_hand_limits(state, rng, true)
	return drawn

static func _discard_n(state, faction: String, n: int) -> int:
	var discarded := 0
	for i in range(n):
		var hand: Array = state.hands.get(faction, [])
		if hand.is_empty():
			break
		DeckManager.discard_hand_card(state, faction, str(hand[0]))
		discarded += 1
	return discarded

static func _resolve_decisions(state, rng, decisions: Array) -> void:
	for d in decisions:
		var t: String = str(d.get("type", ""))
		match t:
			"draw":
				_draw_n(state, str(d.get("faction", "")), int(d.get("n", 0)), rng)
			"self_remove_influence":
				CardEffects._remove_spread(state, str(d.get("faction", "")), int(d.get("n", 0)))
			"discard":
				_discard_n(state, str(d.get("faction", "")), int(d.get("n", 0)))

# ---------- C 行动 ----------
static func run_C(state, rng, auto := true) -> Dictionary:
	var res: Dictionary = ActionPhase.run_phase(state, rng, auto)
	return {"phase": "C", "ok": true, "result": res}

# ---------- D 议会 ----------
static func run_D(state, rng, _auto := true) -> Dictionary:
	var res: Dictionary = Parliament.run_phase(state, rng)
	return {"phase": "D", "ok": true, "result": res}

# ---------- E 战争 ----------
static func run_E(state, rng, _auto := true) -> Dictionary:
	if not state.war.get("at_war", false) and state.round < 3:
		return {"phase": "E", "ok": true, "result": {"ok": true, "logs": []}}
	var res: Dictionary = War.run_phase(state, rng)
	for entry in res.get("logs", []):
		if str(entry.get("victory", "")) != "":
			return {"phase": "E", "ok": true, "result": res, "victory": {"winner": str(entry.get("winner", "")), "reason": str(entry.get("victory", ""))}}
	var iv := Victory.instant_winner(state)
	if str(iv.get("winner", "")) != "":
		return {"phase": "E", "ok": true, "result": res, "victory": iv}
	return {"phase": "E", "ok": true, "result": res}

# ---------- F 回合末 ----------
static func run_F(state, _rng, _auto := true) -> Dictionary:
	# 1) 隔夜留牌：每派至多保留 1 张手牌蓄谋
	for f in state.FACTION_IDS:
		DeckManager.trim_overnight_hand(state, f)
	# 2) 持续限价法令：当权派 +1 民心
	if Factions.query_modifiers(state, "decree_pop_ruling") > 0 and state.ruling != "":
		var cap := Factions.popularity_cap(state, state.ruling)
		state.popularity[state.ruling] = clampi(state.get_popularity(state.ruling) + 1, 0, cap)
	# 3) 第 2 回合起干涉轨 +1
	if state.round >= 2:
		state.interference = clampi(state.interference + 1, 0, 8)
	# 4) 阶段记分（第 2/4/6 回合）与声望压倒即时胜检查
	var victory := {}
	if state.round == 2 or state.round == 4 or state.round == 6:
		_score(state)
		if state.round == 2 or state.round == 4:
			var land := Victory.prestige_landslide_winner(state)
			if str(land.get("winner", "")) != "":
				victory = land
				state.game_ended = true
	_clear_turn_modifiers(state)
	if state.has_method("reset_turn_flags"):
		state.reset_turn_flags()
	state.round += 1
	return {"phase": "F", "ok": true, "victory": victory}

static func _score(state) -> void:
	if state.scoring_mode != "v2":
		return
	for f in state.FACTION_IDS:
		var gained := 0
		for r in state.REGIONS.keys():
			if AreaControl.control_of(state, r) == f:
				gained += state.area_value(r)
		for d in state.DISTRICTS.keys():
			if AreaControl.control_of(state, d) == f:
				gained += 1
		if AreaControl.paris_majority_holder(state) == f:
			gained += 3 + Factions.query_modifiers(state, "paris_majority_bonus", f)
		# v3.0 五派战略态势非对称里程碑加分：
		# 1) 王党稳守西部且干涉轨 ≥ 4 → 反革命割据 +2 VP
		if f == "royalist" and AreaControl.control_of(state, "west") == "royalist" and state.interference >= 4:
			gained += 2
		# 2) 立宪派维持温和法统（民心 ≥ 2）→ 宪政秩序奖 +3 VP
		if f == "constitutionalist" and state.get_popularity("constitutionalist") >= 2:
			gained += 3
		# 3) 雅各宾全国俱乐部支部网络（共和国期第 4/6 回合控制合计 ≥ 2 区域，或实现城乡同盟）→ +3 VP
		if f == "jacobin":
			var j_areas := AreaControl.controlled_regions(state, "jacobin").size() + AreaControl.districts_controlled(state, "jacobin")
			if (state.round >= 4 and j_areas >= 2) or (AreaControl.controlled_regions(state, "jacobin").size() >= 1 and AreaControl.districts_controlled(state, "jacobin") >= 1):
				gained += 3
		# 4) 埃贝尔掌控巴黎多数 → 巴黎公社霸权额外 +2 VP
		if f == "hebertist" and AreaControl.paris_majority_holder(state) == "hebertist":
			gained += 2
		if state.round == 6:
			gained += state.get_popularity(f)
		state.set_vp(f, state.get_vp(f) + gained)

static func _clear_turn_modifiers(state) -> void:
	var keep := []
	for m in state.modifiers:
		var d := str(m.get("duration", ""))
		if d == "turn":
			continue
		if d == "next_round":
			m["duration"] = "turn"
		keep.append(m)
	state.modifiers = keep
