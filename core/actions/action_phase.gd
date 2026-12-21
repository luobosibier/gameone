extends RefCounted
## 阶段 5 / v3.0：行动阶段（C）headless 自动状态机（供单元测试与 TurnEngine 使用；交互对局走 core/session.gd）。

const CardData := preload("res://core/cards/card_data.gd")
const CardExecutor := preload("res://core/cards/card_executor.gd")
const ActionExecutor := preload("res://core/actions/action_executor.gd")
const ActionMenu := preload("res://core/actions/action_menu.gd")

enum CardUse { AP, EVENT, PLOT }
const PLAY_CAP := 8

static func run_phase(state, rng, auto_select := true) -> Dictionary:
	var usage := ActionExecutor.new_action_usage()
	var order := _turn_order(state)
	var passed := {}
	var plays := {}
	var logs := []

	while true:
		var any_acted := false
		for faction in order:
			if passed.get(faction, false):
				continue
			if int(plays.get(faction, 0)) >= PLAY_CAP:
				passed[faction] = true
				continue
			var has_home := bool(state.home_ready.get(faction, false))
			var hand: Array = state.hands.get(faction, [])
			if not has_home and hand.is_empty():
				passed[faction] = true
				continue
			any_acted = true
			plays[faction] = int(plays.get(faction, 0)) + 1
			var card_id := ""
			var use := CardUse.AP
			if has_home and auto_select:
				card_id = CardData.home_card_id(faction, bool(state.home_evolved.get(faction, false)))
				use = CardUse.EVENT
			elif not hand.is_empty():
				card_id = str(hand[0])
				if auto_select:
					var faction_card := _find_faction_event(hand, faction)
					if faction_card != "":
						card_id = faction_card
						use = CardUse.EVENT
					elif int(usage.get("plot", {}).get(faction, 0)) < 1 and CardExecutor.get_faction(card_id) != faction and CardExecutor.get_faction(card_id) != "neutral":
						use = CardUse.PLOT
						usage["plot"][faction] = 1
					else:
						use = CardUse.AP
			elif has_home:
				card_id = CardData.home_card_id(faction, bool(state.home_evolved.get(faction, false)))
				use = CardUse.AP
			var turn_res := _play_card_and_act(state, faction, card_id, use, usage, rng)
			logs.append(turn_res)
			if not bool(state.home_ready.get(faction, false)) and (state.hands.get(faction, []) as Array).is_empty():
				passed[faction] = true
		if not any_acted:
			break
	return {"ok": true, "logs": logs, "usage": usage}

static func _play_card_and_act(state, faction: String, card_id: String, use: int, usage: Dictionary, rng) -> Dictionary:
	var log := {"faction": faction, "card": card_id, "use": use, "actions": []}
	var ap := 0
	match use:
		CardUse.AP:
			var res := CardExecutor.play_for_ap(state, faction, card_id, rng, false)
			ap = int(res.get("ap", 0))
			log["card_log"] = res.log
		CardUse.EVENT:
			var res := CardExecutor.play_event(state, faction, card_id, rng, false)
			log["card_log"] = res.log
			return log
		CardUse.PLOT:
			var res := CardExecutor.play_plot(state, faction, card_id)
			ap = int(res.get("ap", 2))
			log["card_log"] = res.log

	while ap > 0:
		var opts := ActionMenu.options_for_ap(state, faction, usage, ap)
		if opts.is_empty():
			break
		var opt: Dictionary = opts[0]
		var act_res: Dictionary
		match str(opt.get("type", "")):
			"place":
				act_res = ActionExecutor.place_influence(state, faction, str(opt.get("area", "")), str(opt.get("kind", "")), usage)
			"remove":
				act_res = ActionExecutor.remove_opponent_influence(state, faction, str(opt.get("area", "")), usage)
			"coup":
				act_res = ActionExecutor.coup(state, faction, str(opt.get("area", "")), usage, rng)
			"propaganda":
				act_res = ActionExecutor.propaganda(state, faction, str(opt.get("area", "")), usage, rng)
			"research":
				act_res = ActionExecutor.research(state, faction, str(opt.get("scholar", "")), usage, rng)
			"recruit":
				act_res = ActionExecutor.recruit(state, faction, usage, str(opt.get("scholar", "")))
		log["actions"].append({"opt": opt, "res": act_res})
		var spent := maxi(1, int(act_res.get("cost", opt.get("cost", 1))))
		ap -= spent
	return log

static func _turn_order(state) -> Array:
	var start: String = state.ruling
	var idx: int = state.FACTION_IDS.find(start)
	if idx < 0:
		idx = 0
	var out := []
	for i in state.FACTION_IDS.size():
		out.append(state.FACTION_IDS[(idx + i) % state.FACTION_IDS.size()])
	return out

static func _find_faction_event(hand: Array, faction: String) -> String:
	for cid in hand:
		if CardExecutor.get_faction(str(cid)) == faction:
			return str(cid)
	return ""
