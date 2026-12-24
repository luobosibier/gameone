extends RefCounted
## 阶段 4 / v3.0：卡牌效果注册表（覆盖 10 面本命卡 + 63 张历史事件卡 + 10 张时事卡 + 12 张法令）。
##
## 交互模式约定：
##  * 当 ctx.get("interactive", false) == true 时，凡涉及「选定区域 / 选定对手 / 二选一分支」
##    的主动效果，都会通过 decisions 返回交互请求（pick_area_place / pick_area_convert /
##    pick_area_shield / pick_area_commissar / pick_opponent_purge / pick_faction_deal / pick_branch），
##    由 Session 挂起让玩家亲手点击地图或选项完成。
##  * 当 interactive == false（AI / 无头批量测试）时，自动采用高收益启发式原地结算。

const Factions := preload("res://core/factions.gd")
const AreaControl := preload("res://core/area_control.gd")
const CardData := preload("res://core/cards/card_data.gd")
const ScholarData := preload("res://core/academy/scholar_data.gd")
const War := preload("res://core/war/war.gd")

func execute(state, effect_id: String, params: Dictionary, ctx: Dictionary) -> Dictionary:
	if effect_id == "" or effect_id == "none":
		return {"ok": true, "log": "无效果", "decisions": []}
	if not has_method(effect_id):
		return {"ok": false, "log": "未知效果: " + effect_id, "decisions": []}
	return call(effect_id, state, params, ctx)

# =====================================================================
# 通用辅助
# =====================================================================
static func _ret(text: String, decisions: Array = []) -> Dictionary:
	return {"ok": true, "log": text, "decisions": decisions}

static func _is_interactive(ctx: Dictionary) -> bool:
	return bool(ctx.get("interactive", false))

static func _ctx_faction(params, ctx: Dictionary) -> String:
	if params.has("faction") and str(params["faction"]) != "":
		return str(params["faction"])
	if ctx.has("executor") and str(ctx["executor"]) != "":
		return str(ctx["executor"])
	if ctx.has("owner_faction") and str(ctx["owner_faction"]) != "" and str(ctx["owner_faction"]) != "neutral":
		return str(ctx["owner_faction"])
	return str(ctx.get("playing_faction", state_ruling_fallback(ctx)))

static func state_ruling_fallback(ctx: Dictionary) -> String:
	return str(ctx.get("playing_faction", "constitutionalist"))

static func _fname(state, f: String) -> String:
	return str(state.FACTION_NAMES.get(f, f))

static func _aname(state, area: String) -> String:
	if state.REGIONS.has(area):
		return str(state.REGIONS[area]["name"])
	if state.DISTRICTS.has(area):
		return str(state.DISTRICTS[area]["name"])
	return area

static func _all_areas(state) -> Array:
	var out: Array = []
	for r in state.REGIONS.keys():
		out.append(str(r))
	for d in state.DISTRICTS.keys():
		out.append(str(d))
	return out

static func _areas(state, filter_kind: String, faction: String = "") -> Array:
	if filter_kind == "any_region":
		return Array(state.REGIONS.keys())
	if filter_kind == "any_district":
		return Array(state.DISTRICTS.keys())
	if filter_kind == "any_area":
		return _all_areas(state)
	if filter_kind == "faction_present":
		var out: Array = []
		for area in _all_areas(state):
			if state.influence_in(area, faction) > 0:
				out.append(area)
		return out
	return []

static func _add_pop(state, faction: String, n: int) -> void:
	if faction == "" or not (faction in state.FACTION_IDS):
		return
	var cap: int = Factions.popularity_cap(state, faction)
	state.popularity[faction] = clampi(int(state.popularity.get(faction, 1)) + n, 0, cap)

static func _place_influence(state, area: String, faction: String, n: int) -> void:
	if area == "" or faction == "" or n <= 0:
		return
	if not state.REGIONS.has(area) and not state.DISTRICTS.has(area):
		return
	state.set_influence(area, faction, state.influence_in(area, faction) + n)

static func _remove_influence(state, area: String, faction: String, n: int) -> int:
	if area == "" or faction == "" or n <= 0:
		return 0
	var have: int = state.influence_in(area, faction)
	var actual: int = mini(have, n)
	if actual > 0:
		state.set_influence(area, faction, have - actual)
	return actual

static func _roll(ctx: Dictionary) -> int:
	var r = ctx.get("rng", null)
	if r == null:
		return 3
	return int(r.roll_d6())

## 启发式挑最优放置地：优先能一举夺控（并列变领先 / 差1追平）或高价值区
static func _pick_best_place_area(state, faction: String, candidates: Array) -> String:
	var best := ""
	var best_score := -9999
	for raw in candidates:
		var area := str(raw)
		var own: int = state.influence_in(area, faction)
		var max_other := 0
		for f in state.FACTION_IDS:
			if f != faction:
				max_other = maxi(max_other, state.influence_in(area, f))
		var val: int = state.area_value(area)
		var score := val * 4 + own * 2
		if own == max_other:
			score += 20  # 打破争夺直接夺控！
		elif own + 1 == max_other:
			score += 12  # 追平打入争夺
		elif own > max_other:
			score += 5
		if score > best_score:
			best_score = score
			best = area
	return best

## 交互或自动在候选区放置 n 点（可重复 count 个不同区）
static func _place_choice(state, faction: String, candidates: Array, n: int, count: int, ctx: Dictionary, label_prefix: String, extra_decisions: Array = [], extra_fields: Dictionary = {}) -> Dictionary:
	var valid: Array = []
	for c in candidates:
		var s := str(c)
		if state.REGIONS.has(s) or state.DISTRICTS.has(s):
			valid.append(s)
	if valid.is_empty():
		return _ret(label_prefix, extra_decisions)
	if _is_interactive(ctx) and valid.size() > 1:
		var decs: Array = extra_decisions.duplicate(true)
		var group_id := ("distinct_%s_%d" % [faction, count]) if count > 1 else ""
		for i in range(count):
			var d := {
				"type": "pick_area_place",
				"faction": faction,
				"areas": valid.duplicate(),
				"n": n,
				"prompt": "请选择放置 %d 点影响的区域（%d/%d）" % [n, i + 1, count],
			}
			if group_id != "":
				d["distinct_group"] = group_id
			if i == count - 1 and not extra_fields.is_empty():
				for k in extra_fields.keys():
					d[k] = extra_fields[k]
			decs.append(d)
		return _ret(label_prefix + "（请选择目标区域）", decs)
	var pool: Array = valid.duplicate()
	var placed_names: Array = []
	for i in range(mini(count, pool.size())):
		var pick := _pick_best_place_area(state, faction, pool)
		if pick == "":
			break
		_place_influence(state, pick, faction, n)
		placed_names.append("%s+%d" % [_aname(state, pick), n])
		pool.erase(pick)
	return _ret("%s（%s）" % [label_prefix, "、".join(placed_names)], extra_decisions)

## 保控制权优先的被动自损
static func _remove_spread(state, faction: String, n: int, districts_only := false, regions_only := false) -> int:
	var removed := 0
	while removed < n:
		var target := ""
		var best_loss_cost := 9999
		for area in _all_areas(state):
			if districts_only and not state.DISTRICTS.has(area):
				continue
			if regions_only and not state.REGIONS.has(area):
				continue
			var have: int = state.influence_in(area, faction)
			if have <= 0:
				continue
			var max_other := 0
			for f in state.FACTION_IDS:
				if f != faction:
					max_other = maxi(max_other, state.influence_in(area, f))
			# 优先扣：1) 已经落后的废子；2) 领先富余≥2的安全余量；最后才扣刚好控区的棋子
			var cost := 50
			if have <= max_other:
				cost = 10 + have
			elif have >= max_other + 2:
				cost = 20
			else:
				cost = 80 + state.area_value(area) * 5
			if cost < best_loss_cost:
				best_loss_cost = cost
				target = area
		if target == "":
			break
		state.set_influence(target, faction, state.influence_in(target, faction) - 1)
		removed += 1
	return removed

