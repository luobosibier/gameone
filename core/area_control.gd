extends RefCounted
## 阶段 2 / v3.0：地图与控制（控制判定、铺设费用与减免、巴黎多数、护盾与联邦自治保护）。

const Factions := preload("res://core/factions.gd")

const REGION_IDS := ["north", "east", "west", "southwest", "southeast", "center"]

static func control_of(state, area_id: String) -> String:
	var best := ""
	var best_n := 0
	var tie := false
	for f in state.FACTION_IDS:
		var n: int = state.influence_in(area_id, f)
		if n > best_n:
			best_n = n
			best = f
			tie = false
		elif n == best_n and n > 0:
			tie = true
	if tie:
		return ""
	return best

static func districts_controlled(state, faction: String) -> int:
	var n := 0
	for d in state.DISTRICTS.keys():
		if control_of(state, d) == faction:
			n += 1
	return n

static func paris_majority_holder(state) -> String:
	var counts := {}
	for f in state.FACTION_IDS:
		counts[f] = districts_controlled(state, f)
	var best := ""
	var best_n := 1
	var tie := false
	for f in state.FACTION_IDS:
		var n: int = counts[f]
		if n >= 2 and n > best_n:
			best_n = n
			best = f
			tie = false
		elif n >= 2 and n == best_n and best != "":
			tie = true
	if tie:
		return ""
	return best

static func controlled_regions(state, faction: String) -> Array:
	var out := []
	for r in state.REGIONS.keys():
		if control_of(state, r) == faction:
			out.append(r)
	return out

## v3.0 统一铺设类型自动识别：巴黎区恒为 "paris"；外省按是否有己方影响取 "reinforce" 或 "establish"
static func auto_place_kind(state, faction: String, area_id: String) -> String:
	if state.DISTRICTS.has(area_id):
		return "paris"
	if has_presence(state, faction, area_id):
		return "reinforce"
	return "establish"

# ---- 费用 ----
static func placement_cost(state, faction: String, area_id: String, kind: String = "") -> int:
	if kind == "":
		kind = auto_place_kind(state, faction, area_id)
	var base := 0
	if kind == "establish":
		base = 2
	elif kind == "reinforce":
		base = 1
	elif kind == "paris":
		base = 2
	else:
		return 999
	var cost := base
	if state.REGIONS.has(area_id):
		if faction == "royalist" and (area_id == "west" or area_id == "center"):
			cost -= 1
		if kind == "establish" and faction == "girondin":
			cost -= 1
		if faction == "jacobin" and (area_id == "north" or area_id == "east"):
			cost -= 1
		if area_id == "north" or area_id == "east":
			cost += Factions.query_modifiers(state, "frontier_cost_mod", faction)
	elif state.DISTRICTS.has(area_id):
		if faction == "hebertist":
			cost -= 1
		# 立宪派在王宫区与圣日耳曼区（资产阶级西区）有组织基础：铺设费用 -1
		elif faction == "constitutionalist" and (area_id == "paris_tuileries" or area_id == "paris_saint_germain"):
			cost -= 1
		# 雅各宾俱乐部支部：在已有己方影响的巴黎区增援费用 -1
		elif faction == "jacobin" and has_presence(state, faction, area_id):
			cost -= 1
		cost += Factions.query_modifiers(state, "paris_cost_mod", faction)
	if cost < 1:
		cost = 1
	return cost

# ---- 合法性与用量 ----
static func has_presence(state, faction: String, area_id: String) -> bool:
	return state.influence_in(area_id, faction) > 0

static func region_place_cap(_state, _area_id: String) -> int:
	return 3

static func district_place_cap(_state, _area_id: String) -> int:
	return 2

static func place_used(usage: Dictionary, area_id: String, faction: String) -> int:
	var pl: Dictionary = usage.get("place", {})
	var by_area: Dictionary = pl.get(area_id, {})
	return int(by_area.get(faction, 0))

static func remove_used(usage: Dictionary, area_id: String, faction: String) -> int:
	var rm: Dictionary = usage.get("remove", {})
	var by_area: Dictionary = rm.get(area_id, {})
	return int(by_area.get(faction, 0))

static func can_place(state, usage: Dictionary, faction: String, area_id: String, kind: String = "") -> bool:
	if kind == "":
		kind = auto_place_kind(state, faction, area_id)
	var cap := region_place_cap(state, area_id)
	if state.DISTRICTS.has(area_id):
		cap = district_place_cap(state, area_id)
	if place_used(usage, area_id, faction) >= cap:
		return false
	if kind == "establish":
		return not has_presence(state, faction, area_id)
	if kind == "reinforce":
		return has_presence(state, faction, area_id)
	if kind == "paris":
		return state.DISTRICTS.has(area_id)
	return false

static func record_place(usage: Dictionary, area_id: String, faction: String) -> void:
	if not usage.has("place"):
		usage["place"] = {}
	var pl: Dictionary = usage["place"]
	if not pl.has(area_id):
		pl[area_id] = {}
	var by_area: Dictionary = pl[area_id]
	by_area[faction] = int(by_area.get(faction, 0)) + 1

static func can_remove(state, usage: Dictionary, faction: String, area_id: String) -> bool:
	if not has_presence(state, faction, area_id):
		return false
	if remove_used(usage, area_id, faction) >= 2:
		return false
	# 立宪秩序护盾保护该巴黎区
	if state.paris_shield == area_id and faction != "constitutionalist":
		return false
	for f in state.FACTION_IDS:
		if f == faction:
			continue
		if state.federalist_autonomy and f == "girondin" and state.REGIONS.has(area_id) and control_of(state, area_id) == "girondin":
			continue
		if state.influence_in(area_id, f) > 0:
			return true
	return false

static func record_remove(usage: Dictionary, area_id: String, faction: String) -> void:
	if not usage.has("remove"):
		usage["remove"] = {}
	var rm: Dictionary = usage["remove"]
	if not rm.has(area_id):
		rm[area_id] = {}
	var by_area: Dictionary = rm[area_id]
	by_area[faction] = int(by_area.get(faction, 0)) + 1

static func new_usage() -> Dictionary:
	return {"place": {}, "remove": {}, "plot": {}, "faction_skill": {}, "laplace_reroll": {}}
