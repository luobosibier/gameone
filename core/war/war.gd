extends RefCounted
## 阶段 7 / v3.0：战争系统（E）。
##   * 恢复原版 10 / 12 / 14 联军三波强度（wave_bonus = 0）
##   * 实装「内战牵制版国力」：共和控制外省 − 王党叛乱外省 + 修正（吉伦特联邦自治且未支援时暂停计入）
##   * 修复王党当权干涉轨 -2、修复雅各宾例行开战判定、实装主动宣战入口
##   * 完整接入卡诺 / 沙普 / 蒙日三大军事学者成果 Buff 与派系战争里程碑 VP

const Parliament := preload("res://core/parliament/parliament.gd")
const Factions := preload("res://core/factions.gd")
const AreaControl := preload("res://core/area_control.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")

const WAVE_STRENGTHS := [10, 12, 14]
static var wave_bonus := 0

static func wave_strength(state, wave: int) -> int:
	var base: int = WAVE_STRENGTHS[clampi(wave, 0, WAVE_STRENGTHS.size() - 1)]
	var waves: Array = state.war.get("waves", WAVE_STRENGTHS)
	if wave >= 0 and wave < waves.size():
		base = int(waves[wave])
	return base + wave_bonus

# ---------- 内战牵制版国力 ----------
# 基础动员力 2（首都军工与国民自卫军）+ 共和派实控外省价值 − 王党叛乱外省牵制（每省 -2）+ 修正
static func national_strength(state, supporting_factions: Dictionary = {}) -> int:
	var total := 2
	for r in state.REGIONS.keys():
		var ctrl := AreaControl.control_of(state, r)
		var val: int = state.area_value(r)
		if ctrl == "royalist":
			total -= 2  # 旺代与外省保王叛乱牵制正规军
		elif ctrl != "":
			if ctrl == "girondin" and state.federalist_autonomy and state.ruling != "girondin" and state.defense_leader != "girondin" and int(supporting_factions.get("girondin", 0)) <= 0:
				continue  # 外省联邦自治暂停向敌对中央供兵
			total += val
	total += state.national_strength_mod
	total += Factions.query_modifiers(state, "temp_ns_mod")
	if state.war.get("at_war", false):
		total += Factions.query_modifiers(state, "national_strength_in_war")
	return maxi(1, total)

# ---------- 开战判定与主动宣战 ----------
static func _war_threshold(state) -> int:
	var threshold: int = state.interference
	if state.ruling == "girondin":
		threshold += 2
	threshold += Factions.war_determination_mod(state)
	threshold += Factions.query_modifiers(state, "war_threshold")
	return threshold

static func can_declare_war_actively(state) -> bool:
	if state.war.get("at_war", false):
		return false
	if state.round < 2:
		return false  # 1789 首回合制宪期不可直接对外宣战（符合 1792 宣战史实）
	if state.ruling == "" or state.ruling == "royalist":
		return false
	if state.ruling == "jacobin":
		return state.interference >= 5 or not Factions.robespierre_in_play(state)
	return state.interference >= 3

static func _on_war_started(state, active_declaration := false) -> void:
	state.war["at_war"] = true
	state.war["current_wave"] = 0
	state.war["fought"] = 0
	state.defense_leader = state.ruling
	if Factions.query_modifiers(state, "brissot_war_pop", "girondin") > 0:
		var cap := Factions.popularity_cap(state, "girondin")
		state.popularity["girondin"] = clampi(state.get_popularity("girondin") + 1, 0, cap)
		Factions.remove_modifier_source(state, "abil_brissot_pop")
	if active_declaration and state.ruling == "girondin":
		state.award_milestone_vp("girondin", 2)

static func declare_war_actively(state) -> Dictionary:
	if not can_declare_war_actively(state):
		return {"ok": false, "started": false, "log": "当前不满足主动宣战条件"}
	_on_war_started(state, true)
	return {"ok": true, "started": true, "log": "%s 主动向反法同盟宣战，担任国防领袖！" % state.FACTION_NAMES.get(state.ruling, state.ruling)}