static func _hit_strongest_opponent(state, area: String, attacker: String) -> Dictionary:
	if state.paris_shield == area and attacker != "constitutionalist":
		return {}
	var best := ""
	var best_n := 0
	for f in state.FACTION_IDS:
		if f == attacker:
			continue
		if state.federalist_autonomy and f == "girondin" and state.REGIONS.has(area) and AreaControl.control_of(state, area) == "girondin":
			continue
		var n: int = state.influence_in(area, f)
		if n > best_n:
			best_n = n
			best = f
	if best == "":
		return {}
	var r := _remove_influence(state, area, best, 1)
	if r > 0:
		return {"faction": best, "area": area}
	return {}

static func _richest_opponent(state, faction: String, by_cards := false) -> String:
	var best := ""
	var best_n := -1
	for f in state.FACTION_IDS:
		if f == faction:
			continue
		var n := 0
		if by_cards:
			n = (state.hands.get(f, []) as Array).size()
		else:
			n = state.get_vp(f) * 2
			for area in _all_areas(state):
				n += state.influence_in(area, f)
		if n > best_n:
			best_n = n
			best = f
	return best

# =====================================================================
# 一、五派双面进化【本命卡】（10 面）
# =====================================================================

static func home_royalist_front(state, _params, ctx) -> Dictionary:
	Factions.add_modifier(state, "home_royal_veto", "decree_veto", 1, "royalist", "", "turn")
	return _place_choice(state, "royalist", ["west", "paris_tuileries"], 1, 1, ctx,
		"王党发动【杜伊勒里宫廷否决】获本回合王室否决权")

static func home_royalist_back(state, _params, ctx) -> Dictionary:
	state.interference = clampi(state.interference + 1, 0, 8)
	var gained := 0
	if AreaControl.control_of(state, "west") == "royalist":
		gained = state.award_milestone_vp("royalist", 1)
	var vp_txt := ("，稳控西部获 +%d VP" % gained) if gained > 0 else ""
	return _place_choice(state, "royalist", Array(state.REGIONS.keys()), 2, 1, ctx,
		"王党掀起【旺代与舒昂圣战】干涉 +1%s" % vp_txt)

static func home_constitutionalist_front(state, _params, ctx) -> Dictionary:
	_add_pop(state, "constitutionalist", 1)
	var g: int = state.award_milestone_vp("constitutionalist", 2)
	var districts := Array(state.DISTRICTS.keys())
	if _is_interactive(ctx):
		return _ret("立宪派部署【一七九一年宪政护盾】民心 +1、+%d VP（请选定护盾保护的巴黎区）" % g, [{
			"type": "pick_area_shield",
			"faction": "constitutionalist",
			"areas": districts,
			"prompt": "请选择部署【国民自卫军护盾】并 +1 影响的巴黎区",
		}])
	var pick := _pick_best_place_area(state, "constitutionalist", districts)
	_place_influence(state, pick, "constitutionalist", 1)
	state.paris_shield = pick
	return _ret("立宪派在 %s 部署【宪政护盾】（+1 影响、免疫夺控），民心 +1、+%d VP" % [_aname(state, pick), g])

static func home_constitutionalist_back(state, _params, ctx) -> Dictionary:
	Factions.add_modifier(state, "home_plain_kingmaker", "virtual_seats", 4, "constitutionalist", "", "turn")
	_add_pop(state, "constitutionalist", 1)
	var gained: int = state.award_milestone_vp("constitutionalist", 3)
	var others: Array = []
	for f in state.FACTION_IDS:
		if f != "constitutionalist":
			others.append(f)
	if _is_interactive(ctx):
		return _ret("立宪平原派虚拟票 +4、获 +%d VP（请选择政治妥协对象）" % gained, [{
			"type": "pick_faction_deal",
			"faction": "constitutionalist",
			"factions": others,
			"prompt": "请选择达成政治妥协的派系（对方 +1 民心）",
		}])
	var partner: String = state.ruling if state.ruling != "constitutionalist" and state.ruling != "" else "girondin"
	_add_pop(state, partner, 1)
	return _ret("立宪发动【平原派造王斡旋】虚拟票 +4、民心 +1、+%d VP；与 %s 妥协（+1 民心）" % [gained, _fname(state, partner)])

static func home_girondin_front(state, _params, ctx) -> Dictionary:
	state.interference = clampi(state.interference + 1, 0, 8)
	_add_pop(state, "girondin", 1)
	var war_txt := ""
	if not state.war.get("at_war", false) and state.round >= 3:
		Factions.add_modifier(state, "home_brissot_crusade", "war_threshold", 2, "", "", "turn")
		var det: Dictionary = War.determine_war_start(state, ctx.get("rng", null))
		if det.get("started", false):
			var gained: int = state.award_milestone_vp("girondin", 1)
			war_txt = "，革命战争爆发，吉伦特 +%d VP" % gained
		else:
			war_txt = "，%s（本回合开战阈值保持 +2）" % det.log
	return _place_choice(state, "girondin", Array(state.REGIONS.keys()), 1, 1, ctx,
		"吉伦特发动【布里索革命十字军】干涉 +1，民心 +1%s" % war_txt)

static func home_girondin_back(state, _params, ctx) -> Dictionary:
	state.federalist_autonomy = true
	var prov_cnt: int = AreaControl.controlled_regions(state, "girondin").size()
	var gained := 0
	if prov_cnt >= 3:
		gained = state.award_milestone_vp("girondin", 1)
	var vp_txt := ("，外省联防获 +%d VP" % gained) if gained > 0 else ""
	return _place_choice(state, "girondin", ["southwest", "southeast", "west", "center"], 1, 1, ctx,
		"吉伦特宣布【外省联邦自治】%s" % vp_txt)

static func home_jacobin_front(state, _params, ctx) -> Dictionary:
	Factions.add_modifier(state, "home_jacobin_net", "debate", 1, "jacobin", "", "turn")
	_add_pop(state, "jacobin", 1)
	var j_bonus := 2 if (AreaControl.controlled_regions(state, "jacobin").size() >= 1 and AreaControl.districts_controlled(state, "jacobin") >= 1) else 1
	var g: int = state.award_milestone_vp("jacobin", j_bonus)
	var g_txt := "、民心 +1、+%d VP" % g
	if _is_interactive(ctx):
		return _ret("雅各宾铺开【全国通讯网】辩论 +1%s（请选定 1 处外省与 1 处巴黎区）" % g_txt, [
			{"type": "pick_area_place", "faction": "jacobin", "areas": Array(state.REGIONS.keys()), "n": 1, "prompt": "请选择放置 1 点雅各宾影响的外省"},
			{"type": "pick_area_place", "faction": "jacobin", "areas": Array(state.DISTRICTS.keys()), "n": 1, "prompt": "请选择放置 1 点雅各宾影响的巴黎区"},
		])
	var r := _pick_best_place_area(state, "jacobin", Array(state.REGIONS.keys()))
	var d := _pick_best_place_area(state, "jacobin", Array(state.DISTRICTS.keys()))
	_place_influence(state, r, "jacobin", 1)
	_place_influence(state, d, "jacobin", 1)
	return _ret("雅各宾【全国通讯网】：%s +1、%s +1，本回合辩论 +1%s" % [_aname(state, r), _aname(state, d), g_txt])

