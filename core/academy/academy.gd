extends RefCounted
## 阶段 11 / v3.0：科学院系统（双学者槽、延揽降为 2 AP、掷 1 真正触发遇难表、全 8 学者成果实装）。

const ScholarData := preload("res://core/academy/scholar_data.gd")
const Factions := preload("res://core/factions.gd")

const RECRUIT_COST := 2

static func setup(state, rng) -> void:
	var ids: Array = ScholarData.scholar_ids().duplicate()
	_shuffle(ids, rng)
	state.scholar_exile = []
	state.scholar_research = {}
	state.scholar_completed = {}
	state.scholar_removed = {}
	state.scholar_owner = {}
	state.scholars_assigned = {}
	state.scholars_list = {}
	for f in state.FACTION_IDS:
		var sid: String = str(ids.pop_back())
		state.scholars_assigned[f] = sid
		state.scholars_list[f] = [sid]
		state.scholar_research[sid] = 0
		state.scholar_owner[sid] = f
		state.scholar_completed[sid] = false
		state.scholar_removed[sid] = false
	state.scholar_display = ids

static func _shuffle(arr: Array, rng) -> void:
	if arr.size() <= 1:
		return
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

static func _is_terror(state) -> bool:
	if state.has_method("is_high_terror"):
		return state.is_high_terror()
	return state.round >= 5 or state.terror_active

## 返回该派拥有的全部未处决学者列表（上限 2），兼容旧 scholars_assigned
static func scholars_of(state, faction: String) -> Array:
	var out: Array = []
	var lst: Array = state.scholars_list.get(faction, [])
	for sid in lst:
		var s := str(sid)
		if s != "" and not (s in out) and state.scholar_owner.get(s, "") == faction and not bool(state.scholar_removed.get(s, false)):
			out.append(s)
	var legacy := str(state.scholars_assigned.get(faction, ""))
	if legacy != "" and not (legacy in out) and state.scholar_owner.get(legacy, "") == faction and not bool(state.scholar_removed.get(legacy, false)):
		out.append(legacy)
	return out

static func _sync_primary_assigned(state, faction: String) -> void:
	var lst := scholars_of(state, faction)
	state.scholars_list[faction] = lst
	var chosen := ""
	for sid in lst:
		if is_available(state, str(sid)):
			chosen = str(sid)
			break
	if chosen == "" and not lst.is_empty():
		chosen = str(lst[0])
	state.scholars_assigned[faction] = chosen

static func assigned_scholar(state, faction: String) -> String:
	_sync_primary_assigned(state, faction)
	return str(state.scholars_assigned.get(faction, ""))

static func active_scholars_of(state, faction: String) -> Array:
	var out: Array = []
	for sid in scholars_of(state, faction):
		if is_available(state, str(sid)):
			out.append(str(sid))
	return out

static func is_available(state, scholar_id: String) -> bool:
	if scholar_id == "":
		return false
	if bool(state.scholar_completed.get(scholar_id, false)):
		return false
	if bool(state.scholar_removed.get(scholar_id, false)):
		return false
	if scholar_id in state.scholar_exile:
		return false
	return true

static func can_research(state, faction: String, scholar_id: String, usage: Dictionary, ignore_turn_cap := false) -> bool:
	if not is_available(state, scholar_id):
		return false
	if state.scholar_owner.get(scholar_id, "") != faction:
		return false
	if not ignore_turn_cap:
		var used: int = int(usage.get("research", {}).get(scholar_id, 0))
		if used >= 2:
			return false
	return true

static func research(state, faction: String, scholar_id: String, usage: Dictionary, rng, burn_popularity := false, free_from_plot := false) -> Dictionary:
	if not can_research(state, faction, scholar_id, usage, free_from_plot):
		return {"ok": false, "log": "无法研究 " + ScholarData.name_of(scholar_id)}
	var track: int = ScholarData.track_length(scholar_id)
	var current: int = int(state.scholar_research.get(scholar_id, 0))
	var raw_roll: int = rng.roll_d6()
	var roll := raw_roll - (1 if _is_terror(state) else 0)
	var reroll_note := ""

	# 拉普拉斯成果：每回合一次免费重掷失败检定（与民心重掷不叠加，遵守 R5）
	if roll <= 2 and Factions.query_modifiers(state, "nonwar_reroll", faction) > 0:
		if not usage.has("laplace_reroll"):
			usage["laplace_reroll"] = {}
		if int(usage["laplace_reroll"].get(faction, 0)) < 1:
			usage["laplace_reroll"][faction] = 1
			raw_roll = rng.roll_d6()
			roll = raw_roll - (1 if _is_terror(state) else 0)
			reroll_note = "(拉普拉斯重掷→%d)" % raw_roll
	elif burn_popularity and state.get_popularity(faction) > 0 and current + _research_gain(roll) < track:
		state.popularity[faction] = clampi(state.get_popularity(faction) - 1, 0, 99)
		raw_roll = rng.roll_d6()
		roll = raw_roll - (1 if _is_terror(state) else 0)
		reroll_note = "(烧民心重掷→%d)" % raw_roll

	if not free_from_plot:
		if not usage.has("research"):
			usage["research"] = {}
		usage["research"][scholar_id] = int(usage["research"].get(scholar_id, 0)) + 1

	# 修复原版重大断层：掷出 ≤1 时不再倒扣进度为负数，而是真正触发遇难表！
	if roll <= 1:
		var mres: Dictionary = mishap(state, faction, scholar_id, rng)
		_sync_primary_assigned(state, faction)
		var mlog := "%s 研究 %s: 掷 %d%s -> 触发迫害/事故（%s）" % [
			state.FACTION_NAMES.get(faction, faction),
			ScholarData.name_of(scholar_id),
			raw_roll,
			reroll_note,
			str(mres.get("log", "")),
		]
		return {"ok": true, "log": mlog, "roll": roll, "gain": 0, "completed": false, "mishap": mres}

	var gain := _research_gain(roll)
	var new_progress := current + gain
	var overflow := new_progress - track
	if overflow > 0:
		new_progress = track
		state.popularity[faction] = clampi(state.get_popularity(faction) + overflow, 0, Factions.popularity_cap(state, faction))
	state.scholar_research[scholar_id] = new_progress
	var log := "%s 研究 %s: 掷 %d%s -> %+d -> %d/%d" % [
		state.FACTION_NAMES.get(faction, faction),
		ScholarData.name_of(scholar_id),
		raw_roll,
		reroll_note,
		gain,
		new_progress,
		track,
	]
	var done := new_progress >= track
	if done:
		_complete_scholar(state, faction, scholar_id)
		_sync_primary_assigned(state, faction)
		log += "，发明完成！"
	return {"ok": true, "log": log, "roll": roll, "gain": gain, "completed": done}

