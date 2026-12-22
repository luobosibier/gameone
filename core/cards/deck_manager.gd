extends RefCounted
## 阶段 4 / v3.0：牌堆管理器（冷战热斗式渐进混洗 + ★唯一事件移出 + 本命卡回手 + 隔夜留 1 牌）。

const CardData := preload("res://core/cards/card_data.gd")
const Factions := preload("res://core/factions.gd")

const BASE_HAND_LIMIT := 4
const RULING_HAND_LIMIT := 5
const HARD_HAND_CAP := 6

static func era_for_round(round_n: int) -> String:
	if round_n <= 2:
		return CardData.ERA_EARLY
	if round_n <= 4:
		return CardData.ERA_MID
	return CardData.ERA_LATE

static func target_hand_size(state, faction: String) -> int:
	var base := RULING_HAND_LIMIT if state.ruling == faction else BASE_HAND_LIMIT
	base += Factions.query_modifiers(state, "hand_limit_mod", faction)
	return clampi(base, 2, HARD_HAND_CAP)

static func initialize_decks(state, rng) -> void:
	for era in [CardData.ERA_EARLY, CardData.ERA_MID, CardData.ERA_LATE]:
		var ids := CardData.ids_for_era(era)
		_shuffle_array(ids, rng)
		state.era_draw[era] = ids
		state.era_discard[era] = []
	# v3.0：开局主牌堆装入早期 21 张
	state.main_draw = (state.era_draw[CardData.ERA_EARLY] as Array).duplicate()
	state.era_draw[CardData.ERA_EARLY] = []
	state.main_discard = []
	state.removed_cards = []
	state.plot_pile = []

	var neutral_ids := CardData.neutral_ids()
	_shuffle_array(neutral_ids, rng)
	state.neutral_draw = neutral_ids
	state.neutral_discard = []

	var decree_ids := CardData.decree_ids()
	_shuffle_array(decree_ids, rng)
	state.decree_draw = decree_ids
	state.decree_discard = []

	for f in state.FACTION_IDS:
		state.home_ready[f] = true
		state.home_evolved[f] = false

## 第 3 回合注入中期牌、第 5 回合注入晚期牌，连同弃牌/密谋堆一并混洗入主牌堆
static func inject_era(state, era: String, rng) -> int:
	var incoming: Array = (state.era_draw.get(era, []) as Array).duplicate()
	state.era_draw[era] = []
	var pool: Array = state.main_draw.duplicate()
	pool.append_array(incoming)
	pool.append_array(state.main_discard.duplicate())
	state.main_discard = []
	if not state.plot_pile.is_empty():
		pool.append_array(state.plot_pile.duplicate())
		state.plot_pile = []
	_shuffle_array(pool, rng)
	state.main_draw = pool
	return incoming.size()

static func refresh_home_cards(state) -> void:
	for f in state.FACTION_IDS:
		state.home_ready[f] = true
		if state.round >= 4:
			state.home_evolved[f] = true

static func draw_one(state, faction: String, rng) -> String:
	if state.main_draw.is_empty():
		_reshuffle_main(state, rng)
	# 应急防枯竭：若早期/中期因 ★唯一事件 移出过多导致主牌堆与弃牌堆全部抽空，提前从下一时代补抽 1 张，避免第 2 回合玩家无牌可打
	if state.main_draw.is_empty():
		var next_era := CardData.ERA_MID if state.round <= 2 else (CardData.ERA_LATE if state.round <= 4 else "")
		if next_era != "":
			var reserve: Array = state.era_draw.get(next_era, [])
			if not reserve.is_empty():
				state.main_draw.append(str(reserve.pop_back()))
	if state.main_draw.is_empty():
		return ""
	var cid: String = str(state.main_draw.pop_back())
	if not state.hands.has(faction):
		state.hands[faction] = []
	state.hands[faction].append(cid)
	return cid

## 公平轮流发牌：从当权派顺时针每次发 1 张，消除固定 FACTION_IDS 顺位导致排位靠后的雅各宾/埃贝尔缺牌问题
static func draw_up_all(state, rng) -> void:
	var order: Array = []
	var start_idx: int = state.FACTION_IDS.find(state.ruling)
	if start_idx < 0:
		start_idx = 0
	for i in range(state.FACTION_IDS.size()):
		var f: String = str(state.FACTION_IDS[(start_idx + i) % state.FACTION_IDS.size()])
		order.append(f)
		if not state.hands.has(f):
			state.hands[f] = []
	var any_drawn := true
	while any_drawn:
		any_drawn = false
		for f in order:
			var hand: Array = state.hands.get(f, [])
			if hand.size() < target_hand_size(state, f):
				var cid := draw_one(state, f, rng)
				if cid != "":
					any_drawn = true

