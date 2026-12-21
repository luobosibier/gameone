extends RefCounted
## 阶段 5 / v3.0：极简行动菜单（地图 3 动作 + 科学院 2 动作）。
##   1. 铺设影响（每地唯一选项，自动按是否有己方影响与派系被动算 1–2 AP）
##   2. 宣传攻势（1 AP 掷骰净转化 / 2 AP 强力瓦解稳拆 1 点）
##   3. 煽动暴动（3 AP 掀翻对手控制区）
##   4. 资助研究（1 AP，支持同时展示该派至多 2 名在场学者）
##   5. 延揽学者（2 AP，可指定从科学院展示区延揽哪位科学家）

const AreaControl := preload("res://core/area_control.gd")
const ActionExecutor := preload("res://core/actions/action_executor.gd")
const Academy := preload("res://core/academy/academy.gd")

static func options(state, faction: String, usage: Dictionary) -> Array:
	var out := []
	var all_areas := []
	for r in state.REGIONS.keys():
		all_areas.append(r)
	for d in state.DISTRICTS.keys():
		all_areas.append(d)

	# ① 铺设影响（每区域最多 1 条，消除原版巴黎区重复条目）
	for area_id in all_areas:
		var kind := AreaControl.auto_place_kind(state, faction, area_id)
		if AreaControl.can_place(state, usage, faction, area_id, kind):
			var cost := AreaControl.placement_cost(state, faction, area_id, kind)
			out.append({
				"type": "place",
				"kind": kind,
				"area": area_id,
				"faction": faction,
				"cost": cost,
			})

	# ②-A 宣传攻势·转化（1 AP 掷骰转化）
	for area_id in all_areas:
		if ActionExecutor.can_propaganda(state, faction, area_id, usage):
			out.append({
				"type": "propaganda",
				"area": area_id,
				"faction": faction,
				"cost": 1,
			})

	# ②-B 宣传攻势·瓦解（2 AP 保底稳拆 1 点）
	for area_id in all_areas:
		if AreaControl.can_remove(state, usage, faction, area_id):
			out.append({
				"type": "remove",
				"area": area_id,
				"faction": faction,
				"cost": 2,
			})

	# ③ 煽动暴动（3 AP 掀桌）
	for area_id in all_areas:
		if ActionExecutor.can_coup(state, faction, area_id, usage):
			out.append({
				"type": "coup",
				"area": area_id,
				"faction": faction,
				"cost": 3,
			})

	# ④ 科学院：资助研究（支持双学者槽）
	for sid in Academy.scholars_of(state, faction):
		if Academy.can_research(state, faction, str(sid), usage):
			out.append({
				"type": "research",
				"scholar": str(sid),
				"faction": faction,
				"cost": 1,
			})

	# ⑤ 科学院：延揽学者（降为 2 AP，可自选展示区学者）
	if Academy.can_recruit(state, faction, usage):
		for sid in state.scholar_display:
			out.append({
				"type": "recruit",
				"scholar": str(sid),
				"faction": faction,
				"cost": Academy.RECRUIT_COST,
			})

	return out

static func options_for_ap(state, faction: String, usage: Dictionary, ap: int) -> Array:
	var all := options(state, faction, usage)
	var out := []
	for opt in all:
		if int(opt.get("cost", 0)) <= ap:
			out.append(opt)
	return out