static func home_jacobin_back(state, _params, ctx) -> Dictionary:
	state.national_strength_mod += 1
	state.add_terror(1)
	var gained: int = state.award_milestone_vp("jacobin", 3)
	var all_a := _all_areas(state)
	if _is_interactive(ctx):
		return _ret("救国委员会特派员出巡：国力 +1、+%d VP、恐怖轨升至 %d（请选择接管区域）" % [gained, state.terror], [{
			"type": "pick_area_commissar",
			"faction": "jacobin",
			"areas": all_a,
			"prompt": "请选择特派员整顿的区域（移除对手 1 影响并 +1 雅各宾）",
		}])
	var pick := _pick_best_place_area(state, "jacobin", all_a)
	_hit_strongest_opponent(state, pick, "jacobin")
	_place_influence(state, pick, "jacobin", 1)
	return _ret("雅各宾派遣【救国委员会特派员】至 %s：整顿夺权、国力 +1、+%d VP（恐怖轨 %d/5）" % [_aname(state, pick), gained, state.terror])

static func home_hebertist_front(state, _params, ctx) -> Dictionary:
	var districts := Array(state.DISTRICTS.keys())
	# 护盾使转化无效，不能据此把已有对手的区域当成空区。
	if state.paris_shield != "":
		for f in state.FACTION_IDS:
			if f != "hebertist" and state.influence_in(state.paris_shield, f) > 0:
				districts.erase(state.paris_shield)
				break
	if _is_interactive(ctx):
		return _ret("埃贝尔发动【杜歇老爹的街头怒火】（请选择爆发的巴黎区）", [{
			"type": "pick_area_convert",
			"faction": "hebertist",
			"areas": districts,
			"empty_bonus": 2,
			"pop_on_control": true,
			"vp_on_control": true,
			"prompt": "请选择转化对手 1 影响（无对手则 +2）的巴黎区",
		}])
	var pick := _pick_best_place_area(state, "hebertist", districts)
	var hit := _hit_strongest_opponent(state, pick, "hebertist")
	if hit.is_empty():
		_place_influence(state, pick, "hebertist", 2)
	else:
		_place_influence(state, pick, "hebertist", 1)
	var pop_txt := ""
	if AreaControl.control_of(state, pick) == "hebertist":
		_add_pop(state, "hebertist", 1)
		var hg: int = state.award_milestone_vp("hebertist", 1)
		pop_txt = "，夺控该区 +1 民心、+%d VP" % hg
	return _ret("埃贝尔【杜歇老爹街头怒火】席卷 %s%s" % [_aname(state, pick), pop_txt])

static func home_hebertist_back(state, _params, ctx) -> Dictionary:
	var districts := Array(state.DISTRICTS.keys())
	var pick := _pick_best_place_area(state, "hebertist", districts)
	if _is_interactive(ctx):
		return _ret("无套裤汉集结武装请愿（请先选择增援 +1 的巴黎区，随后结算围困议会）", [{
			"type": "pick_area_journee",
			"faction": "hebertist",
			"areas": districts,
			"prompt": "请选择集结无套裤汉（+1 影响）的巴黎区",
		}])
	_place_influence(state, pick, "hebertist", 1)
	return resolve_hebertist_journee_after_place(state, pick)

static func resolve_hebertist_journee_after_place(state, pick: String) -> Dictionary:
	var txt := "埃贝尔在 %s +1" % _aname(state, pick)
	if AreaControl.paris_majority_holder(state) == "hebertist":
		Factions.add_modifier(state, "home_journee_bayonets", "virtual_seats", 5, "hebertist", "", "turn")
		if state.ruling != "" and state.ruling != "hebertist" and state.get_popularity(state.ruling) > 0:
			_add_pop(state, state.ruling, -1)
			txt += "，%s民心 -1" % _fname(state, state.ruling)
		_add_pop(state, "hebertist", 1)
		var gained: int = state.award_milestone_vp("hebertist", 2)
		txt += "，埃贝尔持巴黎多数，+1 民心、+%d VP、本回合 +5 街头刺刀票！" % gained
	return _ret(txt)

# =====================================================================
# 二、A 阶段 10 张真正的时事卡
# =====================================================================

static func news_grain_price(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "news_grain_price", "food_price", 1, "all", "", "turn")
	var boosted: Array = []
	for d in state.DISTRICTS.keys():
		if boosted.size() >= 2:
			break
		if state.influence_in(d, "hebertist") > 0:
			_place_influence(state, d, "hebertist", 1)
			boosted.append(_aname(state, d))
	if state.get_popularity(state.ruling) > 0:
		_add_pop(state, state.ruling, -1)
	else:
		_remove_spread(state, state.ruling, 1, true)
	var vp_txt := ""
	if AreaControl.districts_controlled(state, "hebertist") > 0:
		var g: int = state.award_milestone_vp("hebertist", 1)
		if g > 0:
			vp_txt = "，埃贝尔趁面包荒获 +%d VP" % g
	return _ret("粮价飞涨：埃贝尔在 %s 扩张，当权派受责%s" % ["、".join(boosted) if not boosted.is_empty() else "巴黎蓄势", vp_txt])

static func news_paris_riot(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "news_paris_riot_cost", "paris_cost_mod", -1, "all", "", "turn")
	Factions.add_modifier(state, "news_paris_riot_deb", "debate", -1, state.ruling, "", "turn")
	var vp_txt := ""
	if AreaControl.districts_controlled(state, "hebertist") > 0:
		var g: int = state.award_milestone_vp("hebertist", 1)
		if g > 0:
			vp_txt = "；埃贝尔获街头里程碑 +%d VP" % g
	return _ret("巴黎市民骚乱：本回合全派巴黎铺设费用 -1，当权派辩论 -1%s" % vp_txt)

static func news_good_harvest(state, _params, ctx) -> Dictionary:
	var decisions := []
	for f in state.FACTION_IDS:
		var res := _place_choice(state, f, ["west", "center", "southwest"], 1, 1, ctx, "外省丰收",
			[], {"prompt": "【外省丰收】请选择一个外省增加 1 点影响"})
		decisions.append_array(res.decisions)
	return _ret("外省丰收：五派各在西部、中部或西南选择一处 +1 影响", decisions)

static func news_assignat_inflation(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "news_assignat_hand", "hand_limit_mod", -1, "all", "", "turn")
	Factions.add_modifier(state, "news_assignat_ns", "temp_ns_mod", -1, "all", "", "turn")
	return _ret("指券恶性贬值：本回合补牌上限 -1，国力临时 -1")

static func news_border_crisis(state, _params, _ctx) -> Dictionary:
	state.interference = clampi(state.interference + 1, 0, 8)
	Factions.add_modifier(state, "news_border_cost", "frontier_cost_mod", -1, "all", "", "turn")
	return _ret("边境告急：干涉轨 +1；本回合北部与东部铺设费用 -1")

static func news_newspaper_boom(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "news_papers_deb", "debate", 1, "all", "", "turn")
	_add_pop(state, "constitutionalist", 1)
	_add_pop(state, "girondin", 1)
	return _ret("政治报刊狂潮：本回合全员辩论 +1；立宪与吉伦特各 +1 民心")

static func news_epidemic(state, _params, _ctx) -> Dictionary:
	for f in state.FACTION_IDS:
		_remove_spread(state, f, 1, true)
	var vp_txt := ""
	if AreaControl.paris_majority_holder(state) == "hebertist":
		var g: int = state.award_milestone_vp("hebertist", 1)
		if g > 0:
			vp_txt = "；埃贝尔掌控公社救济获 +%d VP" % g
	return _ret("军营疫病与恐慌：各派在巴黎各失去 1 点影响%s" % vp_txt)