static func _research_gain(roll: int) -> int:
	if roll >= 6:
		return 2
	if roll >= 4:
		return 1
	return 0

static func _complete_scholar(state, faction: String, scholar_id: String) -> void:
	state.scholar_completed[scholar_id] = true
	var info: Dictionary = ScholarData.info(scholar_id)
	var vp_gain: int = int(info.get("vp", 0))
	if state.scoring_mode == "v1":
		state.popularity[faction] = clampi(state.get_popularity(faction) + 1, 0, Factions.popularity_cap(state, faction))
	else:
		state.set_vp(faction, state.get_vp(faction) + vp_gain)
	var pop: int = int(info.get("pop", 0))
	if pop > 0:
		state.popularity[faction] = clampi(state.get_popularity(faction) + pop, 0, Factions.popularity_cap(state, faction))
	var buff: Dictionary = info.get("buff", {})
	var kind: String = str(buff.get("kind", ""))
	var value: int = int(buff.get("value", 0))
	if scholar_id == "carnot":
		# 卡诺：国力 +1 且任国防领袖时每波法军 +1
		state.national_strength_mod += 1
		Factions.add_modifier(state, "scholar_carnot", "war_battle_if_leader", 1, faction)
	elif kind == "national_strength_mod":
		state.national_strength_mod += value
	elif kind == "popularity_cap":
		Factions.add_modifier(state, "scholar_lamarck", "popularity_cap", value, faction)
	elif kind != "" and value != 0:
		Factions.add_modifier(state, "scholar_" + scholar_id, kind, value, faction)

static func mishap(state, faction: String, scholar_id: String, rng) -> Dictionary:
	var roll: int = rng.roll_d6()
	var execution_threshold := 3 if _is_terror(state) else 2
	if roll <= execution_threshold:
		state.scholar_removed[scholar_id] = true
		var progress: int = int(state.scholar_research.get(scholar_id, 0))
		var draft := progress >= 2
		state.popularity[faction] = clampi(state.get_popularity(faction) - 2, 0, 99)
		_sync_primary_assigned(state, faction)
		return {
			"ok": true,
			"log": "%s 遇难身亡（民心-2%s）" % [ScholarData.name_of(scholar_id), "，留残稿终局+1VP" if draft else ""],
			"draft": draft,
			"removed": true,
		}
	elif roll <= 4:
		if not state.scholar_exile.has(scholar_id):
			state.scholar_exile.append(scholar_id)
		state.popularity[faction] = clampi(state.get_popularity(faction) - 1, 0, 99)
		_sync_primary_assigned(state, faction)
		return {"ok": true, "log": "%s 被捕流亡（民心-1，待大赦回归）" % ScholarData.name_of(scholar_id), "exiled": true}
	else:
		return {"ok": true, "log": "%s 虚惊一场" % ScholarData.name_of(scholar_id), "nothing": true}

static func return_exiled(state, scholar_id: String) -> void:
	state.scholar_exile.erase(scholar_id)
	var owner := str(state.scholar_owner.get(scholar_id, ""))
	if owner != "":
		_sync_primary_assigned(state, owner)

static func can_recruit(state, faction: String, usage: Dictionary) -> bool:
	if state.scholar_display.is_empty():
		return false
	if int(usage.get("recruit", {}).get(faction, 0)) >= 1:
		return false
	var count := scholars_of(state, faction).size()
	if count >= 2:
		return false
	return true

static func recruit(state, faction: String, usage: Dictionary, chosen_sid: String = "") -> Dictionary:
	if not can_recruit(state, faction, usage):
		return {"ok": false, "log": "无法延揽学者"}
	var sid := chosen_sid
	if sid == "" or not (sid in state.scholar_display):
		sid = str(state.scholar_display.pop_back())
	else:
		state.scholar_display.erase(sid)
	var lst := scholars_of(state, faction)
	lst.append(sid)
	state.scholars_list[faction] = lst
	state.scholar_owner[sid] = faction
	state.scholar_research[sid] = 0
	state.scholar_completed[sid] = false
	state.scholar_removed[sid] = false
	_sync_primary_assigned(state, faction)
	if not usage.has("recruit"):
		usage["recruit"] = {}
	usage["recruit"][faction] = int(usage["recruit"].get(faction, 0)) + 1
	return {"ok": true, "log": "%s 延揽学者【%s】" % [state.FACTION_NAMES.get(faction, faction), ScholarData.name_of(sid)], "cost": RECRUIT_COST, "scholar": sid}

static func popularity_cap_bonus(state, faction: String) -> int:
	return Factions.query_modifiers(state, "popularity_cap", faction)
