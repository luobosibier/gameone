extends RefCounted
## 阶段 3：派系、人物算子与修饰符注册表（规则引擎 II）。
## 被动/主动能力的效果文本在此登记；实际"发动主动能力/触发事件"在对应阶段接入。
## 算子能力为每局一次：flipped=true 表示已使用；removed=true 表示被移除（被动同时失效）。

# 人物元数据（name/eloquence/ability）。ability 为文本登记，效果函数在后续阶段接入。
const TOKEN_INFO := {
	"royalist": {
		"louis16": {"name": "路易十六", "eloquence": 2, "ability": "御断：本回合获王室法令否决权、干涉 +1、指定对手弃 1 牌；随后路易十六退场且王党本命进化"},
		"marie_antoinette": {"name": "玛丽·安托瓦内特", "eloquence": 3, "ability": "凡尔赛的回声：干涉轨 +2"},
		"mirabeau": {"name": "米拉波", "eloquence": 4, "ability": "雄狮之辩：本回合王党辩论 +3"},
	},
	"constitutionalist": {
		"la_fayette": {"name": "拉法耶特", "eloquence": 4, "ability": "国民自卫军司令：选定两处不同巴黎区各 +1"},
		"bailly": {"name": "巴伊", "eloquence": 3, "ability": "网球场誓言：本回合虚拟议会票 +3"},
		"sieyes": {"name": "西哀士", "eloquence": 3, "ability": "第三等级是什么？：抽 2 张牌，再自动弃掉手牌首张"},
	},
	"girondin": {
		"brissot": {"name": "布里索", "eloquence": 3, "ability": "战争鼓动：本回合开战阈值 +2；若本回合开战，吉伦特 +1 民心"},
		"madame_roland": {"name": "罗兰夫人", "eloquence": 4, "ability": "沙龙女主人：抽 2 张牌"},
		"condorcet": {"name": "孔多塞", "eloquence": 3, "ability": "理性之光：本回合辩论 +1 且平局判吉伦特胜（挑战者优先）"},
	},
	"jacobin": {
		"robespierre": {"name": "罗伯斯庇尔", "eloquence": 5, "ability": "被动：开战判定 -2；主动：恐怖轨 +1，指定对手全局失去 2 点影响（自动优先移除其边缘/非核心区，非按地图筛选）"},
		"danton": {"name": "丹东", "eloquence": 5, "ability": "大胆，再大胆！：本回合辩论 +2，落后时可免费重掷一次"},
		"marat": {"name": "马拉", "eloquence": 3, "ability": "人民之友：选定巴黎任一区 +2"},
	},
	"hebertist": {
		"hebert": {"name": "埃贝尔", "eloquence": 4, "ability": "杜歇老爹的嗓门：本回合辩论 +2；获胜时系统自动在最优巴黎区额外 +1"},
		"chaumette": {"name": "肖梅特", "eloquence": 3, "ability": "公社检察官：本局埃贝尔巴黎多数奖永久 +1 VP"},
		"ronsin": {"name": "隆桑", "eloquence": 3, "ability": "无套裤汉指挥官：选定无护盾巴黎区移除对手 1 并 +1 己方"},
	},
}

static func token_ids(state, faction: String) -> Array:
	return state.FACTION_PERSONS.get(faction, []).duplicate()

static func token_info(faction: String, id: String) -> Dictionary:
	var by_faction: Dictionary = TOKEN_INFO.get(faction, {})
	return by_faction.get(id, {})

static func token_eloquence(faction: String, id: String) -> int:
	var info := token_info(faction, id)
	return int(info.get("eloquence", 0))

static func person_state(state, faction: String, id: String) -> Dictionary:
	var by_faction: Dictionary = state.person_states.get(faction, {})
	return by_faction.get(id, {})

static func token_in_play(state, faction: String, id: String) -> bool:
	var ps := person_state(state, faction, id)
	if ps.is_empty():
		return false
	return not bool(ps.get("removed", false))

static func token_flipped(state, faction: String, id: String) -> bool:
	var ps := person_state(state, faction, id)
	return bool(ps.get("flipped", false))

static func set_person_flipped(state, faction: String, id: String, flipped: bool) -> void:
	if not state.person_states.has(faction):
		state.person_states[faction] = {}
	var by_faction: Dictionary = state.person_states[faction]
	if not by_faction.has(id):
		by_faction[id] = {"flipped": false, "removed": false}
	by_faction[id]["flipped"] = flipped

static func remove_person(state, faction: String, id: String) -> void:
	if not state.person_states.has(faction):
		state.person_states[faction] = {}
	var by_faction: Dictionary = state.person_states[faction]
	if not by_faction.has(id):
		by_faction[id] = {"flipped": false, "removed": false}
	by_faction[id]["removed"] = true

static func token_debated(state, faction: String, id: String) -> bool:
	var ps := person_state(state, faction, id)
	return bool(ps.get("debated", false))

static func set_token_debated(state, faction: String, id: String, debated: bool) -> void:
	if not state.person_states.has(faction):
		state.person_states[faction] = {}
	var by_faction: Dictionary = state.person_states[faction]
	if not by_faction.has(id):
		by_faction[id] = {"flipped": false, "removed": false, "debated": false}
	by_faction[id]["debated"] = debated

static func reset_debated(state) -> void:
	for f in state.FACTION_IDS:
		var by_faction: Dictionary = state.person_states.get(f, {})
		for pid in by_faction.keys():
			by_faction[pid]["debated"] = false

static func total_eloquence(state, faction: String) -> int:
	var total := 0
	for pid in state.FACTION_PERSONS.get(faction, []):
		if token_in_play(state, faction, pid):
			total += token_eloquence(faction, pid)
	return total

static func robespierre_in_play(state) -> bool:
	return token_in_play(state, "jacobin", "robespierre")

# ---- 修饰符注册表 ----
# 条目：{source, kind, value, faction(可空=全体), area(可空)}
static func add_modifier(state, source_id: String, kind: String, value: int, faction: String = "", area: String = "", duration: String = "") -> void:
	state.modifiers.append({"source": source_id, "kind": kind, "value": value, "faction": faction, "area": area, "duration": duration})

static func remove_modifier_source(state, source_id: String) -> void:
	var keep := []
	for m in state.modifiers:
		if str(m.get("source", "")) != source_id:
			keep.append(m)
	state.modifiers = keep

static func query_modifiers(state, kind: String, faction: String = "", area: String = "") -> int:
	var total := 0
	for m in state.modifiers:
		if str(m.get("kind", "")) != kind:
			continue
		var mf := str(m.get("faction", ""))
		var ma := str(m.get("area", ""))
		if faction != "" and mf != "" and mf != faction and mf != "all":
			continue
		if area != "" and ma != "" and ma != area:
			continue
		total += int(m.get("value", 0))
	return total

# ---- 内置修正 ----
static func popularity_cap(state, faction: String) -> int:
	var cap := 5
	cap += query_modifiers(state, "popularity_cap", faction)
	return cap

static func debate_mod(state, faction: String, round: int) -> int:
	var mod := 0
	if faction == "jacobin":
		mod += 1  # 被动【俱乐部网络】
	if faction == "royalist" and round >= 4:
		mod -= 1  # 历史的车轮
	mod += query_modifiers(state, "debate", faction)
	return mod

static func war_determination_mod(state) -> int:
	# 罗伯斯庇尔在场：战争判定 -2（雅各宾被动）
	var mod := 0
	if robespierre_in_play(state):
		mod -= 2
	# 吉伦特当权：+2（在 war 模块结合 state.ruling 计算，此处仅罗伯斯庇尔部分）
	return mod