static func determine_war_start(state, rng, ignore_royalist_block := false) -> Dictionary:
	if state.war.get("at_war", false):
		return {"ok": true, "started": false, "log": "已在战争中"}
	if state.ruling == "royalist" and not ignore_royalist_block:
		state.interference = maxi(0, state.interference - 2)
		return {"ok": true, "started": false, "log": "王党执政缓和外交：干涉轨 -2（当前 %d/8），本轮不开战" % state.interference}
	var threshold: int = _war_threshold(state)
	var roll: int = rng.roll_2d6() if rng != null else 7
	var started := roll <= threshold
	if started:
		_on_war_started(state, false)
		return {"ok": true, "started": true, "roll": roll, "threshold": threshold, "log": "开战判定通过，对外战争爆发"}
	return {"ok": true, "started": false, "roll": roll, "threshold": threshold, "log": "开战判定未通过"}

# ---------- 战斗与学者军事成果接入 ----------
static func _defense_leader_seats(state, seats: Dictionary) -> int:
	return int(seats.get(state.defense_leader, 0)) / 5

static func _battle_modifiers(state, leader: String) -> int:
	var mod := Factions.query_modifiers(state, "war_battle", "all")
	# 卡诺【胜利的组织】：若资助者担任国防领袖，每波法军 +1
	if leader != "":
		mod += Factions.query_modifiers(state, "war_battle_if_leader", leader)
	return mod

static func _scholar_support_bonus(state, supports: Dictionary, sabotages: Dictionary) -> int:
	var bonus := 0
	for f in state.FACTION_IDS:
		# 沙普【旗语电报】：未资敌则每波免费支援 +1
		if int(sabotages.get(f, 0)) <= 0 and Factions.query_modifiers(state, "free_support", f) > 0:
			bonus += 1
		# 蒙日【画法几何】：凡弃牌支援法国，效能额外 +2
		if int(supports.get(f, 0)) > 0 and Factions.query_modifiers(state, "support_cap", f) > 0:
			bonus += 2
	return bonus

static func _clear_battle_modifiers(state) -> void:
	var keep := []
	for m in state.modifiers:
		if str(m.get("kind", "")) != "war_battle":
			keep.append(m)
	state.modifiers = keep

static func _next_ruling_after_defeat(state, seats: Dictionary, loser: String) -> String:
	var best := ""
	var best_n := -1
	for f in state.FACTION_IDS:
		if f == loser:
			continue
		var n: int = int(seats.get(f, 0))
		if n > best_n:
			best_n = n
			best = f
	return best

static func _end_war(state) -> void:
	state.war["at_war"] = false
	state.war["current_wave"] = 0
	state.war["fought"] = 0

