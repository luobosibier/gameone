extends RefCounted
## 阶段 12 / v3.0：五派人格化非对称 AI。
## 消费 session.pending 的选项列表打分，不直接改状态；
## 每派拥有符合自身历史获胜路径的策略偏好（王党割据否决、立宪议会斡旋、吉伦特外省与主战、雅各宾集权控恐怖、埃贝尔死锁巴黎）。

const CardData := preload("res://core/cards/card_data.gd")
const Factions := preload("res://core/factions.gd")
const War := preload("res://core/war/war.gd")
const AreaControl := preload("res://core/area_control.gd")
const Academy := preload("res://core/academy/academy.gd")

static func choose(ses) -> int:
	var p: Dictionary = ses.pending
	if p.is_empty():
		return 0
	var opts: Array = p.get("options", [])
	if opts.is_empty():
		return 0
	var faction := str(p.get("faction", ses._cur))
	match str(p.get("kind", "")):
		"pick_card":
			return _pick_card(ses, faction, opts)
		"pick_use":
			return _pick_use(ses, faction, opts)
		"action":
			return _pick_action(ses, faction, opts)
		"choose_target":
			return _pick_target(ses, faction, opts)
		"thermidor_vote":
			return _pick_thermidor(ses, faction, opts)
		"debate":
			return _pick_debate(ses, faction, opts)
		"pick_debater":
			return _pick_debater(ses, faction, opts)
		"refuse":
			return _pick_refuse(ses, faction, opts)
		"decree_pick":
			return _pick_decree_propose(ses, faction, opts)
		"decree_vote":
			return _pick_vote(ses, faction, opts)
		"war_declare":
			return _pick_war_declare(ses, faction, opts)
		"war_support":
			return _pick_support(ses, faction, opts)
		"restoration_coup":
			return _find(opts, "coup")
		"keep_card":
			return _pick_keep_card(ses, faction, opts)
	return 0

