extends RefCounted
## 阶段 4 / v3.0：卡牌执行器（支持双面本命卡、★唯一事件移出、他派事件自动触发、密谋资助科研）。

const CardData := preload("res://core/cards/card_data.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const Factions := preload("res://core/factions.gd")

static func _consume_first_ap_bonus(state, faction: String) -> int:
	var bonus := Factions.query_modifiers(state, "first_ap_bonus", faction)
	if bonus > 0:
		Factions.remove_modifier_source(state, "news_market_day_" + faction)
	return bonus

static func ap_event_owner(state, faction: String, card_id: String) -> String:
	var owner := get_faction(card_id)
	return owner if owner != faction and owner in state.FACTION_IDS and not CardData.is_home(card_id) else ""

static func event_executor(state, faction: String, card_id: String) -> String:
	if card_id == "neutral_total_mobilization":
		return state.ruling if state.ruling != "" else "jacobin"
	var owner := ap_event_owner(state, faction, card_id)
	return owner if owner != "" else faction

static func play_for_ap(state, faction: String, card_id: String, rng = null, interactive := false, defer_event := false) -> Dictionary:
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	if card.is_empty():
		return {"ok": false, "log": "未知卡牌: " + card_id, "ap": 0, "decisions": []}
	var ap: int = int(card.get("ap", 0)) + _consume_first_ap_bonus(state, faction)
	if CardData.is_home(card_id):
		state.home_ready[faction] = false
		return {
			"ok": true,
			"log": "%s 将本命卡【%s】用作 %d AP" % [state.FACTION_NAMES.get(faction, faction), card.get("name", card_id), ap],
			"ap": ap,
			"decisions": [],
		}
	var owner := ap_event_owner(state, faction, card_id)
	var decisions := []
	var triggered_log := ""
	if owner == "":
		DeckManager.discard_hand_card(state, faction, card_id)
	elif defer_event:
		# 暂时离手，避免行动中再次弃置或从弃牌堆抽回。事件执行时再弃置或移出。
		state.hands[faction].erase(card_id)
		triggered_log = "（行动结束后触发 %s 事件）" % state.FACTION_NAMES[owner]
	else:
		var res := play_event(state, faction, card_id, rng, interactive, true)
		decisions = res.get("decisions", [])
		triggered_log = "（触发 %s 事件：%s）" % [state.FACTION_NAMES.get(owner, owner), str(res.get("log", ""))]
	return {
		"ok": true,
		"log": "%s 打出【%s】获 %d AP%s" % [state.FACTION_NAMES.get(faction, faction), card.get("name", card_id), ap, triggered_log],
		"ap": ap,
		"decisions": decisions,
	}

static func play_event(state, faction: String, card_id: String, rng = null, interactive := false, from_ap := false) -> Dictionary:
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	if card.is_empty():
		return {"ok": false, "log": "未知卡牌: " + card_id, "decisions": []}
	var owner := str(card.get("faction", faction))
	var executor := event_executor(state, faction, card_id)
	var event_ctx := {
		"playing_faction": faction,
		"owner_faction": owner,
		"source": "hand_ap" if from_ap else ("home" if CardData.is_home(card_id) else "hand_event"),
		"card_id": card_id,
		"executor": executor,
		"rng": rng,
		"interactive": interactive,
	}
	var res := CardEffects.new().execute(state, str(card.get("effect_id", "")), card.get("effect_params", {}), event_ctx)
	var suffix := ""
	if CardData.is_home(card_id):
		state.home_ready[faction] = false
	elif CardData.is_once(card_id):
		DeckManager.remove_once_card(state, faction, card_id)
		suffix = "［★移出本局］"
	else:
		DeckManager.discard_hand_card(state, faction, card_id)
	return {
		"ok": true,
		"log": "%s%s" % [str(res.get("log", card.get("name", card_id))), suffix],
		"decisions": res.get("decisions", []),
	}

static func play_plot(state, faction: String, card_id: String, with_research := false) -> Dictionary:
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	if card.is_empty() or CardData.is_home(card_id):
		return {"ok": false, "log": "本命卡不可用于密谋", "ap": 0, "decisions": []}
	DeckManager.plot(state, faction, card_id)
	var base_ap := 1 if with_research else 2
	var ap := base_ap + Factions.query_modifiers(state, "plot_ap_bonus", faction)
	return {
		"ok": true,
		"log": "%s 密谋弃置【%s】%s（+%d AP）" % [
			state.FACTION_NAMES.get(faction, faction),
			card.get("name", card_id),
			"并秘密资助科学院" if with_research else "",
			ap,
		],
		"ap": ap,
		"decisions": [],
	}

static func resolve_neutral(state, card_id: String, playing_faction: String = "", rng = null, interactive := false) -> Dictionary:
	if playing_faction == "":
		playing_faction = state.ruling
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	if card.is_empty():
		return {"ok": false, "log": "未知时事卡: " + card_id, "decisions": []}
	var owner := str(card.get("faction", CardData.FACTION_NEUTRAL))
	var event_ctx := {"playing_faction": playing_faction, "owner_faction": owner, "source": "neutral", "card_id": card_id, "rng": rng, "interactive": interactive}
	var res := CardEffects.new().execute(state, str(card.get("effect_id", "")), card.get("effect_params", {}), event_ctx)
	DeckManager.discard_neutral(state, card_id)
	return {"ok": true, "log": str(res.get("log", card.get("name", card_id))), "decisions": res.get("decisions", [])}

static func resolve_decree(state, card_id: String) -> Dictionary:
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	if card.is_empty():
		return {"ok": false, "log": "未知法令: " + card_id, "decisions": []}
	var owner := str(card.get("faction", CardData.FACTION_NEUTRAL))
	var event_ctx := {"playing_faction": state.ruling, "owner_faction": owner, "source": "decree", "card_id": card_id, "interactive": false}
	var res := CardEffects.new().execute(state, str(card.get("effect_id", "")), card.get("effect_params", {}), event_ctx)
	state.decree_discard.append(card_id)
	return {"ok": true, "log": str(res.get("log", card.get("name", card_id))), "decisions": res.get("decisions", [])}

static func get_ap(card_id: String) -> int:
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	return int(card.get("ap", 0))

static func get_faction(card_id: String) -> String:
	var card: Dictionary = CardData.all_cards().get(card_id, {})
	return str(card.get("faction", ""))

static func is_neutral(card_id: String) -> bool:
	return get_faction(card_id) == CardData.FACTION_NEUTRAL