static func news_salon_summer(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "news_salon_c", "debate", 1, "constitutionalist", "", "turn")
	Factions.add_modifier(state, "news_salon_g", "debate", 1, "girondin", "", "turn")
	var boosted := 0
	for sid in state.scholar_owner.keys():
		var owner := str(state.scholar_owner.get(sid, ""))
		if owner == "" or bool(state.scholar_completed.get(sid, false)) or bool(state.scholar_removed.get(sid, false)) or (sid in state.scholar_exile):
			continue
		var trk: int = ScholarData.track_length(str(sid))
		var cur: int = int(state.scholar_research.get(sid, 0))
		if cur + 1 < trk:
			state.scholar_research[sid] = cur + 1
			boosted += 1
	return _ret("启蒙沙龙之夏：立宪/吉伦特辩论 +1；%d 位在场学者研究进度 +1" % boosted)

static func news_emigre_plot(state, _params, _ctx) -> Dictionary:
	state.interference = clampi(state.interference + 1, 0, 8)
	_add_pop(state, "royalist", 1)
	return _ret("流亡贵族边境串联：干涉轨 +1，王党 +1 民心并摸 1 牌", [{"type": "draw", "faction": "royalist", "n": 1}])

static func news_market_day(state, _params, _ctx) -> Dictionary:
	for f in state.FACTION_IDS:
		Factions.add_modifier(state, "news_market_day_" + f, "first_ap_bonus", 1, f, "", "turn")
	return _ret("全国结盟节庆：本回合每派打出的第一张行动点牌额外 +1 AP")

# =====================================================================
# 三、12 张议会法令
# =====================================================================

static func add_national_strength_mod(state, params, _ctx) -> Dictionary:
	var n: int = int(params.get("value", 0))
	state.national_strength_mod += n
	return _ret("国力修正 %+d" % n)

static func decree_conscription_v3(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "decree_conscription", "temp_ns_mod", 2, "all")
	_place_influence(state, "west", "royalist", 1)
	return _ret("征兵三十万：法令有效期间国力 +2，王党立即在西部 +1")

static func decree_price_cap(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "decree_price_cap", "decree_pop_ruling", 1, "all")
	_place_influence(state, "paris_commune", "hebertist", 1)
	return _ret("全面最高限价令：当权派每回合 +1 民心；埃贝尔市政区 +1")

static func decree_suspects(state, _params, _ctx) -> Dictionary:
	state.add_terror(1)
	Factions.add_modifier(state, "decree_suspects", "decree_discard_after_parliament", 1, "all")
	return _ret("嫌疑犯法令：恐怖轨 +1（当前 %d/5），法令有效期间每次有法令通过，手牌最多的非当权派自动弃 1 牌" % state.terror)

static func decree_press_freedom(state, _params, _ctx) -> Dictionary:
	var decisions := []
	for f in state.FACTION_IDS:
		decisions.append({"type": "draw", "faction": f, "n": 1})
	_add_pop(state, "constitutionalist", 1)
	return _ret("新闻出版自由：各派摸 1 牌，立宪 +1 民心", decisions)

static func decree_confiscate_emigre(state, _params, _ctx) -> Dictionary:
	state.national_strength_mod += 1
	_add_pop(state, "royalist", -1)
	return _ret("没收流亡贵族财产：国力 +1，王党 -1 民心")

static func decree_church_property(state, _params, _ctx) -> Dictionary:
	state.national_strength_mod += 1
	_remove_influence(state, "west", "royalist", 1)
	return _ret("教会财产国有化：国力 +1，王党西部 -1")

static func decree_constitution(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "constitutionalist", 2)
	var g: int = state.award_milestone_vp("constitutionalist", 1)
	if state.ruling == "constitutionalist":
		Factions.add_modifier(state, "decree_constitution", "virtual_seats", 2, "constitutionalist")
	return _ret("宪法颁布：立宪 +2 民心、+%d VP%s" % [g, "、持续虚拟票 +2" if state.ruling == "constitutionalist" else ""])

static func decree_suppress_rebellion(state, _params, _ctx) -> Dictionary:
	var loss := 3 if ("mid_vendee_rebellion" in state.removed_cards) else 2
	var r := _remove_spread(state, "royalist", loss)
	return _ret("平定外省叛乱：王党失去 %d 点影响" % r)

static func decree_relief_poor(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "hebertist", 1)
	_add_pop(state, "jacobin", 1)
	_add_pop(state, state.ruling, 1)
	return _ret("万托斯救济穷人法令：埃贝尔、雅各宾与当权派各 +1 民心")

static func decree_war_emergency(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "decree_war_emergency_ns", "national_strength_in_war", 2, "all")
	Factions.add_modifier(state, "decree_war_emergency_debate", "debate", -1, "all")
	return _ret("祖国在危急中：战时国力 +2，所有派辩论 -1")

static func decree_amnesty(state, _params, _ctx) -> Dictionary:
	for f in state.FACTION_IDS:
		_add_pop(state, f, 1)
	state.add_terror(-1)
	var returned: int = (state.scholar_exile as Array).size()
	state.scholar_exile.clear()
	return _ret("大赦与和解：全员 +1 民心，恐怖轨 -1（当前 %d/5），%d 位流亡学者回归" % [state.terror, returned])

static func decree_protect_property(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "girondin", 1)
	_add_pop(state, "constitutionalist", 1)
	_add_pop(state, "hebertist", -1)
	return _ret("保护私有财产：吉伦特与立宪各 +1 民心，埃贝尔 -1 民心")

# =====================================================================
# 四、通用参数化事件效果
# =====================================================================

static func place_influence_free(state, params, ctx) -> Dictionary:
	var f := _ctx_faction(params, ctx)
	var n: int = int(params.get("n", 1))
	var opts = params.get("area_options", "any_region")
	var cands: Array = _areas(state, str(opts), f) if opts is String else Array(opts)
	return _place_choice(state, f, cands, n, 1, ctx, "%s 建立据点" % _fname(state, f))

static func place_influence_multi(state, params, ctx) -> Dictionary:
	var f := _ctx_faction(params, ctx)
	var n: int = int(params.get("n", 1))
	var count: int = int(params.get("count", 2))
	var opts = params.get("area_options", "any_region")
	var cands: Array = _areas(state, str(opts), f) if opts is String else Array(opts)
	return _place_choice(state, f, cands, n, count, ctx, "%s 多地扩张" % _fname(state, f))

static func place_influence_and_pop(state, params, _ctx) -> Dictionary:
	for p in params.get("places", []):
		_place_influence(state, str(p.get("area", "")), str(p.get("faction", "")), int(p.get("n", 1)))
	for p in params.get("pop", []):
		_add_pop(state, str(p.get("faction", "")), int(p.get("n", 1)))
	return _ret("势力影响与民心提升")

static func add_interference_and_place(state, params, ctx) -> Dictionary:
	var val: int = int(params.get("value", 1))
	state.interference = clampi(state.interference + val, 0, 8)
	var f := _ctx_faction(params, ctx)
	var n: int = int(params.get("n", 1))
	var opts = params.get("area_options", ["west"])
	var cands: Array = _areas(state, str(opts), f) if opts is String else Array(opts)
	return _place_choice(state, f, cands, n, 1, ctx, "干涉轨 +%d，%s 登陆集结" % [val, _fname(state, f)])

# =====================================================================
# 五、63 张道尔核心史实事件卡（Early / Mid / Late）
# =====================================================================

# ---- EARLY ----
static func early_tennis_court(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "constitutionalist", 2)
	var g: int = state.award_milestone_vp("constitutionalist", 1)
	var extra := ""
	if state.ruling != "constitutionalist":
		Factions.add_modifier(state, "early_tennis_court", "virtual_seats", 2, "constitutionalist", "", "turn")
		extra = "、本回合虚拟票 +2"
	return _ret("网球场宣誓：立宪 +2 民心、+%d VP%s" % [g, extra])