# ---------------- 选牌与用法 ----------------
static func _pick_card(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	# 若只剩 1 张本派好牌且接近回合末、且本命卡已打出，可留 1 张隔夜蓄谋
	var era_hand: Array = st.hands.get(faction, [])
	var has_home: bool = bool(st.home_ready.get(faction, false))
	var plot_avail: bool = int(ses._usage.get("plot", {}).get(faction, 0)) < 1

	var best := 0
	var best_score := -999.0
	for i in range(opts.size()):
		var o: Dictionary = opts[i]
		if str(o.get("type", "")) == "pass":
			var pass_score := 0.2
			if not has_home and era_hand.size() == 1 and st.round < 6:
				var last_c: Dictionary = CardData.all_cards().get(str(era_hand[0]), {})
				var last_owner := str(last_c.get("faction", ""))
				# 手里最后一张是死敌强力大牌且密谋已用掉时，果断 PASS 留到回合末或避免资敌！
				if not plot_avail and last_owner != faction and last_owner != "neutral":
					pass_score = 4.5
			if pass_score > best_score:
				best_score = pass_score
				best = i
			continue

		var cid := str(o.get("card", ""))
		var card: Dictionary = CardData.all_cards().get(cid, {})
		var ap := int(card.get("ap", 0))
		var owner := str(card.get("faction", ""))
		var score := float(ap) + 0.5
		if CardData.is_home(cid):
			score = 6.8  # 优先发挥本命卡独门引擎
			# 仅在第 6 回合且恐怖恰好为 2（差 1 点就会触发热月表决）且雅各宾自己当权时，才克制特派员
			if faction == "jacobin" and bool(st.home_evolved.get("jacobin", false)) and st.round == 6 and st.terror == 2 and st.ruling == "jacobin":
				score = 3.0
		elif owner == faction:
			score += 3.0
		elif owner == "neutral":
			score += 1.5
		else:
			# 他派牌：若还有密谋额度，优先把死敌的 ★ 大牌用密谋吃掉！
			if plot_avail:
				score += 2.2 if CardData.is_once(cid) else 1.2
			else:
				score -= 1.8  # 无密谋时尽量最后再打他派牌
		if score > best_score:
			best_score = score
			best = i
	return best

static func _pick_use(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	var card: Dictionary = CardData.all_cards().get(str(ses._cur_card), {})
	var owner := str(card.get("faction", ""))

	if CardData.is_home(str(ses._cur_card)):
		if faction == "jacobin" and bool(st.home_evolved.get("jacobin", false)) and st.round == 6 and st.terror == 2 and st.ruling == "jacobin":
			return _find(opts, "use_ap")  # 临界点控恐怖防触发热月表决
		return _find(opts, "use_event")

	if owner == faction:
		return _find(opts, "use_event")

	if owner == "neutral":
		# 中立事件视情况：国力/大捷牌在战争或执政时优先当事件
		if str(ses._cur_card) in ["mid_valmy", "neutral_fleurus", "neutral_total_mobilization", "early_august_fourth"] and faction != "royalist":
			return _find(opts, "use_event")
		return _find(opts, "use_ap")

	# 他派归属牌：若有密谋选项，优先塞进科学院免费研究或转密谋，绝不白送对手大事件！
	var idx_res := _find(opts, "use_plot_research")
	if idx_res >= 0 and not st.is_high_terror():
		return idx_res
	var idx_plot := _find(opts, "use_plot")
	if idx_plot >= 0:
		return idx_plot
	return _find(opts, "use_ap")

# ---------------- 行动打分（五派地理与路线分化） ----------------
static func _area_affinity(state, faction: String, area: String) -> float:
	var is_paris: bool = state.DISTRICTS.has(area)
	match faction:
		"royalist":
			if area == "west": return 3.2
			if area == "center": return 2.2
			return 0.8 if not is_paris else 0.9
		"constitutionalist":
			if area == "paris_tuileries" or area == "paris_saint_germain": return 3.0
			if is_paris: return 2.5
			if area == "north" or area == "center": return 2.4
			return 1.5
		"girondin":
			if not is_paris: return 2.6  # 外省盟主冲击 ≥3 外省里程碑
			return 0.8
		"jacobin":
			if area == "east" or area == "north" or area == "southeast": return 2.9
			if area == "paris_commune" or area == "paris_saint_germain": return 2.7
			return 2.2
		"hebertist":
			if is_paris: return 3.5  # 死锁巴黎四区拿巴黎多数与武装围困
			return 0.6
	return 1.0

static func _pick_action(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	var best := opts.size() - 1
	var best_score := 0.1
	for i in range(opts.size()):
		var o: Dictionary = opts[i]
		var t := str(o.get("type", ""))
		var s := -1.0
		if t == "ability":
			var abil_id := str(o.get("value", {}).get("ability", ""))
			s = 8.5
			if abil_id == "robespierre" and st.round == 6 and st.terror == 2 and st.ruling == "jacobin":
				s = 1.5
			elif abil_id == "louis16" and st.round <= 2:
				s = 2.0
		elif t == "faction_skill":
			var sk := str(o.get("value", {}).get("faction_skill", ""))
			if sk == "beg_aid":
				s = 7.5 if (st.hands.get("royalist", []) as Array).size() >= 2 else 3.0
			elif sk == "street_agitate":
				s = 8.0 if (st.hands.get("hebertist", []) as Array).size() >= 3 else 4.0
		elif t == "action":
			var cost := maxi(1, int(o.get("cost", 1)))
			var area := str(o.get("area", ""))
			var at := str(o.get("action_type", ""))
			var aff := _area_affinity(st, faction, area)
			var ctrl := AreaControl.control_of(st, area)
			var anti_leader := 0.0
			if ctrl != "" and ctrl != faction:
				if ctrl == st.ruling or st.get_vp(ctrl) >= st.get_vp(faction) + 3:
					anti_leader = 3.2  # 桌游多人制衡核心：优先撬动当权领头羊的地盘！
				else:
					anti_leader = 1.2
			var raw := 1.0
			match at:
				"place":
					var own: int = st.influence_in(area, faction)
					var maxo := _max_opp(st, area, faction)
					var val := float(st.area_value(area))
					if own == maxo:
						raw = 7.5 + val + aff
					elif own + 1 == maxo:
						raw = 5.8 + val * 0.8 + aff + anti_leader * 0.6
					elif own == 0 and maxo <= 2 and ctrl != faction:
						raw = 4.5 + val * 0.7 + aff * 0.8 + anti_leader * 0.7  # 积极插旗渗透对手浅控区，衔接宣传转化！
					elif own > maxo and own == maxo + 1:
						raw = 3.0 + aff * 0.5
					else:
						raw = 1.8 + aff * 0.4
				"propaganda":
					raw = 5.8 + aff + anti_leader
				"remove":
					raw = 5.4 + aff * 0.8 + anti_leader
				"coup":
					raw = (8.5 if st.area_stable(area) <= 2 else 7.2) + aff * 1.2 + anti_leader * 1.5
				"research":
					raw = 3.3 if not st.is_high_terror() else 1.8
				"recruit":
					raw = 4.2 if st.round <= 3 else 2.2
			s = raw / float(cost)
		if s > best_score:
			best_score = s
			best = i
	return best

static func _pick_target(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	var best := 0
	var best_score := -999.0
	for i in range(opts.size()):
		var o: Dictionary = opts[i]
		var area := str(o.get("area", ""))
		var v: Dictionary = o.get("value", {})
		var sc := 0.0
		if area != "":
			var own: int = st.influence_in(area, faction)
			var maxo := _max_opp(st, area, faction)
			sc = _area_affinity(st, faction, area) * 2.0 + float(st.area_value(area))
			if own == maxo:
				sc += 8.0
			elif own + 1 == maxo:
				sc += 5.0
		elif v.has("target_faction"):
			var tf := str(v.get("target_faction", ""))
			sc = float(st.get_vp(tf)) * 2.0 + float(st.get_popularity(tf))
		else:
			sc = float(opts.size() - i)
		if sc > best_score:
			best_score = sc
			best = i
	return best

# ---------------- 热月政变 / 议会 / 法令 / 战争 ----------------
static func _pick_thermidor(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	var tyrant: String = st.ruling
	# 仅当执政独裁派声望领先自己、或恐怖轨已达 4+ 危及全员时才联合倒戈；落后不多的激进盟友不盲目帮温和派做嫁衣
	if st.terror >= 4 or st.get_vp(tyrant) > st.get_vp(faction) + 2:
		return _find(opts, "yes")
	if faction == "constitutionalist" or faction == "royalist":
		return _find(opts, "yes")
	return _find(opts, "no")

static func _pick_debate(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	var best := opts.size() - 1
	var best_score := 0.2
	var my_elo := _max_debater_elo(st, faction)
	for i in range(opts.size()):
		var o: Dictionary = opts[i]
		if str(o.get("type", "")) == "skip":
			continue
		var v: Dictionary = o.get("value", {})
		var opp := str(v.get("opp", ""))
		var opp_elo := _max_debater_elo(st, opp)
		var s := float(my_elo - opp_elo) + 2.0
		if opp == st.ruling:
			s += 1.8  # 击败当权派额外 +1 民心
		if faction == "constitutionalist":
			s += 2.2  # 立宪平局判胜且获宪政里程碑 +1 VP
		if s > best_score:
			best_score = s
			best = i
	return best

static func _pick_debater(ses, faction: String, opts: Array) -> int:
	var best := 0
	var best_elo := -1
	for i in range(opts.size()):
		if str(opts[i].get("type", "")) == "back":
			continue
		var pid := str(opts[i].get("value", {}).get("token", ""))
		var elo := Factions.token_eloquence(faction, pid)
		if elo > best_elo:
			best_elo = elo
			best = i
	return best

static func _pick_refuse(ses, faction: String, opts: Array) -> int:
	# 选辩才最高的算子迎战；仅当毫无胜算时才考虑拒绝
	var best := -1
	var best_elo := -1
	for i in range(opts.size()):
		if str(opts[i].get("type", "")) != "accept":
			continue
		var pid := str(opts[i].get("value", {}).get("token", ""))
		var elo := Factions.token_eloquence(faction, pid)
		if elo > best_elo:
			best_elo = elo
			best = i
	if best >= 0:
		return best
	return _find(opts, "refuse")

static func _decree_utility(state, faction: String, decree_id: String) -> float:
	match decree_id:
		"decree_conscription":
			return 2.0 if faction != "royalist" else 0.5
		"decree_price_cap":
			return 3.5 if (faction == "hebertist" or faction == state.ruling) else -0.5
		"decree_suspects":
			if faction == "jacobin" and state.terror >= 3:
				return -2.0  # 防热月反噬
			return 2.5 if faction == state.ruling else -2.0
		"decree_press_freedom":
			return 3.0 if faction == "constitutionalist" else 1.2
		"decree_confiscate_emigre", "decree_church_property", "decree_suppress_rebellion":
			return -4.0 if faction == "royalist" else 2.2
		"decree_constitution":
			return 4.5 if faction == "constitutionalist" else (0.8 if faction == "girondin" else -1.0)
		"decree_relief_poor":
			return 2.8 if (faction in ["hebertist", "jacobin"] or faction == state.ruling) else -0.8
		"decree_war_emergency":
			return 2.5 if (state.war.get("at_war", false) and faction != "royalist") else -1.0
		"decree_amnesty":
			return 3.0 if (state.terror >= 3 and faction == state.ruling) else 1.5
		"decree_protect_property":
			return -3.0 if faction == "hebertist" else (2.8 if faction in ["girondin", "constitutionalist"] else 0.2)
	return 0.5

static func _pick_decree_propose(ses, faction: String, opts: Array) -> int:
	var best := 0
	var best_u := -999.0
	for i in range(opts.size()):
		var cid := str(opts[i].get("card", ""))
		var u := _decree_utility(ses.state, faction, cid)
		if u > best_u:
			best_u = u
			best = i
	return best

static func _pick_vote(ses, faction: String, opts: Array) -> int:
	var cid := str(ses._chosen_decree)
	# 王党靠法令被否决赚反革命里程碑 VP，除非法令大赦/利己否则一律投反对！
	if faction == "royalist":
		if cid in ["decree_amnesty", "decree_protect_property"]:
			return _find(opts, "yes")
		return _find(opts, "no")
	# 立宪派在低恐怖期倾向促成温和立法拿宪政里程碑
	var u := _decree_utility(ses.state, faction, cid)
	if faction == ses.state.ruling:
		u += 1.5  # 当权派防被否决扣民心
	if faction == "constitutionalist" and ses.state.terror <= 2:
		u += 0.8
	return _find(opts, "yes" if u >= 0.0 else "no")

static func _pick_war_declare(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	var ns := War.national_strength(st)
	var w0 := War.wave_strength(st, 0)
	if faction == "girondin" and ns >= w0:
		return _find(opts, "declare")
	if ns >= w0 + 2:
		return _find(opts, "declare")
	return _find(opts, "routine")

static func _pick_support(ses, faction: String, opts: Array) -> int:
	var st = ses.state
	if not st.war.get("at_war", false):
		return 0
	if faction == "royalist":
		var idx := _highest_card(opts, "sabotage")
		if idx >= 0:
			return idx
		return 0
	var fought := clampi(int(st.war.get("fought", 0)), 0, 2)
	var strength: int = War.wave_strength(st, fought)
	var total: int = War.national_strength(st, ses._supports) + _sum_dict(ses._supports) - _sum_dict(ses._sabotages)
	var cur_wins := int(st.war.get("current_wave", 0))
	# 真实桌游心理：非国防领袖绝不白送牌帮对手达成第 3 胜【祖国救星】；仅当推进轨=2 巴黎危急时才出手救国防王党复辟！
	var need_help := false
	if faction == st.defense_leader and total < strength + 3:
		need_help = true
	elif st.enemy_advance >= 2 and cur_wins < 2 and total < strength + 2:
		need_help = true
	if need_help:
		var idx2 := _lowest_card(opts, "support")
		if idx2 >= 0:
			return idx2
	return 0

static func _pick_keep_card(_ses, faction: String, opts: Array) -> int:
	var best := 0
	var best_s := -999
	for i in range(opts.size()):
		var cid := str(opts[i].get("card", ""))
		var c: Dictionary = CardData.all_cards().get(cid, {})
		var s := int(c.get("ap", 0)) * 2 + (5 if str(c.get("faction", "")) == faction else 0)
		if s > best_s:
			best_s = s
			best = i
	return best

# ---------------- 工具 ----------------
static func _max_debater_elo(state, faction: String) -> int:
	var m := 0
	for pid in state.FACTION_PERSONS.get(faction, []):
		if Factions.token_in_play(state, faction, str(pid)) and not Factions.token_debated(state, faction, str(pid)):
			m = maxi(m, Factions.token_eloquence(faction, str(pid)))
	return m

static func _find(opts: Array, type_name: String) -> int:
	for i in range(opts.size()):
		if str(opts[i].get("type", "")) == type_name:
			return i
	return 0

static func _lowest_card(opts: Array, type_name: String) -> int:
	var best := -1
	var best_ap := 999
	for i in range(opts.size()):
		if str(opts[i].get("type", "")) != type_name:
			continue
		var v: Dictionary = opts[i].get("value", {})
		var ap := int(v.get("value", 0))
		if ap < best_ap:
			best_ap = ap
			best = i
	return best

static func _highest_card(opts: Array, type_name: String) -> int:
	var best := -1
	var best_ap := -1
	for i in range(opts.size()):
		if str(opts[i].get("type", "")) != type_name:
			continue
		var v: Dictionary = opts[i].get("value", {})
		var ap := int(v.get("value", 0))
		if ap > best_ap:
			best_ap = ap
			best = i
	return best

static func _sum_dict(d: Dictionary) -> int:
	var total := 0
	for k in d.keys():
		total += int(d[k])
	return total

static func _max_opp(state, area: String, faction: String) -> int:
	var m := 0
	for f in state.FACTION_IDS:
		if f == faction:
			continue
		m = maxi(m, state.influence_in(area, f))
	return m

# ---------------- 自动对局（测试 / 胜率统计） ----------------
static func play_full_game(ses, max_steps := 20000) -> Dictionary:
	if ses.ai_factions.is_empty() and ses.state != null:
		ses.ai_factions = ses.state.FACTION_IDS.duplicate()
	var steps := 0
	while not ses.is_over():
		if ses.pending.is_empty():
			ses.advance()
		if ses.pending.is_empty():
			break
		var idx := choose(ses)
		ses.choose(idx)
		steps += 1
		if steps > max_steps:
			return {"ok": false, "steps": steps}
	return {"ok": true, "steps": steps, "winner": ses.winner, "round": ses.state.round, "reason": str(ses.victory_info.get("reason", ""))}