static func resolve_wave(state, rng, supports := {}, sabotages := {}, no_resistance := false) -> Dictionary:
	if not state.war.get("at_war", false):
		return {"ok": false, "log": "当前未开战"}
	var fought: int = int(state.war.get("fought", 0))
	if fought < 0 or fought >= WAVE_STRENGTHS.size():
		_end_war(state)
		return {"ok": false, "log": "三波已尽，战争结束"}
	var wave: int = int(state.war.get("current_wave", 0))
	var seats: Dictionary = Parliament.allocate_seats(state)
	var enemy_wave: int = wave_strength(state, fought)
	# 若法军已连胜两波、即将一举夺取【祖国救星】即时胜，第三次反法同盟倾巢合围（敌军决战动员 +5）
	if wave >= 2:
		enemy_wave += 5
	var leader: String = state.defense_leader if state.defense_leader != "" else state.ruling
	var wave_no: int = fought + 1

	var france_total := 0
	var enemy_total := 0
	var france_roll := 0
	var enemy_roll := 0
	if not no_resistance:
		france_roll = rng.roll_d6()
		enemy_roll = rng.roll_d6()
		var support_total := 0
		for v in supports.values():
			support_total += int(v)
		support_total += _scholar_support_bonus(state, supports, sabotages)
		var sabotage_total := 0
		for v in sabotages.values():
			sabotage_total += int(v)
		france_total = france_roll + national_strength(state, supports) + _defense_leader_seats(state, seats) + support_total + _battle_modifiers(state, leader)
		enemy_total = enemy_roll + enemy_wave + sabotage_total
		_clear_battle_modifiers(state)
	else:
		# 不抵抗：丧权辱国，领袖额外 -1 民心
		state.popularity[leader] = clampi(state.get_popularity(leader) - 1, 0, 99)

	var france_wins := (not no_resistance) and france_total >= enemy_total
	state.war["fought"] = fought + 1

	if france_wins:
		state.war["current_wave"] = wave + 1
		var vp_gain := 0
		if leader == "girondin" or leader == "jacobin":
			vp_gain = state.award_milestone_vp(leader, 2)
		else:
			vp_gain = state.award_milestone_vp(leader, 1)
		if int(state.war["current_wave"]) >= 3:
			return {
				"ok": true,
				"victory": "patriot",
				"winner": leader,
				"wave": wave,
				"france_total": france_total,
				"enemy_total": enemy_total,
				"france_roll": france_roll,
				"enemy_roll": enemy_roll,
				"log": "三波全胜，%s 成就【祖国救星】！" % state.FACTION_NAMES.get(leader, leader),
			}
		var win_log := "第 %d 波捷报（%s +%d VP）" % [wave_no, state.FACTION_NAMES.get(leader, leader), vp_gain]
		if fought + 1 >= WAVE_STRENGTHS.size():
			_end_war(state)
			win_log += "；三波打完未全胜，对外战争结束，转入国内政治决胜"
		return {
			"ok": true,
			"victory": "",
			"wave": wave,
			"france_total": france_total,
			"enemy_total": enemy_total,
			"france_roll": france_roll,
			"enemy_roll": enemy_roll,
			"log": win_log,
		}
	else:
		state.enemy_advance = clampi(state.enemy_advance + 1, 0, 3)
		var royal_vp: int = state.award_milestone_vp("royalist", 1)
		if state.enemy_advance >= 3:
			return {
				"ok": true,
				"victory": "royalist",
				"winner": "royalist",
				"wave": wave,
				"france_total": france_total,
				"enemy_total": enemy_total,
				"france_roll": france_roll,
				"enemy_roll": enemy_roll,
				"log": "联军攻陷巴黎，王党达成【波旁复辟】！",
			}
		CardEffects._remove_spread(state, leader, 2)
		var next_ruling: String = _next_ruling_after_defeat(state, seats, leader)
		state.ruling = next_ruling
		state.defense_leader = next_ruling
		var lose_log := "第 %d 波战败（推进轨 %d/3，王党获 +%d VP），%s 下台，%s 接任国防领袖" % [
			wave_no, state.enemy_advance, royal_vp, state.FACTION_NAMES.get(leader, leader), state.FACTION_NAMES.get(next_ruling, next_ruling)
		]
		if fought + 1 >= WAVE_STRENGTHS.size():
			_end_war(state)
			lose_log += "；三波打完，战争告一段落"
		return {
			"ok": true,
			"victory": "",
			"wave": wave,
			"france_total": france_total,
			"enemy_total": enemy_total,
			"france_roll": france_roll,
			"enemy_roll": enemy_roll,
			"can_restoration_coup": (state.enemy_advance == 2 and not no_resistance),
			"log": lose_log,
		}

# ---------- 王党复辟政变 ----------
static func restoration_coup(state, rng, mods := 0) -> Dictionary:
	if state.enemy_advance != 2:
		return {"ok": false, "log": "推进轨不为 2，无法发动复辟政变"}
	var roll: int = rng.roll_2d6()
	var check: int = roll + state.enemy_advance + mods + Factions.query_modifiers(state, "royalist_restoration", "royalist")
	var success := check >= 11
	if success:
		return {"ok": true, "victory": "royalist", "winner": "royalist", "roll": roll, "check": check, "log": "复辟政变成功（2d6=%d，总计 %d ≥ 11），波旁王朝复辟！" % [roll, check]}
	return {"ok": true, "victory": "", "roll": roll, "check": check, "log": "复辟政变未逞（2d6=%d，总计 %d < 11）" % [roll, check]}

# ---------- 阶段自动入口（headless） ----------
static func run_phase(state, rng) -> Dictionary:
	var logs := []
	if not state.war.get("at_war", false):
		var det := determine_war_start(state, rng)
		logs.append(det)
		if det.get("started", false):
			var battle := resolve_wave(state, rng)
			logs.append(battle)
		return {"ok": true, "logs": logs}
	else:
		var battle := resolve_wave(state, rng)
		logs.append(battle)
		if state.enemy_advance == 2 and battle.get("victory", "") == "":
			var rc := restoration_coup(state, rng)
			logs.append(rc)
		return {"ok": true, "logs": logs}