static func early_human_rights(state, _params, ctx) -> Dictionary:
	_add_pop(state, "constitutionalist", 1)
	Factions.add_modifier(state, "early_human_rights", "debate", 1, "", "", "turn")
	return _place_choice(state, "constitutionalist", Array(state.DISTRICTS.keys()), 1, 1, ctx,
		"人权宣言：立宪 +1 民心，全员辩论 +1")

static func early_national_guard_oath(state, _params, ctx) -> Dictionary:
	_place_influence(state, "paris_tuileries", "constitutionalist", 1)
	_add_pop(state, "constitutionalist", 1)
	if Factions.token_in_play(state, "constitutionalist", "la_fayette"):
		return _place_choice(state, "constitutionalist", Array(state.DISTRICTS.keys()), 1, 1, ctx,
			"拉法耶特组建国民自卫军：王宫区 +1、民心 +1，拉法耶特额外增援")
	return _ret("国民自卫军组建：立宪王宫区 +1、民心 +1")

static func early_constituent_closes(state, _params, ctx) -> Dictionary:
	_add_pop(state, "constitutionalist", 2)
	if state.ruling == "constitutionalist":
		var g: int = state.award_milestone_vp("constitutionalist", 1)
		return _place_choice(state, "constitutionalist", _all_areas(state), 1, 1, ctx,
			"制宪议会自抑法令：立宪 +2 民心、+%d VP" % g)
	return _ret("制宪议会闭幕：立宪 +2 民心")

static func early_royal_veto(state, _params, _ctx) -> Dictionary:
	var rem: Array = state.removed_cards
	var monarchy_gone: bool = ("mid_republic_declared" in rem) or ("mid_august_tenth" in rem) or not Factions.token_in_play(state, "royalist", "louis16")
	if monarchy_gone:
		state.interference = clampi(state.interference + 1, 0, 8)
		_place_influence(state, "west", "royalist", 1)
		return _ret("王权已废除，国王否决权失效：改为保王党幕后掣肘（干涉轨 +1，王党西部 +1）")
	Factions.add_modifier(state, "early_royal_veto", "decree_veto", 1, "royalist", "", "turn")
	return _ret("国王行使搁置否决权：本回合议会通过的法令将被王室作废（王党获 +2 VP 且干涉 +1）")

static func early_royal_priest(state, _params, _ctx) -> Dictionary:
	_place_influence(state, "west", "royalist", 1)
	_place_influence(state, "center", "royalist", 1)
	var extra := ""
	if AreaControl.control_of(state, "west") == "royalist" or AreaControl.control_of(state, "center") == "royalist":
		_add_pop(state, "royalist", 1)
		extra = "，稳控乡村教区 +1 民心"
	return _ret("拒宣誓教士布道：王党西部、中部各 +1%s" % extra)

static func early_secret_correspondence(state, _params, _ctx) -> Dictionary:
	state.interference = clampi(state.interference + 1, 0, 8)
	Factions.add_modifier(state, "early_secret_correspondence", "plot_ap_bonus", 1, "royalist", "", "turn")
	return _ret("杜伊勒里密信：干涉轨 +1，王党抽 1 牌且本回合密谋 +1 AP", [{"type": "draw", "faction": "royalist", "n": 1}])

static func early_noble_luggage(state, _params, _ctx) -> Dictionary:
	_place_influence(state, "west", "royalist", 1)
	state.interference = clampi(state.interference + 1, 0, 8)
	return _ret("阿尔图瓦伯爵流亡：王党西部 +1，干涉轨 +1")

static func early_abolish_internal_taxes(state, _params, ctx) -> Dictionary:
	_place_influence(state, "southwest", "girondin", 1)
	_place_influence(state, "southeast", "girondin", 1)
	_add_pop(state, "girondin", 1)
	return _place_choice(state, "girondin", Array(state.REGIONS.keys()), 1, 1, ctx,
		"废除国内关税壁垒：吉伦特西南/东南各 +1、民心 +1，外省额外扩张")

static func early_brissot_salon_v3(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "girondin", 1)
	Factions.add_modifier(state, "early_brissot_salon", "debate", 1, "girondin", "", "turn")
	return _ret("罗兰夫人的沙龙：吉伦特 +1 民心、辩论 +1、抽 1 牌", [{"type": "draw", "faction": "girondin", "n": 1}])

static func early_mountain_emerges(state, _params, ctx) -> Dictionary:
	Factions.add_modifier(state, "early_mountain_deb", "debate", 1, "jacobin", "", "turn")
	Factions.add_modifier(state, "early_mountain_seat", "virtual_seats", 2, "jacobin", "", "turn")
	return _place_choice(state, "jacobin", Array(state.DISTRICTS.keys()), 1, 2, ctx,
		"山岳派集结：雅各宾本回合辩论 +1、虚拟票 +2")

static func early_robespierre_first_speech(state, _params, ctx) -> Dictionary:
	if Factions.token_in_play(state, "jacobin", "robespierre"):
		_add_pop(state, "jacobin", 2)
		return _place_choice(state, "jacobin", _all_areas(state), 1, 1, ctx,
			"不可腐蚀者演说：雅各宾 +2 民心")
	return _place_choice(state, "jacobin", Array(state.DISTRICTS.keys()), 2, 1, ctx,
		"山岳派街头动员：雅各宾巴黎扩张")

static func early_cafe_jacobin(state, _params, ctx) -> Dictionary:
	if _is_interactive(ctx):
		return _ret("全国支部通讯网络（请选定 1 处巴黎区与 1 处外省）", [
			{"type": "pick_area_place", "faction": "jacobin", "areas": Array(state.DISTRICTS.keys()), "n": 1, "prompt": "请选择放置 1 点雅各宾影响的巴黎区"},
			{"type": "pick_area_place", "faction": "jacobin", "areas": Array(state.REGIONS.keys()), "n": 1, "prompt": "请选择放置 1 点雅各宾影响的外省"},
		])
	var d := _pick_best_place_area(state, "jacobin", Array(state.DISTRICTS.keys()))
	var r := _pick_best_place_area(state, "jacobin", Array(state.REGIONS.keys()))
	_place_influence(state, d, "jacobin", 1)
	_place_influence(state, r, "jacobin", 1)
	return _ret("雅各宾支部通讯网：%s +1、%s +1" % [_aname(state, d), _aname(state, r)])

static func early_bastille(state, params, ctx) -> Dictionary:
	var playing := str(ctx.get("playing_faction", _ctx_faction(params, ctx)))
	var removed := _remove_influence(state, "paris_tuileries", "royalist", 99)
	_place_influence(state, "paris_saint_antoine", "hebertist", 1)
	# 埃贝尔派选择区域，但卡面指定由出牌派获得这点影响。
	return _place_choice(state, playing, Array(state.DISTRICTS.keys()), 1, 1, ctx,
		"攻占巴士底狱：王宫区清除王党 %d 点，埃贝尔圣安托万 +1" % removed, [],
		{"chooser": "hebertist", "prompt": "为出牌的%s选择一个巴黎区，放置其 1 点影响" % _fname(state, playing)})

static func early_women_march(state, _params, _ctx) -> Dictionary:
	var moved := 0
	for f in state.FACTION_IDS:
		var n: int = state.influence_in("paris_tuileries", f)
		if n > 0:
			state.set_influence("paris_tuileries", f, 0)
			_place_influence(state, "paris_commune", f, n)
			moved += n
	_place_influence(state, "paris_commune", "hebertist", 2)
	var g: int = state.award_milestone_vp("hebertist", 1)
	return _ret("十月妇女进军凡尔赛：王宫区 %d 点迁往市政区，埃贝尔市政区 +2、+%d VP" % [moved, g])

