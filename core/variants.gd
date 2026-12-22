extends RefCounted
## 阶段 11/13：人数变体设置。
## 固定人数变体和自由分配都通过 state.player_assignments 查询控制方。

## 2 人局：A 控雅各宾+立宪，B 控吉伦特+王党；埃贝尔由巴黎多数持有者代打。
static func _assignments_2p() -> Dictionary:
	return {
		"0": ["jacobin", "constitutionalist"],
		"1": ["girondin", "royalist"],
	}

## 3 人局：A 雅各宾；B 吉伦特+立宪；C 王党+埃贝尔。
static func _assignments_3p() -> Dictionary:
	return {
		"0": ["jacobin"],
		"1": ["girondin", "constitutionalist"],
		"2": ["royalist", "hebertist"],
	}

## 4 人局：一名玩家兼控王党+埃贝尔，其余各控一派。
static func _assignments_4p() -> Dictionary:
	return {
		"0": ["royalist", "hebertist"],
		"1": ["constitutionalist"],
		"2": ["girondin"],
		"3": ["jacobin"],
	}

## 5 人局（标准）：一派一人。
static func _assignments_5p() -> Dictionary:
	return {
		"0": ["royalist"],
		"1": ["constitutionalist"],
		"2": ["girondin"],
		"3": ["jacobin"],
		"4": ["hebertist"],
	}

static func assignments(player_count: int) -> Dictionary:
	match player_count:
		2: return _assignments_2p().duplicate(true)
		3: return _assignments_3p().duplicate(true)
		4: return _assignments_4p().duplicate(true)
		_: return _assignments_5p().duplicate(true)

## 2 人局埃贝尔的代打规则（其余人数返回空串 = 无人代打）
static func proxy_kind(player_count: int) -> String:
	if player_count == 2:
		return "paris_majority"
	return ""

static func _apply(state, player_count: int) -> void:
	state.player_assignments = assignments(player_count)
	state.hebertist_proxy = proxy_kind(player_count)

static func setup_standard(state) -> void:
	_apply(state, 5)

static func setup_4p(state) -> void:
	_apply(state, 4)

static func setup_3p(state) -> void:
	_apply(state, 3)

static func setup_2p(state) -> void:
	_apply(state, 2)

static func setup(state, player_count: int) -> void:
	_apply(state, player_count)

## 自由分配中每个 AI 独占一个座位，真人编号 0..4 可重复使用。
static func setup_custom(state, slots: Dictionary) -> Array:
	state.player_assignments = {}
	state.hebertist_proxy = ""
	var bots := []
	for faction in state.FACTION_IDS:
		var pid: String = slots[faction]
		if pid == "ai":
			pid = str(state.FACTION_IDS.size() + bots.size())
			bots.append(faction)
		if not state.player_assignments.has(pid):
			state.player_assignments[pid] = []
		state.player_assignments[pid].append(faction)
	return bots

static func factions_for_player(state, player_id: String) -> Array:
	return state.player_assignments.get(player_id, [])

static func owner_player(state, faction: String) -> String:
	for pid in state.player_assignments.keys():
		if faction in state.player_assignments[pid]:
			return pid
	return ""

## 座位 id 列表（按数字序，便于界面展示"玩家 1 / 玩家 2"）
static func player_ids(state) -> Array:
	var ids: Array = state.player_assignments.keys()
	ids.sort_custom(func(a, b): return int(a) < int(b))
	return ids

static func player_count_of(state) -> int:
	return state.player_assignments.size()

static func controlling_faction_for_hebertist(state) -> String:
	if state.hebertist_proxy == "paris_majority":
		var pm := preload("res://core/area_control.gd").paris_majority_holder(state)
		if pm != "":
			return pm
		return ""
	return "hebertist"

## 实际做决定的玩家：常规派系返回其座位；埃贝尔在 2 人局返回巴黎多数持有者的座位。
## 无人代打时返回空串（调用方应视为"无人类玩家"→ 交给 AI）。
static func effective_owner_player(state, faction: String) -> String:
	if state.hebertist_proxy != "" and faction == "hebertist":
		var ctl: String = controlling_faction_for_hebertist(state)
		if ctl == "":
			return ""
		return owner_player(state, ctl)
	return owner_player(state, faction)
