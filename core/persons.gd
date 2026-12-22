extends RefCounted
## 阶段 12 / v3.0：15 位历史人物算子一次性能力（支持真交互选区/选对手，并修复平局改胜/重掷/开战民心钩子）。

const Factions := preload("res://core/factions.gd")
const AreaControl := preload("res://core/area_control.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")

static func can_use(state, faction: String, token_id: String) -> bool:
	if not Factions.token_in_play(state, faction, token_id):
		return false
	return not Factions.token_flipped(state, faction, token_id)

static func available_tokens(state, faction: String) -> Array:
	var out := []
	for pid in state.FACTION_PERSONS.get(faction, []):
		if can_use(state, faction, pid):
			out.append(pid)
	return out

static func _place(state, area: String, faction: String, n: int) -> void:
	state.set_influence(area, faction, state.influence_in(area, faction) + n)

static func use(state, faction: String, token_id: String, _rng = null, interactive := false) -> Dictionary:
	if not can_use(state, faction, token_id):
		return {"ok": false, "log": "该算子能力不可用", "decisions": []}
	var info: Dictionary = Factions.token_info(faction, token_id)
	var name := str(info.get("name", token_id))
	Factions.set_person_flipped(state, faction, token_id, true)

	var districts := Array(state.DISTRICTS.keys())
	var others: Array = []
	for f in state.FACTION_IDS:
		if f != faction:
			others.append(f)

	match token_id:
		"louis16":
			state.interference = clampi(state.interference + 1, 0, 8)
			Factions.add_modifier(state, "abil_louis16_veto", "decree_veto", 1, "royalist", "", "turn")
			Factions.remove_person(state, faction, token_id)
			state.home_evolved["royalist"] = true
			if interactive:
				return {
					"ok": true,
					"log": "王党发动【路易十六·御断】：获本回合法令否决权、干涉 +1（请选择迫使其弃 1 牌的对手；路易十六随后退场）",
					"decisions": [{
						"type": "pick_opponent_discard",
						"faction": faction,
						"factions": others,
						"n": 1,
						"prompt": "【御断】请选择要迫使其弃 1 张牌的对手",
					}],
				}
			var victim := CardEffects._richest_opponent(state, faction, true)
			var dec := []
			if victim != "" and (state.hands.get(victim, []) as Array).size() > 0:
				dec.append({"type": "discard", "faction": victim, "n": 1})
			return {"ok": true, "log": "王党发动【路易十六·御断】：获本回合否决权、干涉 +1，令 %s 弃 1 牌（路易十六退场）" % state.FACTION_NAMES.get(victim, victim), "decisions": dec}

		"marie_antoinette":
			state.interference = clampi(state.interference + 2, 0, 8)
			return {"ok": true, "log": "王党发动【玛丽·安托瓦内特】凡尔赛的回声：干涉轨 +2", "decisions": []}

		"mirabeau":
			Factions.add_modifier(state, "abil_mirabeau", "debate", 3, faction, "", "turn")
			return {"ok": true, "log": "王党发动【米拉波】雄狮之辩：本回合辩论 +3", "decisions": []}

		"la_fayette":
			if interactive:
				return {
					"ok": true,
					"log": "立宪派发动【拉法耶特】国民自卫军司令（请选定两处不同巴黎区各 +1）",
					"decisions": [
						{"type": "pick_area_place", "faction": faction, "areas": districts.duplicate(), "n": 1, "distinct_group": "la_fayette", "prompt": "【拉法耶特】请选择第 1 个 +1 影响的巴黎区"},
						{"type": "pick_area_place", "faction": faction, "areas": districts.duplicate(), "n": 1, "distinct_group": "la_fayette", "prompt": "【拉法耶特】请选择第 2 个 +1 影响的巴黎区（不可重复）"},
					],
				}
			var d1 := CardEffects._pick_best_place_area(state, faction, districts)
			_place(state, d1, faction, 1)
			var rem := districts.duplicate()
			rem.erase(d1)
			var d2 := CardEffects._pick_best_place_area(state, faction, rem)
			_place(state, d2, faction, 1)
			return {"ok": true, "log": "立宪派发动【拉法耶特】：%s、%s 各 +1" % [CardEffects._aname(state, d1), CardEffects._aname(state, d2)], "decisions": []}

		"bailly":
			Factions.add_modifier(state, "abil_bailly", "virtual_seats", 3, faction, "", "turn")
			return {"ok": true, "log": "立宪派发动【巴伊】网球场誓言：本回合虚拟议会票 +3", "decisions": []}

		"sieyes":
			return {
				"ok": true,
				"log": "立宪派发动【西哀士】第三等级是什么？：抽 2 张牌，弃 1 张",
				"decisions": [
					{"type": "draw", "faction": faction, "n": 2},
					{"type": "discard", "faction": faction, "n": 1},
				],
			}

		"brissot":
			Factions.add_modifier(state, "abil_brissot", "war_threshold", 2, "", "", "turn")
			Factions.add_modifier(state, "abil_brissot_pop", "brissot_war_pop", 1, faction, "", "turn")
			return {"ok": true, "log": "吉伦特发动【布里索】战争鼓动：本回合开战阈值 +2（若开战额外 +1 民心）", "decisions": []}

		"madame_roland":
			return {"ok": true, "log": "吉伦特发动【罗兰夫人】沙龙女主人：抽 2 张牌", "decisions": [{"type": "draw", "faction": faction, "n": 2}]}

		"condorcet":
			Factions.add_modifier(state, "abil_condorcet_tie", "condorcet_tie_win", 1, faction, "", "turn")
			Factions.add_modifier(state, "abil_condorcet_deb", "debate", 1, faction, "", "turn")
			return {"ok": true, "log": "吉伦特发动【孔多塞】理性之光：本回合辩论 +1 且平局直接判吉伦特胜", "decisions": []}

		"robespierre":
			state.add_terror(1)
			if interactive:
				return {
					"ok": true,
					"log": "雅各宾发动【罗伯斯庇尔·恐怖主宰】：恐怖轨升至 %d/5（请选择清洗 2 点影响的对手）" % state.terror,
					"decisions": [{
						"type": "pick_opponent_purge",
						"faction": faction,
						"factions": others,
						"n": 2,
						"prompt": "【恐怖主宰】请选择要移除 2 点影响的对手",
					}],
				}
			var victim2 := CardEffects._richest_opponent(state, faction, false)
			var n2 := CardEffects._remove_spread(state, victim2, 2)
			return {"ok": true, "log": "雅各宾发动【罗伯斯庇尔·恐怖主宰】：移除 %s %d 点影响（恐怖轨 %d/5）" % [state.FACTION_NAMES.get(victim2, victim2), n2, state.terror], "decisions": []}

		"danton":
			Factions.add_modifier(state, "abil_danton_reroll", "debate_reroll", 1, faction, "", "turn")
			Factions.add_modifier(state, "abil_danton_deb", "debate", 2, faction, "", "turn")
			return {"ok": true, "log": "雅各宾发动【丹东】大胆，再大胆！：本回合辩论 +2 且享一次重掷", "decisions": []}

		"marat":
			if interactive:
				return {
					"ok": true,
					"log": "雅各宾发动【马拉】人民之友（请选择 +2 影响的巴黎区）",
					"decisions": [{
						"type": "pick_area_place",
						"faction": faction,
						"areas": districts,
						"n": 2,
						"prompt": "【人民之友】请选择放置 +2 雅各宾影响的巴黎区",
					}],
				}
			var d3 := CardEffects._pick_best_place_area(state, faction, districts)
			_place(state, d3, faction, 2)
			return {"ok": true, "log": "雅各宾发动【马拉】人民之友：%s +2" % CardEffects._aname(state, d3), "decisions": []}

		"hebert":
			Factions.add_modifier(state, "abil_hebert", "debate", 2, faction, "", "turn")
			Factions.add_modifier(state, "abil_hebert_win", "hebert_debate_win_paris", 1, faction, "", "turn")
			return {"ok": true, "log": "埃贝尔发动【埃贝尔】杜歇老爹的嗓门：本回合辩论 +2（获胜额外在巴黎 +1）", "decisions": []}

		"chaumette":
			Factions.add_modifier(state, "abil_chaumette", "paris_majority_bonus", 1, faction, "")
			return {"ok": true, "log": "埃贝尔发动【肖梅特】公社检察官：本局巴黎多数奖永久 +1", "decisions": []}

		"ronsin":
			var valid_d: Array = []
			for d in districts:
				if state.paris_shield != d:
					valid_d.append(d)
			if valid_d.is_empty():
				valid_d = districts
			if interactive:
				return {
					"ok": true,
					"log": "埃贝尔发动【隆桑】无套裤汉指挥官（请选择巴黎区移除对手 1 并 +1 己方）",
					"decisions": [{
						"type": "pick_area_convert",
						"faction": faction,
						"areas": valid_d,
						"place_n": 1,
						"empty_bonus": 1,
						"pop_on_control": false,
						"prompt": "【无套裤汉指挥官】请选择行动的巴黎区",
					}],
				}
			var d4 := CardEffects._pick_best_place_area(state, faction, valid_d)
			CardEffects._hit_strongest_opponent(state, d4, faction)
			_place(state, d4, faction, 1)
			return {"ok": true, "log": "埃贝尔发动【隆桑】无套裤汉指挥官：%s 移除对手 1 并 +1 己方" % CardEffects._aname(state, d4), "decisions": []}

	return {"ok": false, "log": "未知算子: " + name, "decisions": []}