static func early_petition_sans_culottes(state, _params, ctx) -> Dictionary:
	var districts := Array(state.DISTRICTS.keys())
	if _is_interactive(ctx):
		return _ret("科德利埃与战神广场请愿（请选择爆发巴黎区）", [{
			"type": "pick_area_convert",
			"faction": "hebertist",
			"areas": districts,
			"place_n": 2,
			"empty_bonus": 2,
			"pop_on_control": false,
			"prompt": "请选择移除对手 1 点并 +2 埃贝尔影响的巴黎区",
		}])
	var pick := _pick_best_place_area(state, "hebertist", districts)
	_hit_strongest_opponent(state, pick, "hebertist")
	_place_influence(state, pick, "hebertist", 2)
	return _ret("科德利埃广场请愿：埃贝尔在 %s 清洗对手并 +2" % _aname(state, pick))

static func early_august_fourth(state, _params, _ctx) -> Dictionary:
	for f in state.FACTION_IDS:
		var cands := _areas(state, "faction_present", f)
		if cands.is_empty():
			cands = _all_areas(state)
		var pick := _pick_best_place_area(state, f, cands)
		_place_influence(state, pick, f, 1)
	_add_pop(state, state.ruling, 1)
	state.award_milestone_vp(state.ruling, 1)
	return _ret("八月四日之夜：各派在己方阵地 +1；当权派 +1 民心、+1 VP")

static func early_clergy_civil_v3(state, _params, _ctx) -> Dictionary:
	_place_influence(state, "west", "royalist", 2)
	_add_pop(state, "constitutionalist", 1)
	state.interference = clampi(state.interference + 1, 0, 8)
	return _ret("教士公民组织法：王党西部 +2，立宪 +1 民心，干涉轨 +1")

# ---- MID ----
static func mid_vendee_rebellion(state, _params, ctx) -> Dictionary:
	var amount := 3
	var txt := ""
	if state.ruling != "royalist":
		var roll := _roll(ctx)
		if roll >= 5:
			amount = 2
			txt = "（当权派掷 %d 部分遏制，改为 +2）" % roll
		else:
			txt = "（当权派掷 %d 镇压失败，全额 +3）" % roll
	_place_influence(state, "west", "royalist", amount)
	state.home_evolved["royalist"] = true
	var g: int = state.award_milestone_vp("royalist", 1)
	return _ret("旺代保王军大起义：王党西部 +%d%s，王党本命进化、+%d VP" % [amount, txt, g])

static func mid_coblenz_exiles(state, _params, ctx) -> Dictionary:
	state.interference = clampi(state.interference + 1, 0, 8)
	if _is_interactive(ctx):
		return _ret("科布伦茨流亡军集结：干涉轨 +1（请选择一项支援）", [{
			"type": "pick_branch",
			"faction": "royalist",
			"prompt": "科布伦茨流亡军：请选择支援方式",
			"branches": [
				{"label": "在西部 +2 王党影响", "kind": "place", "area": "west", "n": 2},
				{"label": "在东部 +2 王党影响", "kind": "place", "area": "east", "n": 2},
				{"label": "抽取 2 张时代牌", "kind": "draw", "n": 2},
			],
		}])
	_place_influence(state, "west", "royalist", 2)
	return _ret("科布伦茨流亡军：干涉轨 +1，王党西部 +2")

static func mid_queen_trial(state, _params, _ctx) -> Dictionary:
	if Factions.token_in_play(state, "royalist", "marie_antoinette"):
		Factions.remove_person(state, "royalist", "marie_antoinette")
	state.interference = clampi(state.interference + 2, 0, 8)
	_add_pop(state, "royalist", 1)
	var g: int = state.award_milestone_vp("royalist", 1)
	return _ret("王后受审：玛丽·安托瓦内特退场，干涉轨 +2，王党 +1 民心、+%d VP" % g)

static func mid_white_terror_prelude(state, _params, ctx) -> Dictionary:
	var target_area := "west"
	var w_opp := 0
	var c_opp := 0
	for f in state.FACTION_IDS:
		if f != "royalist":
			w_opp += state.influence_in("west", f)
			c_opp += state.influence_in("center", f)
	if c_opp > w_opp:
		target_area = "center"
	_hit_strongest_opponent(state, target_area, "royalist")
	_hit_strongest_opponent(state, target_area, "royalist")
	return _place_choice(state, "royalist", ["west", "center"], 1, 1, ctx,
		"外省保王党串联：清除 %s 对手影响" % _aname(state, target_area))

static func mid_constitutional_petition(state, _params, ctx) -> Dictionary:
	Factions.add_modifier(state, "mid_const_pet", "virtual_seats", 3, "constitutionalist", "", "turn")
	_add_pop(state, "constitutionalist", 1)
	return _place_choice(state, "constitutionalist", Array(state.DISTRICTS.keys()), 1, 1, ctx,
		"斐扬护宪请愿：立宪虚拟票 +3、民心 +1")

static func mid_moderate_republic_v3(state, _params, ctx) -> Dictionary:
	_add_pop(state, "constitutionalist", 2)
	var g: int = state.award_milestone_vp("constitutionalist", 1)
	return _place_choice(state, "constitutionalist", _all_areas(state), 1, 1, ctx,
		"沼泽平原派结盟：立宪 +2 民心、+%d VP" % g)

static func mid_saint_germain_v3(state, _params, _ctx) -> Dictionary:
	_place_influence(state, "paris_saint_germain", "constitutionalist", 2)
	state.add_terror(-1)
	return _ret("圣日耳曼温和报界抗争：立宪圣日耳曼区 +2，恐怖轨 -1")

static func mid_war_on_austria(state, _params, ctx) -> Dictionary:
	state.national_strength_mod += 1
	Factions.add_modifier(state, "mid_war_on_austria", "war_threshold", 3, "", "", "turn")
	var txt := "对奥宣战：国力 +1"
	if not state.war.get("at_war", false):
		var det: Dictionary = War.determine_war_start(state, ctx.get("rng", null), true)
		if det.get("started", false):
			var g: int = state.award_milestone_vp("girondin", 2)
			txt += "，革命战争爆发！吉伦特获武功里程碑 +%d VP" % g
		else:
			txt += "，本回合开战阈值 +3"
	return _ret(txt)

static func mid_federalist_rebellion(state, _params, _ctx) -> Dictionary:
	_place_influence(state, "southwest", "girondin", 2)
	_place_influence(state, "southeast", "girondin", 2)
	_remove_influence(state, "southeast", "jacobin", 1)
	state.home_evolved["girondin"] = true
	state.federalist_autonomy = true
	var g: int = state.award_milestone_vp("girondin", 1)
	return _ret("联邦党起义：吉伦特西南/东南各 +2，雅各宾东南 -1；吉伦特本命进化并开启【联邦自治】（+%d VP）" % g)

static func mid_brissot_war_report(state, _params, ctx) -> Dictionary:
	state.national_strength_mod += 1
	if state.war.get("at_war", false):
		Factions.add_modifier(state, "mid_brissot_war", "war_battle", 1, "all")
	return _place_choice(state, "girondin", ["southeast", "north"], 2, 1, ctx,
		"马赛义勇军北上：国力 +1%s" % ("、本波法军 +1" if state.war.get("at_war", false) else ""))

static func mid_provincial_leagues_v3(state, _params, ctx) -> Dictionary:
	if _is_interactive(ctx):
		return _place_choice(state, "girondin", Array(state.REGIONS.keys()), 2, 1, ctx, "外省商业自治同盟", [], {"pop_if_regions_ge": 2})
	var res := _place_choice(state, "girondin", Array(state.REGIONS.keys()), 2, 1, ctx, "外省商业自治同盟")
	if AreaControl.controlled_regions(state, "girondin").size() >= 2:
		_add_pop(state, "girondin", 1)
		res["log"] = str(res["log"]) + "；控 ≥2 外省 +1 民心"
	return res