static func draw_up(state, faction: String, rng, custom_target: int = -1) -> int:
	if not state.hands.has(faction):
		state.hands[faction] = []
	var hand: Array = state.hands[faction]
	var limit := custom_target if custom_target >= 0 else target_hand_size(state, faction)
	var need := limit - hand.size()
	if need <= 0:
		return 0
	var drawn := 0
	while drawn < need:
		var cid := draw_one(state, faction, rng)
		if cid == "":
			break
		drawn += 1
	return drawn

static func _reshuffle_main(state, rng) -> void:
	var pool: Array = state.main_discard.duplicate()
	state.main_discard = []
	if not state.plot_pile.is_empty():
		pool.append_array(state.plot_pile.duplicate())
		state.plot_pile = []
	# 兼容单测直接往 era_discard 塞牌的情况
	for era in [CardData.ERA_EARLY, CardData.ERA_MID, CardData.ERA_LATE]:
		var ed: Array = state.era_discard.get(era, [])
		if not ed.is_empty():
			pool.append_array(ed.duplicate())
			state.era_discard[era] = []
	_shuffle_array(pool, rng)
	state.main_draw.append_array(pool)

static func _reshuffle_era(state, _era: String, rng) -> void:
	_reshuffle_main(state, rng)

static func _shuffle_array(arr: Array, rng) -> void:
	if arr.size() <= 1:
		return
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

static func draw_neutral(state, rng) -> String:
	if state.neutral_draw.is_empty():
		_reshuffle_neutral(state, rng)
	if state.neutral_draw.is_empty():
		return ""
	return str(state.neutral_draw.pop_back())

static func _reshuffle_neutral(state, rng) -> void:
	var pool: Array = state.neutral_discard.duplicate()
	state.neutral_discard = []
	_shuffle_array(pool, rng)
	state.neutral_draw = pool

static func discard_neutral(state, card_id: String) -> void:
	state.neutral_discard.append(card_id)

static func draw_decree(state, rng) -> String:
	if state.decree_draw.is_empty():
		_reshuffle_decree(state, rng)
	if state.decree_draw.is_empty():
		return ""
	return str(state.decree_draw.pop_back())

## 当权派抽 2 选 1 辅助：摸最多 n 张候选法令（不提前丢弃）
static func peek_decrees(state, rng, count := 2) -> Array:
	var out: Array = []
	for i in range(count):
		var cid := draw_decree(state, rng)
		if cid == "":
			break
		out.append(cid)
	return out

static func _reshuffle_decree(state, rng) -> void:
	var pool: Array = state.decree_discard.duplicate()
	state.decree_discard = []
	_shuffle_array(pool, rng)
	state.decree_draw = pool

static func discard_hand_card(state, faction: String, card_id: String, _era: String = "") -> void:
	if CardData.is_home(card_id):
		state.home_ready[faction] = false
		return
	var hand: Array = state.hands.get(faction, [])
	var idx := hand.find(card_id)
	if idx >= 0:
		hand.remove_at(idx)
	state.hands[faction] = hand
	state.main_discard.append(card_id)

## ★ 唯一历史名场面作为事件触发后移出本局
static func remove_once_card(state, faction: String, card_id: String) -> void:
	if CardData.is_home(card_id):
		state.home_ready[faction] = false
		return
	var hand: Array = state.hands.get(faction, [])
	var idx := hand.find(card_id)
	if idx >= 0:
		hand.remove_at(idx)
	state.hands[faction] = hand
	if not (card_id in state.removed_cards):
		state.removed_cards.append(card_id)

static func plot(state, faction: String, card_id: String) -> void:
	if CardData.is_home(card_id):
		return
	var hand: Array = state.hands.get(faction, [])
	var idx := hand.find(card_id)
	if idx >= 0:
		hand.remove_at(idx)
	state.hands[faction] = hand
	state.plot_pile.append(card_id)

## 回合末隔夜留牌：最多保留 1 张指定或最优手牌，其余进主弃牌堆
static func trim_overnight_hand(state, faction: String, keep_card_id: String = "") -> String:
	var hand: Array = (state.hands.get(faction, []) as Array).duplicate()
	if hand.size() <= 1:
		return str(hand[0]) if hand.size() == 1 else ""
	var chosen := keep_card_id
	if chosen == "" or not (chosen in hand):
		var best_score := -999
		for cid in hand:
			var c: Dictionary = CardData.all_cards().get(str(cid), {})
			var sc := int(c.get("ap", 0)) * 2
			if str(c.get("faction", "")) == faction:
				sc += 5
			if sc > best_score:
				best_score = sc
				chosen = str(cid)
	var kept_once := false
	var remain: Array = []
	for cid in hand:
		if str(cid) == chosen and not kept_once:
			remain.append(str(cid))
			kept_once = true
		else:
			state.main_discard.append(str(cid))
	state.hands[faction] = remain
	return chosen

static func total_active_cards(state) -> int:
	return state.main_draw.size() + state.main_discard.size() + state.plot_pile.size()
