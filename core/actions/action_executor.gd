extends RefCounted
## 阶段 5 / v3.0：行动执行器（地图三动作 + 科学院两动作 + 王党/埃贝尔派系主动技 + 拉普拉斯重掷接入）。

const AreaControl := preload("res://core/area_control.gd")
const Factions := preload("res://core/factions.gd")
const Academy := preload("res://core/academy/academy.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")

# ---------- ① 铺设影响 ----------
static func place_influence(state, faction: String, area_id: String, kind: String, usage: Dictionary, free: bool = false) -> Dictionary:
	if kind == "":
		kind = AreaControl.auto_place_kind(state, faction, area_id)
	if not AreaControl.can_place(state, usage, faction, area_id, kind):
		return {"ok": false, "log": "非法铺设: " + area_id}
	var cost := 0 if free else AreaControl.placement_cost(state, faction, area_id, kind)
	var d: Dictionary = state.influence.get(area_id, {})
	d[faction] = int(d.get(faction, 0)) + 1
	state.influence[area_id] = d
	AreaControl.record_place(usage, area_id, faction)
	return {"ok": true, "log": "%s 在 %s 铺设 +1" % [state.FACTION_NAMES.get(faction, faction), _area_name(state, area_id)], "cost": cost}

# ---------- ②-A 宣传攻势·瓦解（2 AP 保底稳拆） ----------
static func remove_opponent_influence(state, faction: String, area_id: String, usage: Dictionary) -> Dictionary:
	if not AreaControl.can_remove(state, usage, faction, area_id):
		return {"ok": false, "log": "非法瓦解: " + area_id}
	var best := ""
	var best_n := 0
	for f in state.FACTION_IDS:
		if f == faction:
			continue
		if state.federalist_autonomy and f == "girondin" and state.REGIONS.has(area_id) and AreaControl.control_of(state, area_id) == "girondin":
			continue
		var n: int = state.influence_in(area_id, f)
		if n > best_n:
			best_n = n
			best = f
	if best == "" or best_n <= 0:
		return {"ok": false, "log": "无对手可瓦解"}
	var d: Dictionary = state.influence.get(area_id, {})
	d[best] = best_n - 1
	state.influence[area_id] = d
	AreaControl.record_remove(usage, area_id, faction)
	return {"ok": true, "log": "%s 强力宣传瓦解了 %s 在 %s 的 1 点影响" % [state.FACTION_NAMES.get(faction, faction), state.FACTION_NAMES.get(best, best), _area_name(state, area_id)], "cost": 2}

# ---------- ③ 煽动暴动（3 AP 掀桌） ----------
static func coup(state, faction: String, area_id: String, usage: Dictionary, rng, mods: int = 0) -> Dictionary:
	if not can_coup(state, faction, area_id, usage):
		return {"ok": false, "log": "非法暴动: " + area_id}
	var controller := AreaControl.control_of(state, area_id)
	var defender_n: int = state.influence_in(area_id, controller)
	var stable: int = state.area_stable(area_id)
	var self_n: int = state.influence_in(area_id, faction)
	var faction_mod := _coup_prop_mod("coup", faction, area_id, state)
	var roll: int = rng.roll_d6()
	var check: int = roll + self_n + faction_mod + mods - (1 if _is_terror(state) else 0)
	var rerolled := false
	if check <= stable * 2 and _try_laplace_reroll(state, faction, usage):
		roll = rng.roll_d6()
		check = roll + self_n + faction_mod + mods - (1 if _is_terror(state) else 0)
		rerolled = true
	var success := check > stable * 2

	if not usage.has("coup"):
		usage["coup"] = {}
	usage["coup"][faction] = int(usage["coup"].get(faction, 0)) + 1

	var rr_txt := "（拉普拉斯重掷）" if rerolled else ""
	if success:
		var diff := check - stable * 2
		var remove_n := maxi(1, mini(diff, defender_n))
		var d: Dictionary = state.influence.get(area_id, {})
		d[controller] = defender_n - remove_n
		var surplus := diff - remove_n
		var place_n := mini(surplus / 2, remove_n)
		if place_n > 0:
			d[faction] = int(d.get(faction, 0)) + place_n
		state.influence[area_id] = d
		if state.DISTRICTS.has(area_id):
			state.interference = clampi(state.interference + 1, 0, 8)
		if faction == "royalist":
			state.interference = clampi(state.interference + 1, 0, 8)
		var vp_txt := ""
		if faction == "hebertist" and state.DISTRICTS.has(area_id):
			var g: int = state.award_milestone_vp("hebertist", 2)
			if g > 0:
				vp_txt = "，埃贝尔获街头里程碑 +%d VP" % g
		return {
			"ok": true,
			"log": "%s 在 %s 暴动成功%s（检定 %d > %d，清除 %d、进驻 %d）%s" % [
				state.FACTION_NAMES.get(faction, faction), _area_name(state, area_id), rr_txt, check, stable * 2, remove_n, place_n, vp_txt
			],
			"cost": 3, "roll": roll, "check": check, "success": true, "remove": remove_n, "place": place_n,
		}
	else:
		if self_n > 0:
			var d: Dictionary = state.influence.get(area_id, {})
			d[faction] = self_n - 1
			state.influence[area_id] = d
		if state.DISTRICTS.has(area_id):
			state.interference = clampi(state.interference + 1, 0, 8)
		return {
			"ok": true,
			"log": "%s 在 %s 暴动被镇压%s（检定 %d ≤ %d）" % [state.FACTION_NAMES.get(faction, faction), _area_name(state, area_id), rr_txt, check, stable * 2],
			"cost": 3, "roll": roll, "check": check, "success": false,
		}

