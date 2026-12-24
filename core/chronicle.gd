extends RefCounted
## 只记录公开结算，不读取手牌内容、密谋牌或随机数。界面按队列逐一展示。
const Cards := preload("res://core/cards/card_data.gd")
const Factions := preload("res://core/factions.gd")
const Scholars := preload("res://core/academy/scholar_data.gd")
const War := preload("res://core/war/war.gd")

var enabled := false
var queue: Array[Dictionary] = []
var _entry := {}
var _before := {}

func reset() -> void:
	queue.clear()
	cancel()

func cancel() -> void:
	_entry = {}
	_before = {}

func begin(state, id: String, actor: String, kind: String, card_already_played := false) -> void:
	if not enabled or id == "":
		return
	_before = _public_values(state)
	_entry = {"id": id, "actor": actor, "kind": kind, "round": state.round, "title": "", "effect": ""}
	var card: Dictionary = Cards.all_cards().get(id, {})
	if not card.is_empty():
		_entry.title = str(card.name).replace("【本命】", "").replace("【本命·进化】", "").trim_prefix("★")
		_entry.owner = card.faction
		if not card_already_played and card.era in ["early", "mid", "late"]:
			# 打出的那一张不计作额外弃牌。
			_before.hands[actor] -= 1
	elif kind == "人物行动":
		_entry.title = Factions.token_info(actor, id).get("name", "")

func describe(outcome: String) -> void:
	if not _entry.is_empty():
		_entry.summary = outcome

func research(state, sid: String, result: Dictionary) -> void:
	if not enabled:
		return
	if not result.get("completed", false):
		cancel()
		return
	_entry.title = Scholars.name_of(sid)
	var extra := maxi(0, int(_before.progress.get(sid,0)) + int(result.get("gain",0)) - Scholars.track_length(sid))
	if extra > 0:
		describe("研究溢出 %d 格，已计入民心结算" % extra)
	finish(state)

func finish(state, outcome := "") -> void:
	if _entry.is_empty():
		return
	var after := _public_values(state)
	var lines: Array[String] = []
	if outcome == "":
		outcome = _entry.get("summary", "")
	if outcome != "":
		lines.append(outcome)
	var permanent := int(after.tracks["永久国力修正"]) - int(_before.tracks["永久国力修正"])
	var total := int(after.tracks["当前国力"]) - int(_before.tracks["当前国力"])
	if permanent != 0:
		var caption := "法国国力永久 %+d" % permanent
		if total != permanent:
			caption += "（计入控制权等变化后，当前国力净变化 %+d）" % total
		lines.append(caption)
	elif total != 0:
		lines.append("当前国力 %+d" % total)
	for key in after.tracks:
		if key in ["当前国力", "永久国力修正"]:
			continue
		var delta := int(after.tracks[key]) - int(_before.tracks[key])
		if delta != 0:
			lines.append("%s %+d" % [key, delta])
	for f in state.FACTION_IDS:
		var changes: Array[String] = []
		for k in after.factions[f]:
			var d := int(after.factions[f][k]) - int(_before.factions[f][k])
			if d != 0:
				changes.append("%s %+d" % [k, d])
		var hand_change := int(after.hands[f]) - int(_before.hands[f])
		if hand_change != 0:
			changes.append("手牌 %+d" % hand_change)
		if not _before.home[f] and after.home[f]:
			changes.append("本命进化")
		if changes.size() > 0:
			lines.append("%s　%s" % [state.FACTION_NAMES[f], "、".join(changes)])
	for flag in after.flags:
		if not _before.flags.has(flag):
			lines.append(flag)
	for flag in _before.flags:
		if not after.flags.has(flag) and flag.begins_with("持续法令"):
			lines.append("失效 · " + flag.trim_prefix("持续法令 · "))
	for sid in state.scholar_research:
		var gain := int(state.scholar_research[sid]) - int(_before.progress.get(sid, 0))
		if gain > 0 and _entry.kind != "研究完成":
			lines.append("%s研究 +%d" % [Scholars.name_of(sid), gain])
		if sid in _before.exile and not sid in state.scholar_exile:
			lines.append(Scholars.name_of(sid) + " 结束流亡")
	if _before.ruling != state.ruling:
		lines.append("当权派变为" + str(state.FACTION_NAMES.get(state.ruling, "无")))
	if _before.war != after.war:
		lines.append("对外战争爆发" if after.war else "对外战争结束")
	if state.paris_shield != "" and _before.shield != state.paris_shield:
		lines.append("本回合护盾 · " + str(state.DISTRICTS[state.paris_shield].name))
	if state.federalist_autonomy and not _before.autonomy:
		lines.append("本回合开启联邦自治")
	# 同一来源的效果可重复施加，按出现次数比较。
	var old: Array = _before.mods.duplicate()
	for m in after.mods:
		if m in old:
			old.erase(m)
		else:
			lines.append(m)
	if lines.is_empty():
		lines.append("本次没有额外数值变化，可能已达上限或未满足条件。")
	_entry.effect = "\n".join(lines)
	queue.append(_entry)
	cancel()

