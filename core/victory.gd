extends RefCounted
## 阶段 9 / v3.0：四条胜负判定与终局记分（祖国救星 / 波旁复辟 / 声望压倒 / 热月幸存者）。

const AreaControl := preload("res://core/area_control.gd")
const Parliament := preload("res://core/parliament/parliament.gd")
const Factions := preload("res://core/factions.gd")

const PRESTIGE_WIN_THRESHOLD := 34
const PRESTIGE_WIN_LEAD := 6

static func instant_winner(state) -> Dictionary:
	if state.enemy_advance >= 3:
		return {"winner": "royalist", "reason": "bourbon_restoration"}
	if state.war.get("at_war", false) and int(state.war.get("current_wave", 0)) >= 3:
		return {"winner": state.defense_leader, "reason": "savior_of_fatherland"}
	return {"winner": "", "reason": ""}

## v3.0 阶段记分后检查：累计 ≥28 VP 且领先第二名 ≥4 VP 立即达成【声望压倒】
static func prestige_landslide_winner(state) -> Dictionary:
	if state.scoring_mode != "v2":
		return {"winner": "", "reason": ""}
	var scores := {}
	for f in state.FACTION_IDS:
		scores[f] = state.get_vp(f)
	var ordered := _ordered_candidates(scores)
	if ordered.size() < 2:
		return {"winner": "", "reason": ""}
	var top_f := str(ordered[0])
	var second_f := str(ordered[1])
	var top_s := int(scores[top_f])
	var second_s := int(scores[second_f])
	if top_s >= PRESTIGE_WIN_THRESHOLD and (top_s - second_s) >= PRESTIGE_WIN_LEAD:
		return {"winner": top_f, "reason": "prestige_landslide", "score": top_s, "scores": final_scores(state)}
	return {"winner": "", "reason": ""}

# ---------- 记分 ----------
static func _control_score(state, faction: String) -> int:
	var score := 0
	for r in state.REGIONS.keys():
		if AreaControl.control_of(state, r) == faction:
			score += state.area_value(r)
	for d in state.DISTRICTS.keys():
		if AreaControl.control_of(state, d) == faction:
			score += 1
	if AreaControl.paris_majority_holder(state) == faction:
		score += 3 + Factions.query_modifiers(state, "paris_majority_bonus", faction)
	return score

static func final_scores(state) -> Dictionary:
	var out := {}
	if state.scoring_mode == "v2":
		for f in state.FACTION_IDS:
			out[f] = state.get_vp(f)
			for sid in state.scholar_owner.keys():
				if state.scholar_owner.get(sid, "") == f:
					if bool(state.scholar_removed.get(sid, false)):
						if int(state.scholar_research.get(sid, 0)) >= 2:
							out[f] = int(out[f]) + 1
	else:
		for f in state.FACTION_IDS:
			out[f] = _control_score(state, f) + state.get_popularity(f)
	return out

# ---------- 胜负与并列 ----------
static func _ordered_candidates(scores: Dictionary) -> Array:
	var factions: Array = scores.keys()
	factions.sort_custom(func(a, b):
		return int(scores[a]) > int(scores[b])
	)
	return factions

static func _tie_break(state, candidates: Array) -> String:
	var pm := AreaControl.paris_majority_holder(state)
	if pm != "" and pm in candidates:
		return pm
	var seats: Dictionary = Parliament.allocate_seats(state)
	var best := ""
	var best_n := -1
	for f in candidates:
		if int(seats.get(f, 0)) > best_n:
			best_n = int(seats[f])
			best = str(f)
	if best != "":
		return best
	if state.ruling in candidates:
		return state.ruling
	for f in state.FACTION_IDS:
		if f in candidates:
			return f
	return ""

static func final_winner(state, _rng = null) -> Dictionary:
	var scores: Dictionary = final_scores(state)
	var ordered: Array = _ordered_candidates(scores)
	if ordered.is_empty():
		return {"winner": "", "reason": "无候选"}
	var top_score: int = int(scores[ordered[0]])
	var top := []
	for f in ordered:
		if int(scores[f]) == top_score:
			top.append(f)
		else:
			break
	var winner: String = str(top[0]) if top.size() == 1 else _tie_break(state, top)
	return {
		"winner": winner,
		"score": top_score,
		"scores": scores,
		"reason": "热月幸存者 · 终局声望最高" if state.scoring_mode == "v2" else "终局影响力最高",
	}

static func endgame_summary(state, rng = null) -> Dictionary:
	var scores: Dictionary = final_scores(state)
	var result: Dictionary = final_winner(state, rng)
	var controls := {}
	for f in state.FACTION_IDS:
		controls[f] = {
			"regions": Parliament.influence(state, f),
			"score": scores[f],
			"popularity": state.get_popularity(f),
		}
	return {
		"winner": result.get("winner", ""),
		"reason": result.get("reason", ""),
		"scores": scores,
		"controls": controls,
		"round": state.round,
		"ruling": state.ruling,
		"terror": state.terror,
	}