static func can_coup(state, faction: String, area_id: String, usage: Dictionary) -> bool:
	if int(usage.get("coup", {}).get(faction, 0)) >= 1:
		return false
	if state.paris_shield == area_id and faction != "constitutionalist":
		return false
	var controller := AreaControl.control_of(state, area_id)
	if controller == "" or controller == faction:
		return false
	return true

# ---------- ②-B 宣传攻势·转化（1 AP 掷骰净转化） ----------
static func propaganda(state, faction: String, area_id: String, usage: Dictionary, rng, mods: int = 0) -> Dictionary:
	if not can_propaganda(state, faction, area_id, usage):
		return {"ok": false, "log": "非法宣传: " + area_id}
	var controller := AreaControl.control_of(state, area_id)
	var defender_n: int = state.influence_in(area_id, controller)
	var self_n: int = state.influence_in(area_id, faction)
	var stable: int = state.area_stable(area_id)
	var faction_mod := _coup_prop_mod("propaganda", faction, area_id, state)
	var target := defender_n + stable + 1
	var roll: int = rng.roll_d6()
	var check: int = roll + self_n + faction_mod + mods
	var rerolled := false
	if check < target and _try_laplace_reroll(state, faction, usage):
		roll = rng.roll_d6()
		check = roll + self_n + faction_mod + mods
		rerolled = true
	var success := check >= target

	if not usage.has("propaganda"):
		usage["propaganda"] = {}
	if not usage["propaganda"].has(area_id):
		usage["propaganda"][area_id] = {}
	usage["propaganda"][area_id][faction] = int(usage["propaganda"][area_id].get(faction, 0)) + 1

	var rr_txt := "（拉普拉斯重掷）" if rerolled else ""
	if success:
		var d: Dictionary = state.influence.get(area_id, {})
		d[controller] = defender_n - 1
		d[faction] = self_n + 1
		state.influence[area_id] = d
		return {
			"ok": true,
			"log": "%s 在 %s 宣传转化成功%s（%d ≥ %d，%s -1 / 己方 +1）" % [
				state.FACTION_NAMES.get(faction, faction), _area_name(state, area_id), rr_txt, check, target, state.FACTION_NAMES.get(controller, controller)
			],
			"cost": 1, "roll": roll, "check": check, "success": true,
		}
	else:
		return {
			"ok": true,
			"log": "%s 在 %s 宣传未果%s（%d < %d）" % [state.FACTION_NAMES.get(faction, faction), _area_name(state, area_id), rr_txt, check, target],
			"cost": 1, "roll": roll, "check": check, "success": false,
		}

static func can_propaganda(state, faction: String, area_id: String, usage: Dictionary) -> bool:
	if int(usage.get("propaganda", {}).get(area_id, {}).get(faction, 0)) >= 2:
		return false
	if state.paris_shield == area_id and faction != "constitutionalist":
		return false
	var controller := AreaControl.control_of(state, area_id)
	if state.federalist_autonomy and controller == "girondin" and state.REGIONS.has(area_id) and faction != "girondin":
		return false
	if state.influence_in(area_id, faction) <= 0:
		return false
	if controller == "" or controller == faction:
		return false
	return true

# ---------- ④ 资助研究 & ⑤ 延揽学者 ----------
static func research(state, faction: String, scholar_id: String, usage: Dictionary, rng, burn_popularity := false) -> Dictionary:
	var res: Dictionary = Academy.research(state, faction, scholar_id, usage, rng, burn_popularity, false)
	if res.get("ok", false):
		res["cost"] = 1
	return res

static func recruit(state, faction: String, usage: Dictionary, chosen_sid: String = "") -> Dictionary:
	return Academy.recruit(state, faction, usage, chosen_sid)

# ---------- 派系专属主动能力（0 AP，每回合限 1 次） ----------
## 王党主动【乞求外援】：弃 1 张手牌 → 干涉轨 +1
static func can_beg_foreign_aid(state, faction: String, usage: Dictionary) -> bool:
	if faction != "royalist":
		return false
	if int(usage.get("faction_skill", {}).get("royalist", 0)) >= 1:
		return false
	return (state.hands.get("royalist", []) as Array).size() >= 1