static func mid_republic_declared(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "mid_republic_declared", "debate", -1, "royalist", "")
	_add_pop(state, "jacobin", 1)
	state.home_evolved["jacobin"] = true
	state.home_evolved["royalist"] = true
	var g: int = state.award_milestone_vp("jacobin", 1)
	return _ret("共和国宣告：废除王权（王党本命强制进化、永久辩论 -1）；雅各宾 +1 民心、+%d VP、本命进化为【救国委员会特派员】" % g)

static func mid_louis_trial(state, _params, _ctx) -> Dictionary:
	var yes := 0
	var no := 0
	for f in state.FACTION_IDS:
		var w := 0
		for r in state.REGIONS.keys():
			if AreaControl.control_of(state, r) == f:
				w += int(state.REGIONS[r]["value"])
		for d in state.DISTRICTS.keys():
			if AreaControl.control_of(state, d) == f:
				w += 1
		if f == "constitutionalist":
			w += 2
		if f == "royalist" or f == "constitutionalist":
			no += w
		else:
			yes += w
	if yes >= no:
		Factions.remove_person(state, "royalist", "louis16")
		var n := _remove_spread(state, "royalist", 3)
		state.interference = clampi(state.interference + 2, 0, 8)
		state.home_evolved["royalist"] = true
		var g: int = state.award_milestone_vp("jacobin", 2)
		return _ret("审判路易十六通过（%d:%d）：国王伏法，王党 -%d 影响（本命进化为旺代圣战），干涉 +2，雅各宾 +%d VP" % [yes, no, n, g])
	_add_pop(state, "royalist", 1)
	var gr: int = state.award_milestone_vp("royalist", 1)
	return _ret("审判路易十六否决（%d:%d）：王党 +1 民心、+%d VP" % [yes, no, gr])

static func mid_marat_death(state, _params, ctx) -> Dictionary:
	if Factions.token_in_play(state, "jacobin", "marat"):
		Factions.remove_person(state, "jacobin", "marat")
	_add_pop(state, "jacobin", 1)
	var g: int = state.award_milestone_vp("jacobin", 1)
	return _place_choice(state, "jacobin", Array(state.DISTRICTS.keys()), 2, 1, ctx,
		"马拉遇刺成烈士：雅各宾 +1 民心、+%d VP" % g)

static func mid_public_safety(state, _params, ctx) -> Dictionary:
	Factions.add_modifier(state, "mid_public_safety", "virtual_seats", 3, "jacobin", "", "turn")
	state.national_strength_mod += 1
	var g: int = state.award_milestone_vp("jacobin", 1)
	return _place_choice(state, "jacobin", _all_areas(state), 2, 1, ctx,
		"救国委员会初创：雅各宾虚拟票 +3、国力 +1、+%d VP" % g)

static func mid_august_tenth(state, _params, _ctx) -> Dictionary:
	var n := _remove_influence(state, "paris_tuileries", "royalist", 99)
	n += _remove_influence(state, "paris_tuileries", "constitutionalist", 99)
	_place_influence(state, "paris_tuileries", "hebertist", 2)
	Factions.add_modifier(state, "mid_august_tenth", "paris_majority_bonus", 1, "", "")
	state.home_evolved["hebertist"] = true
	state.home_evolved["royalist"] = true
	return _ret("八月十日起义：王宫区清除保王/立宪 %d 点，王室职权中止（王党本命进化），埃贝尔王宫区 +2、本命进化，本局巴黎多数奖永久 +1" % n)

static func mid_price_cap_v3(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "hebertist", 2)
	_place_influence(state, "paris_commune", "hebertist", 1)
	_add_pop(state, state.ruling, -1)
	return _ret("逼立最高限价令：埃贝尔 +2 民心、市政区 +1；当权派 -1 民心")

static func mid_women_petition(state, _params, ctx) -> Dictionary:
	if state.get_popularity(state.ruling) > 0:
		_add_pop(state, state.ruling, -1)
	else:
		_remove_spread(state, state.ruling, 1, true)
	return _place_choice(state, "hebertist", Array(state.DISTRICTS.keys()), 2, 1, ctx,
		"红帽女公民纠察：当权派受挫，埃贝尔街头扩张")

static func mid_varren_flight(state, _params, _ctx) -> Dictionary:
	var r1 := _remove_spread(state, "royalist", 2)
	var r2 := _remove_spread(state, "constitutionalist", 2)
	for f in ["girondin", "jacobin", "hebertist"]:
		var pick := _pick_best_place_area(state, f, Array(state.DISTRICTS.keys()))
		_place_influence(state, pick, f, 1)
	return _ret("国王出逃瓦伦被截：王党 -%d、立宪 -%d；吉伦特/雅各宾/埃贝尔在巴黎各 +1" % [r1, r2])

static func mid_valmy(state, _params, _ctx) -> Dictionary:
	if state.war.get("at_war", false):
		Factions.add_modifier(state, "mid_valmy", "war_battle", 3, "all")
		return _ret("瓦尔密大捷：本波法军战力 +3！")
	state.national_strength_mod += 2
	return _ret("瓦尔密备战高涨：国力修正 +2")

static func mid_september_massacres(state, _params, _ctx) -> Dictionary:
	state.interference = clampi(state.interference + 1, 0, 8)
	state.add_terror(1)
	var total := 0
	for f in ["royalist", "constitutionalist", "girondin"]:
		total += _remove_spread(state, f, 1, true)
	return _ret("九月监狱屠杀：干涉 +1、恐怖轨 +1，温和与保王各派在巴黎共失去 %d 点" % total)

# ---- LATE ----
static func late_louis17_royalists(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "royalist", 2)
	Factions.add_modifier(state, "late_louis17_royalists", "royalist_restoration", 2, "royalist", "")
	var g: int = state.award_milestone_vp("royalist", 1)
	return _ret("维罗纳宣言：王党 +2 民心、+%d VP，复辟政变判定永久 +2" % g)

static func late_white_terror_list(state, _params, ctx) -> Dictionary:
	var removed := 0
	for area in ["west", "center", "southeast"]:
		while removed < 2 and not _hit_strongest_opponent(state, area, "royalist").is_empty():
			removed += 1
	return _place_choice(state, "royalist", ["west", "center", "southeast"], 1, 1, ctx,
		"白色恐怖清算：王党共移除 %d 点对手影响" % removed)

static func late_chouan_v3(state, _params, _ctx) -> Dictionary:
	_place_influence(state, "west", "royalist", 2)
	state.national_strength_mod -= 1
	var g := 0
	if AreaControl.control_of(state, "west") == "royalist":
		g = state.award_milestone_vp("royalist", 1)
	return _ret("舒昂党夜袭粮道：王党西部 +2、国力 -1%s" % (("、获 +%d VP" % g) if g > 0 else ""))

static func late_plain_turns_v3(state, _params, _ctx) -> Dictionary:
	Factions.add_modifier(state, "late_plain_turns", "virtual_seats", 4, "constitutionalist", "", "turn")
	_add_pop(state, "constitutionalist", 1)
	var g: int = state.award_milestone_vp("constitutionalist", 2)
	return _ret("平原派集体转向：立宪本回合虚拟票 +4、民心 +1、获宪政里程碑 +%d VP" % g)

static func late_thermidor_connection(state, _params, ctx) -> Dictionary:
	Factions.add_modifier(state, "late_thermidor_connection", "debate", -2, state.ruling, "", "next_round")
	return _place_choice(state, "constitutionalist", Array(state.DISTRICTS.keys()), 1, 1, ctx,
		"热月密约：%s从现在到下回合末辩论 -2，立宪抽 1 牌" % _fname(state, state.ruling), [{"type": "draw", "faction": "constitutionalist", "n": 1}])