const MODS := {
	"virtual_seats":"虚拟议会票", "debate":"辩论", "war_threshold":"开战阈值",
	"war_battle":"本波法军", "first_ap_bonus":"首张行动点牌 AP", "plot_ap_bonus":"密谋 AP",
	"frontier_cost_mod":"北部及东部铺设费用", "paris_cost_mod":"巴黎铺设费用",
	"hand_limit_mod":"补牌上限", "paris_majority_bonus":"巴黎多数计分", "royalist_restoration":"复辟检定",
	"decree_veto":"获得王室否决权", "brissot_war_pop":"开战时民心",
	"condorcet_tie_win":"辩论平局优先", "debate_reroll":"辩论落后免费重掷",
	"hebert_debate_win_paris":"辩论胜利后巴黎影响", "national_strength_in_war":"战争期间国力",
	"decree_discard_after_parliament":"法令通过时手牌最多的非当权派弃一张牌",
	"decree_pop_ruling":"回合末当权派民心", "support_cap":"出牌支援法国时战力",
	"war_battle_if_leader":"担任国防领袖时法军战力", "free_support":"未资敌时免费支援",
	"popularity_cap":"民心上限", "nonwar_reroll":"每回合共享一次研究、暴动或转化重掷，辩论落后另可重掷"
}
const SWITCHES := ["decree_veto", "condorcet_tie_win", "debate_reroll", "decree_discard_after_parliament", "nonwar_reroll"]

func _public_values(state) -> Dictionary:
	var values := {
		"tracks":{"干涉":state.interference, "恐怖":state.terror, "敌军推进":state.enemy_advance,
			"当前国力":War.national_strength(state), "永久国力修正":state.national_strength_mod},
		"home":state.home_evolved.duplicate(), "progress":state.scholar_research.duplicate(),
		"ruling":state.ruling, "war":state.war.get("at_war", false), "exile":state.scholar_exile.duplicate(),
		"shield":state.paris_shield, "autonomy":state.federalist_autonomy, "hands":{}, "factions":{},
		"flags":[], "mods":[]
	}
	for f in state.FACTION_IDS:
		var stats := {"VP":state.get_vp(f), "民心":state.get_popularity(f)}
		for areas in [state.REGIONS, state.DISTRICTS]:
			for a in areas:
				stats[areas[a].name] = state.influence_in(a, f)
		values.factions[f] = stats
		values.hands[f] = state.hands.get(f, []).size()
		for pid in state.FACTION_PERSONS[f]:
			var who: String = Factions.token_info(f, pid).name
			if not Factions.token_in_play(state, f, pid):
				values.flags.append(who + " 退场")
			elif Factions.token_flipped(state, f, pid):
				values.flags.append(who + " 能力已用")
	for cid in state.active_decrees:
		values.flags.append("持续法令 · " + str(Cards.all_cards()[cid].name))
	for m in state.modifiers:
		if not MODS.has(m.kind):
			continue
		var who: String = state.FACTION_NAMES.get(m.faction, "")
		if who != "":
			who += "　"
		var duration: String = {"turn":"本回合", "next_round":"至下回合末"}.get(m.duration, "")
		var delta := 2 if m.kind == "support_cap" else int(m.value)
		if str(m.get("source", "")).begins_with("scholar_"):
			duration = "长期 · "
		var amount := "" if m.kind in SWITCHES else " %+d" % delta
		values.mods.append(who + duration + str(MODS[m.kind]) + amount)
	return values