static func beg_foreign_aid(state, card_id: String, usage: Dictionary) -> Dictionary:
	if not can_beg_foreign_aid(state, "royalist", usage):
		return {"ok": false, "log": "无法发动乞求外援"}
	var hand: Array = state.hands.get("royalist", [])
	var cid := card_id if (card_id in hand) else str(hand[0])
	DeckManager.discard_hand_card(state, "royalist", cid)
	state.interference = clampi(state.interference + 1, 0, 8)
	if not usage.has("faction_skill"):
		usage["faction_skill"] = {}
	usage["faction_skill"]["royalist"] = 1
	return {"ok": true, "log": "王党发动主动技【乞求外援】：弃 1 牌，干涉轨升至 %d/8" % state.interference, "cost": 0}

## 埃贝尔主动【街头骚动】：弃 2 张手牌 → 任一巴黎区移除对手 1 并 +1 己方
static func can_street_agitate(state, faction: String, usage: Dictionary) -> bool:
	if faction != "hebertist":
		return false
	if int(usage.get("faction_skill", {}).get("hebertist", 0)) >= 1:
		return false
	if (state.hands.get("hebertist", []) as Array).size() < 2:
		return false
	for d in state.DISTRICTS.keys():
		if state.paris_shield == d:
			continue
		for f in state.FACTION_IDS:
			if f != "hebertist" and state.influence_in(d, f) > 0:
				return true
	return false

static func street_agitate(state, area_id: String, usage: Dictionary) -> Dictionary:
	if not can_street_agitate(state, "hebertist", usage):
		return {"ok": false, "log": "无法发动街头骚动"}
	if not state.DISTRICTS.has(area_id) or state.paris_shield == area_id:
		return {"ok": false, "log": "该巴黎区受护盾保护或无效"}
	var best := ""
	var best_n := 0
	for f in state.FACTION_IDS:
		if f != "hebertist" and state.influence_in(area_id, f) > best_n:
			best_n = state.influence_in(area_id, f)
			best = f
	if best == "":
		return {"ok": false, "log": "该区无对手影响"}
	for i in range(2):
		var hand: Array = state.hands.get("hebertist", [])
		if not hand.is_empty():
			DeckManager.discard_hand_card(state, "hebertist", str(hand[0]))
	state.set_influence(area_id, best, best_n - 1)
	state.set_influence(area_id, "hebertist", state.influence_in(area_id, "hebertist") + 1)
	if not usage.has("faction_skill"):
		usage["faction_skill"] = {}
	usage["faction_skill"]["hebertist"] = 1
	return {
		"ok": true,
		"log": "埃贝尔发动主动技【街头骚动】：弃 2 牌，在 %s 驱逐 %s 1 点并 +1 己方" % [_area_name(state, area_id), state.FACTION_NAMES.get(best, best)],
		"cost": 0,
	}

# ---------- 辅助 ----------
static func _try_laplace_reroll(state, faction: String, usage: Dictionary) -> bool:
	if Factions.query_modifiers(state, "nonwar_reroll", faction) <= 0:
		return false
	if not usage.has("laplace_reroll"):
		usage["laplace_reroll"] = {}
	if int(usage["laplace_reroll"].get(faction, 0)) >= 1:
		return false
	usage["laplace_reroll"][faction] = 1
	return true

static func _area_name(state, area_id: String) -> String:
	if state.REGIONS.has(area_id):
		return str(state.REGIONS[area_id]["name"])
	if state.DISTRICTS.has(area_id):
		return str(state.DISTRICTS[area_id]["name"])
	return area_id

static func _coup_prop_mod(kind: String, faction: String, area_id: String, state) -> int:
	var is_paris: bool = state.DISTRICTS.has(area_id)
	var is_west_or_center := (area_id == "west" or area_id == "center")
	var is_southwest_or_southeast := (area_id == "southwest" or area_id == "southeast")
	if kind == "coup":
		if faction == "royalist" and is_west_or_center:
			return 1
		if faction == "girondin" and is_southwest_or_southeast:
			return 1
		if faction == "hebertist" and is_paris:
			return 1
	else:
		if faction == "royalist" and is_west_or_center:
			return 1
		if faction == "constitutionalist" and is_paris:
			return 1
		if faction == "girondin" and is_southwest_or_southeast:
			return 1
		if faction == "jacobin" and not is_paris:
			return 1
		if faction == "hebertist" and is_paris:
			return 1
	return 0

static func _is_terror(state) -> bool:
	if state.has_method("is_high_terror"):
		return state.is_high_terror()
	return state.round >= 5 or state.terror_active

static func new_action_usage() -> Dictionary:
	return AreaControl.new_usage()