static func late_guard_remnant_v3(state, _params, ctx) -> Dictionary:
	var districts := Array(state.DISTRICTS.keys())
	if _is_interactive(ctx):
		return _ret("温和区国民自卫军重整（请选择部署 +2 与护盾的巴黎区）", [{
			"type": "pick_area_shield",
			"faction": "constitutionalist",
			"areas": districts,
			"n": 2,
			"prompt": "请选择放置 +2 立宪影响并立起【秩序护盾】的巴黎区",
		}])
	var pick := _pick_best_place_area(state, "constitutionalist", districts)
	_place_influence(state, pick, "constitutionalist", 2)
	state.paris_shield = pick
	return _ret("自卫军重整：立宪在 %s +2 并立起【秩序护盾】" % _aname(state, pick))

static func late_deputy_letters_v3(state, _params, ctx) -> Dictionary:
	_add_pop(state, "constitutionalist", 2)
	return _place_choice(state, "constitutionalist", Array(state.REGIONS.keys()), 1, 1, ctx,
		"七十三名抗议议员声望：立宪 +2 民心")

static func late_girondin_return_v3(state, _params, ctx) -> Dictionary:
	_add_pop(state, "girondin", 2)
	var g: int = state.award_milestone_vp("girondin", 2)
	return _place_choice(state, "girondin", _all_areas(state), 2, 1, ctx,
		"幸存吉伦特议员复归：吉伦特 +2 民心、+%d VP" % g)

static func late_provincial_resistance_v3(state, _params, _ctx) -> Dictionary:
	_place_influence(state, "southwest", "girondin", 1)
	_place_influence(state, "southeast", "girondin", 1)
	state.federalist_autonomy = true
	return _ret("外省反集权暗流：吉伦特西南/东南各 +1，开启本回合【联邦自治】")

static func late_roland_v3(state, _params, _ctx) -> Dictionary:
	_add_pop(state, "girondin", 2)
	_add_pop(state, state.ruling, -1)
	return _ret("罗兰夫人遗言：吉伦特 +2 民心、抽 1 牌；当权派 -1 民心", [{"type": "draw", "faction": "girondin", "n": 1}])

static func late_bordeaux_v3(state, _params, ctx) -> Dictionary:
	return _place_choice(state, "girondin", Array(state.REGIONS.keys()), 2, 1, ctx,
		"波尔多地下议会网：吉伦特摸 1 牌并外省增援", [{"type": "draw", "faction": "girondin", "n": 1}])

static func late_terror_v3(state, _params, ctx) -> Dictionary:
	state.add_terror(1)
	var g: int = state.award_milestone_vp("jacobin", 1)
	var others: Array = []
	for f in state.FACTION_IDS:
		if f != "jacobin":
			others.append(f)
	if _is_interactive(ctx):
		return _ret("恐怖提上议事日程：恐怖轨 +1（%d/5）、雅各宾 +%d VP（请选择清洗的对手）" % [state.terror, g], [{
			"type": "pick_opponent_purge",
			"faction": "jacobin",
			"factions": others,
			"n": 3,
			"prompt": "请选择要移除 3 点影响的对手",
		}])
	var victim := _richest_opponent(state, "jacobin", false)
	var r := _remove_spread(state, victim, 3)
	return _ret("恐怖提上议事日程：恐怖轨升至 %d/5，清洗 %s %d 点影响，雅各宾 +%d VP" % [state.terror, _fname(state, victim), r, g])

static func late_girondin_purge(state, _params, ctx) -> Dictionary:
	state.add_terror(1)
	var n := _remove_spread(state, "girondin", 3)
	var g: int = state.award_milestone_vp("jacobin", 2)
	var dec := []
	if (state.hands.get("girondin", []) as Array).size() > 0:
		dec.append({"type": "discard", "faction": "girondin", "n": 1})
	return _place_choice(state, "jacobin", _all_areas(state), 2, 1, ctx,
		"五卅一清洗吉伦特：恐怖轨 +1，吉伦特 -%d 影响并弃 1 牌，雅各宾 +%d VP" % [n, g], dec)

static func late_hebertist_arrest(state, _params, _ctx) -> Dictionary:
	state.add_terror(1)
	var n := _remove_spread(state, "hebertist", 2, true)
	_add_pop(state, "jacobin", 1)
	_place_influence(state, "paris_commune", "jacobin", 1)
	return _ret("逮捕埃贝尔派：恐怖轨 +1，埃贝尔巴黎 -%d，雅各宾 +1 民心、市政区 +1" % n)

static func late_prairial_law(state, _params, ctx) -> Dictionary:
	state.add_terror(2)
	var g: int = state.award_milestone_vp("jacobin", 2)
	var others: Array = []
	for f in state.FACTION_IDS:
		if f != "jacobin":
			others.append(f)
	if _is_interactive(ctx):
		return _ret("牧月二十二日大恐怖法令：恐怖轨 +2（%d/5）、雅各宾 +%d VP（请选择清算目标）" % [state.terror, g], [{
			"type": "pick_opponent_purge",
			"faction": "jacobin",
			"factions": others,
			"n": 2,
			"flip_token": true,
			"prompt": "请选择要封禁算子并移除 2 点影响的对手",
		}])
	var victim := _richest_opponent(state, "jacobin", false)
	for pid in state.FACTION_PERSONS.get(victim, []):
		if Factions.token_in_play(state, victim, pid) and not Factions.token_flipped(state, victim, pid):
			Factions.set_person_flipped(state, victim, pid, true)
			break
	var r := _remove_spread(state, victim, 2)
	return _ret("牧月大恐怖法令：恐怖轨升至 %d/5，清算 %s（-%d 影响），雅各宾 +%d VP" % [state.terror, _fname(state, victim), r, g])

static func late_duchesne_v3(state, _params, ctx) -> Dictionary:
	var g := 0
	if AreaControl.paris_majority_holder(state) == "hebertist":
		g = state.award_milestone_vp("hebertist", 1)
	return _place_choice(state, "hebertist", Array(state.DISTRICTS.keys()), 1, 2, ctx,
		"《杜歇老爹报》怒潮%s" % (("（获 +%d VP）" % g) if g > 0 else ""))

static func late_cult_of_reason(state, _params, ctx) -> Dictionary:
	_add_pop(state, "hebertist", 1)
	_add_pop(state, "jacobin", -1)
	_add_pop(state, "royalist", -1)
	return _place_choice(state, "hebertist", Array(state.DISTRICTS.keys()), 2, 1, ctx,
		"理性崇拜大典：埃贝尔 +1 民心，雅各宾与王党各 -1 民心")

static func late_rev_army_v3(state, _params, ctx) -> Dictionary:
	_place_influence(state, "paris_saint_antoine", "hebertist", 2)
	var g: int = state.award_milestone_vp("hebertist", 1)
	return _place_choice(state, "hebertist", ["north", "center"], 1, 1, ctx,
		"革命军下乡征粮：圣安托万区 +2、街头里程碑 +%d VP" % g)

static func late_levee_en_masse_v3(state, _params, ctx) -> Dictionary:
	state.national_strength_mod += 3
	var actor: String = state.ruling if state.ruling != "" else "jacobin"
	return _place_choice(state, actor, ["north", "east"], 1, 1, ctx,
		"卡诺全面动员令：国力修正 +3")

static func neutral_fleurus(state, _params, _ctx) -> Dictionary:
	if state.war.get("at_war", false):
		Factions.add_modifier(state, "neutral_fleurus", "war_battle", 3, "all")
		return _ret("弗勒吕斯决战与侦察气球：本波法军战力 +3！")
	state.national_strength_mod += 1
	var leader: String = state.defense_leader if state.defense_leader != "" else state.ruling
	var g: int = state.award_milestone_vp(leader, 2)
	return _ret("弗勒吕斯凯旋声威：国力 +1，%s 获 +%d VP" % [_fname(state, leader), g])
