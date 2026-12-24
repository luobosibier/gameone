extends RefCounted
## 阶段 12 / v3.0：全交互对局状态机（正式 UI 与 AI 的统一驱动层）。
##
## v3.0 核心升级：
##   * 双面进化【本命卡】每回合回手，与 4(5) 张时代手牌并列展示
##   * 严格执行「每派每回合限 1 次密谋」，并打通「密谋秘密资助科学院（免费研究 1 次 + 1 AP）」
##   * 主动方真交互选点（CHOOSE_TARGET）：事件/本命卡/人物能力/辩论胜者放点全部由玩家亲手选
##   * 议会支持：第 6 回合【热月政变表决】、辩论自选出战人物、当权派法令「抽 2 选 1 提案」
##   * 战争支持：当权派主动宣战、非王党资敌扣民心限制、推进轨=2 时王党【复辟政变】交互入口
##   * 回合末支持：玩家自选保留 1 张隔夜手牌跨回合蓄谋 + 阶段记分后检查声望压倒

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const CardData := preload("res://core/cards/card_data.gd")
const CardExecutor := preload("res://core/cards/card_executor.gd")
const CardEffects := preload("res://core/cards/card_effects.gd")
const ActionExecutor := preload("res://core/actions/action_executor.gd")
const ActionMenu := preload("res://core/actions/action_menu.gd")
const AreaControl := preload("res://core/area_control.gd")
const Factions := preload("res://core/factions.gd")
const Parliament := preload("res://core/parliament/parliament.gd")
const War := preload("res://core/war/war.gd")
const Academy := preload("res://core/academy/academy.gd")
const ScholarData := preload("res://core/academy/scholar_data.gd")
const Victory := preload("res://core/victory.gd")
const TurnEngine := preload("res://core/turn_engine.gd")
const Variants := preload("res://core/variants.gd")
const Persons := preload("res://core/persons.gd")

enum CardUse { AP, EVENT, PLOT, PLOT_RESEARCH }

const HAND_LIMIT := DeckManager.HARD_HAND_CAP
const PLAY_CAP := 8

# ---------- 对外状态 ----------
var chronicle := preload("res://core/chronicle.gd").new()
var state = null
var rng = null
var seed_value := 20260905
var player_count := 5
var ai_factions: Array = []
var pending: Dictionary = {}
var log_lines: Array = []
var over := false
var winner := ""
var victory_info: Dictionary = {}

# ---------- 内部流程 ----------
var _step := "SETUP"
var _news_left := 0
var _order: Array = []
var _order_idx := 0
var _passed: Dictionary = {}
var _plays: Dictionary = {}
var _usage: Dictionary = {}
var _cur := ""
var _cur_card := ""
var _cur_ap := 0
var _deferred_event := false
var _target_queue: Array = []
var _resume_step := "C_PICK"

var _seats: Dictionary = {}
var _thermidor_queue: Array = []
var _thermidor_votes: Dictionary = {}
var _debate_queue: Array = []
var _debate_idx := 0
var _cur_debate: Dictionary = {}
var _decree_candidates: Array = []
var _chosen_decree := ""
var _vote_queue: Array = []
var _votes: Dictionary = {}

var _support_queue: Array = []
var _supports: Dictionary = {}
var _sabotages: Dictionary = {}
var _no_resistance := false
var _keep_queue: Array = []

# =====================================================================
# 初始化
# =====================================================================
func setup(p_seed: int = 20260905, p_players: int = 5, slots: Dictionary = {}) -> void:
	chronicle.reset()
	seed_value = p_seed
	player_count = p_players
	rng = SeededRng.new()
	rng.setup(p_seed)
	state = GameStateScript.create_default()
	if slots.is_empty():
		Variants.setup(state, p_players)
	else:
		ai_factions = Variants.setup_custom(state, slots)
		player_count = Variants.player_count_of(state)
	Academy.setup(state, rng)
	DeckManager.initialize_decks(state, rng)
	log_lines = []
	over = false
	winner = ""
	victory_info = {}
	pending = {}
	_target_queue = []
	_deferred_event = false
	_step = "ROUND_START"
	var seats := "%d 人局" % p_players if slots.is_empty() else "%d 名玩家、%d 个 AI" % [player_count - ai_factions.size(), ai_factions.size()]
	_add_log("对局开始：%s / 种子 %d / 规则 v3.0（轻量化非对称版）" % [seats, p_seed], "")
	advance()

func is_over() -> bool:
	return over

func current_faction() -> String:
	return str(pending.get("faction", ""))

func _is_human_turn(faction: String) -> bool:
	return not (faction in ai_factions)

# =====================================================================
# 主循环
# =====================================================================
func advance() -> void:
	var guard := 0
	while pending.is_empty() and not over:
		guard += 1
		if guard > 20000:
			over = true
			_add_log("状态机保护：检测到步数超限，强制结束", "")
			break
		_step_once()

func choose(index: int) -> void:
	if pending.is_empty():
		return
	var opts: Array = pending.get("options", [])
	if index < 0 or index >= opts.size():
		return
	var opt: Dictionary = opts[index]
	var p := pending
	pending = {}
	_apply(p, opt)
	# 手选多个目标时，最后一次选择才完成整个事件。
	if _target_queue.is_empty():
		chronicle.finish(state)
	advance()

func _step_once() -> void:
	match _step:
		"ROUND_START": _step_round_start()
		"A": _step_a()
		"B": _step_b()
		"C_PICK": _step_c_pick()
		"C_USE": _step_c_use()
		"C_ACTION": _step_c_action()
		"C_FINISH":
			_after_card()
			_advance_order()
			_step = "C_PICK"
		"CHOOSE_TARGET": _step_choose_target()
		"D_SEATS": _step_d_seats()
		"D_THERMIDOR": _step_d_thermidor()
		"D_DEBATE": _step_d_debate()
		"D_PICK_DEBATER": _step_d_pick_debater()
		"D_REFUSE": _step_d_refuse()
		"D_DECREE_PICK": _step_d_decree_pick()
		"D_VOTE": _step_d_vote()
		"E": _step_e()
		"E_SUPPORT": _step_e_support()
		"E_RESTORATION": _step_e_restoration()
		"F_KEEP": _step_f_keep()
		"F_END": _step_f_end()
		_:
			over = true

# =====================================================================
# A–F 各阶段
# =====================================================================
func _step_round_start() -> void:
	if state.round > 6:
		_finish()
		return
	state.phase = "A"
	_news_left = 2
	_cur_card = ""
	_step = "A"

func _step_a() -> void:
	# 每次只结算一张，所有派别选完才翻下一张时事或进入补牌阶段。
	if _news_left > 0:
		_news_left -= 1
		var cid: String = DeckManager.draw_neutral(state, rng)
		if cid == "":
			return
		var card: Dictionary = CardData.all_cards().get(cid, {})
		chronicle.begin(state, cid, "", "时事")
		var res: Dictionary = CardExecutor.resolve_neutral(state, cid, state.ruling, rng, true)
		_add_log("时事【%s】：%s" % [str(card.get("name", cid)), str(res.get("log", ""))], "")
		_apply_decisions(res.get("decisions", []), state.ruling, "A")
		if _target_queue.is_empty():
			chronicle.finish(state)
		return
	state.phase = "B"
	_step = "B"

func _step_b() -> void:
	if state.round == 3:
		var added := DeckManager.inject_era(state, CardData.ERA_MID, rng)
		_add_log("历史推进（1792–93 共和国与叛乱）：%d 张中期事件卡混入主牌堆" % added, "")
	elif state.round == 5:
		var added2 := DeckManager.inject_era(state, CardData.ERA_LATE, rng)
		_add_log("历史推进（1793–94 恐怖与热月前夜）：%d 张晚期事件卡混入主牌堆" % added2, "")
	var prev_evolved := bool(state.home_evolved.get("constitutionalist", false))
	DeckManager.refresh_home_cards(state)
	if state.round == 4 and not prev_evolved:
		_add_log("时代剧变：五派【本命卡】全面翻面进化为后期形态！", "")
	DeckManager.draw_up_all(state, rng)
	_enforce_hand_limits()
	state.phase = "C"
	_begin_action_phase()

func _begin_action_phase() -> void:
	_usage = ActionExecutor.new_action_usage()
	_order = []
	var start: String = state.ruling
	var idx: int = state.FACTION_IDS.find(start)
	if idx < 0:
		idx = 0
	for i in state.FACTION_IDS.size():
		_order.append(state.FACTION_IDS[(idx + i) % state.FACTION_IDS.size()])
	_order_idx = 0
	_passed = {}
	_plays = {}
	for f in state.FACTION_IDS:
		if _is_done(f):
			_passed[f] = true
	_step = "C_PICK"

func _step_c_pick() -> void:
	if _all_passed():
		_end_action_phase()
		return
	var f := _current_active()
	if f == "":
		_end_action_phase()
		return
	_cur = f
	var cards := hand_cards(f)
	var opts: Array = []
	for card in cards:
		var cid := str(card.get("id", ""))
		opts.append({
			"label": "%s（%d AP）" % [str(card.get("name", cid)), int(card.get("ap", 0))],
			"value": {"card": cid},
			"type": "play_card",
			"card": cid,
		})
	opts.append({"label": "结束本轮行动（PASS，余牌入回合末择一蓄谋）", "value": {"pass": true}, "type": "pass"})
	var home_tag := "含本命卡 1 + " if bool(state.home_ready.get(f, false)) else ""
	_set_pending("pick_card", f, "%s：可用卡牌 %d 张（%s时代手牌 %d），选一张打出" % [
		_fname(f), cards.size(), home_tag, (state.hands.get(f, []) as Array).size()
	], opts)

func _step_c_use() -> void:
	var card: Dictionary = CardData.all_cards().get(_cur_card, {})
	var ap := int(card.get("ap", 0))
	var bonus_ap := Factions.query_modifiers(state, "first_ap_bonus", _cur)
	var total_ap := ap + bonus_ap
	var opts: Array = []

	if CardData.is_home(_cur_card):
		opts.append({"label": "★ 发动本命独门操作", "value": {"use": CardUse.EVENT}, "type": "use_event"})
		opts.append({"label": "作为行动点（%d AP）" % total_ap, "value": {"use": CardUse.AP}, "type": "use_ap"})
	else:
		var owner := CardExecutor.ap_event_owner(state, _cur, _cur_card)
		var warn := ""
		if owner != "":
			warn = "［须触发%s事件，可选先后］" % _fname(owner)
		var once_tag := "［★唯一历史事件·触发后移出本局］" if CardData.is_once(_cur_card) else ""
		opts.append({"label": "作为行动点（%d AP）%s" % [total_ap, warn], "value": {"use": CardUse.AP}, "type": "use_ap"})
		opts.append({"label": "作为历史事件结算%s" % once_tag, "value": {"use": CardUse.EVENT}, "type": "use_event"})
		# 严格每派每回合限 1 次密谋！
		if int(_usage.get("plot", {}).get(_cur, 0)) < 1:
			var plot_ap := 2 + Factions.query_modifiers(state, "plot_ap_bonus", _cur)
			opts.append({
				"label": "密谋·政治周转（+%d AP，不触发事件，本回合限 1 次）" % plot_ap,
				"value": {"use": CardUse.PLOT},
				"type": "use_plot",
			})
			var res_ap := 1 + Factions.query_modifiers(state, "plot_ap_bonus", _cur)
			for sid in Academy.active_scholars_of(state, _cur):
				opts.append({
					"label": "密谋·秘密资助【%s】（免费研究 1 次 +%d AP，不触发事件）" % [ScholarData.name_of(sid), res_ap],
					"value": {"use": CardUse.PLOT_RESEARCH, "scholar": sid},
					"type": "use_plot_research",
				})
	opts.append({"label": "← 返回重选手牌", "value": {"back": true}, "type": "back"})
	_set_pending("pick_use", _cur, "%s：如何打出【%s】？" % [_fname(_cur), str(card.get("name", _cur_card))], opts, str(card.get("text", "")))
	pending["card"] = _cur_card

const ORDER_REPLIES := {
	"early_bastille": ["让巴黎人自己做主！", "先让街头冷静一下。"],
	"early_human_rights": ["把宣言读给人民听！", "墨迹还没干呢。"],
	"mid_louis_trial": ["请公会作出裁决。", "辩护人还没说完。"],
	"mid_war_on_austria": ["擂响战鼓！", "给外交官一点时间。"],
	"mid_queen_trial": ["让法庭开庭吧。", "传唤下一位证人。"],
	"mid_republic_declared": ["共和国万岁！", "议程上还有一件事。"],
	"late_prairial_law": ["交给革命法庭吧。", "法案还得再读一遍。"],
}

func _choose_event_order(owner: String) -> void:
	var card: Dictionary = CardData.all_cards()[_cur_card]
	var ap := int(card.ap) + Factions.query_modifiers(state, "first_ap_bonus", _cur)
	var replies: Array = ORDER_REPLIES.get(_cur_card, ["让他们得偿所愿", "他们需要等待"])
	var opts := [
		{"label": replies[0], "value": {"defer": false},
		 "hint": "先由%s结算【%s】，再由%s使用 %d AP。" % [_fname(owner), card.name, _fname(_cur), ap]},
		{"label": replies[1], "value": {"defer": true},
		 "hint": "%s先使用 %d AP。点数用完或主动结束后，由%s按届时的局势结算【%s】。" % [_fname(_cur), ap, _fname(owner), card.name]},
	]
	_set_pending("event_order", _cur, "【%s】何时触发？" % card.name, opts, card.text)
	pending["card"] = _cur_card

func _step_c_action() -> void:
	if _cur_ap <= 0:
		_step = "C_FINISH"
		if _deferred_event:
			_deferred_event = false
			var owner := CardExecutor.get_faction(_cur_card)
			chronicle.begin(state, _cur_card, _cur, "行动后触发", true)
			var res := CardExecutor.play_event(state, _cur, _cur_card, rng, _is_human_turn(owner), true)
			_add_log("行动结束，触发【%s】：%s" % [CardData.all_cards()[_cur_card].name, res.log], _cur)
			_apply_decisions(res.decisions, owner, "C_FINISH")
			if _target_queue.is_empty():
				chronicle.finish(state)
		return
	var opts: Array = []
	for o in ActionMenu.options_for_ap(state, _cur, _usage, _cur_ap):
		opts.append(_action_option(o))

	# 派系专属主动技（0 AP，每回合限 1 次）
	if ActionExecutor.can_beg_foreign_aid(state, _cur, _usage):
		opts.append({
			"label": "派系主动【乞求外援】：弃 1 张手牌 → 干涉轨 +1（0 AP）",
			"value": {"faction_skill": "beg_aid"},
			"type": "faction_skill",
		})
	if ActionExecutor.can_street_agitate(state, _cur, _usage):
		for d in state.DISTRICTS.keys():
			if state.paris_shield == d:
				continue
			var has_opp := false
			for f in state.FACTION_IDS:
				if f != "hebertist" and state.influence_in(d, f) > 0:
					has_opp = true
					break
			if has_opp:
				opts.append({
					"label": "派系主动【街头骚动】%s：弃 2 牌驱逐对手 1 并 +1 己方（0 AP）" % _aname(d),
					"value": {"faction_skill": "street_agitate", "area": d},
					"type": "faction_skill",
					"area": d,
				})

	# 历史人物一次性能力（0 AP）
	for pid in Persons.available_tokens(state, _cur):
		var info: Dictionary = Factions.token_info(_cur, str(pid))
		opts.append({
			"label": "人物能力【%s】（0 AP，每局一次）：%s" % [str(info.get("name", pid)), str(info.get("ability", ""))],
			"value": {"ability": str(pid)},
			"type": "ability",
		})

	opts.append({"label": "结束本次行动（剩余 %d AP 作废）" % _cur_ap, "value": {"end": true}, "type": "end"})
	var reminder := "　·　结束后触发【%s】" % CardData.all_cards()[_cur_card].name if _deferred_event else ""
	_set_pending("action", _cur, "%s：剩余 %d AP%s" % [_fname(_cur), _cur_ap, reminder], opts)

# =====================================================================
# 真交互目标选择（CHOOSE_TARGET）
# =====================================================================
func _step_choose_target() -> void:
	if _target_queue.is_empty():
		_step = _resume_step
		return
	var req: Dictionary = _target_queue[0]
	var actor := str(req.get("faction", _cur))
	var chooser := str(req.get("chooser", actor))
	var rtype := str(req.get("type", ""))
	var prompt := str(req.get("prompt", "请选择目标"))
	var opts: Array = []

	match rtype:
		"pick_area_place", "pick_area_shield", "pick_area_commissar", "pick_area_convert", "pick_area_journee":
			var beneficiary := "己方" if actor == chooser else _fname(actor)
			for raw in req.get("areas", []):
				var a := str(raw)
				var own_n: int = state.influence_in(a, actor)
				var ctrl := AreaControl.control_of(state, a)
				var ctrl_txt := ("控制：" + _fname(ctrl)) if ctrl != "" else "争夺中"
				opts.append({
					"label": "%s（%s %d ｜ %s）" % [_aname(a), beneficiary, own_n, ctrl_txt],
					"value": {"target_area": a},
					"type": rtype,
					"area": a,
				})
		"pick_opponent_purge", "pick_opponent_discard", "pick_faction_deal":
			for raw_f in req.get("factions", []):
				var tf := str(raw_f)
				opts.append({
					"label": "%s（VP %d ｜ 民心 %d ｜ 手牌 %d）" % [_fname(tf), state.get_vp(tf), state.get_popularity(tf), (state.hands.get(tf, []) as Array).size()],
					"value": {"target_faction": tf},
					"type": rtype,
				})
		"pick_branch":
			var branches: Array = req.get("branches", [])
			for i in range(branches.size()):
				var br: Dictionary = branches[i]
				opts.append({
					"label": str(br.get("label", "选项 %d" % (i + 1))),
					"value": {"branch": br},
					"type": "pick_branch",
					"area": str(br.get("area", "")),
				})

	if opts.is_empty():
		_target_queue.pop_front()
		if _target_queue.is_empty():
			chronicle.finish(state)
		return
	var detail := ""
	if _resume_step in ["C_ACTION", "C_FINISH"] and chooser != _cur:
		var card: Dictionary = CardData.all_cards()[_cur_card]
		prompt = "%s打出【%s】· %s" % [_fname(_cur), card.name, prompt]
		detail = card.text
	_set_pending("choose_target", chooser, "%s：%s" % [_fname(chooser), prompt], opts, detail)

# =====================================================================
# D 议会阶段（含热月政变表决 + 选人辩论 + 法令抽 2 选 1）
# =====================================================================
func _end_action_phase() -> void:
	state.phase = "D"
	_step = "D_SEATS"

func _step_d_seats() -> void:
	_seats = Parliament.allocate_seats(state)
	Factions.reset_debated(state)
	var parts := []
	for f in state.FACTION_IDS:
		parts.append("%s %d票" % [_fname(f), int(_seats.get(f, 0))])

	if Parliament.should_run_thermidor(state):
		_add_log("国民议会票池：%s ｜ 现任当权派：%s" % [" / ".join(parts), _fname(state.ruling)], "")
		_thermidor_queue = []
		_thermidor_votes = {}
		for f in state.FACTION_IDS:
			if f != state.ruling:
				_thermidor_queue.append(f)
		_add_log("⚠ 恐怖轨已达 %d/5！热月九日危机爆发，议会全体非当权派向现任当权派【%s】发起【热月政变表决】！" % [state.terror, _fname(state.ruling)], "")
		_step = "D_THERMIDOR"
		return

	var new_ruling: String = Parliament.ruling_faction(state, _seats)
	state.ruling = new_ruling
	if state.war.get("at_war", false):
		state.defense_leader = new_ruling
	_add_log("国民议会票池：%s ｜ 当权派：%s" % [" / ".join(parts), _fname(new_ruling)], "")

	_debate_queue = Parliament.challenge_order(state, _seats)
	_debate_idx = 0
	_step = "D_DEBATE"

func _step_d_thermidor() -> void:
	if _thermidor_queue.is_empty():
		chronicle.begin(state, "thermidor", state.ruling, "政变表决")
		var tres: Dictionary = Parliament.resolve_thermidor_vote(state, _seats, _thermidor_votes)
		_add_log(str(tres.get("log", "")), state.ruling)
		chronicle.finish(state, "当权派被推翻" if tres.get("overthrown", false) else "弹劾失败")
		_seats = Parliament.allocate_seats(state)
		_debate_queue = Parliament.challenge_order(state, _seats)
		_debate_idx = 0
		_step = "D_DEBATE"
		return
	_cur = str(_thermidor_queue[0])
	var w: int = int(_seats.get(_cur, 0)) * (2 if _cur == "constitutionalist" else 1)
	var plain_note := "（立宪平原派票效翻倍！）" if _cur == "constitutionalist" else ""
	_set_pending("thermidor_vote", _cur, "%s：热月九日政变表决！是否联合推翻现任当权派【%s】？" % [_fname(_cur), _fname(state.ruling)], [
		{"label": "赞成推翻独裁者（投入 %d 票%s；成功则当权派 -3 VP/-1 民心且首将退场，倒戈派各 +1 VP）" % [w, plain_note], "value": {"yes": true}, "type": "yes"},
		{"label": "反对政变（维持 %s 执政；弹劾失败则当权派 +2 VP）" % _fname(state.ruling), "value": {"yes": false}, "type": "no"},
	], "当前当权派【%s】执政票：%d 票 ｜ 恐怖轨：%d/5" % [_fname(state.ruling), int(_seats.get(state.ruling, 0)), state.terror])

func _step_d_debate() -> void:
	if _debate_idx >= _debate_queue.size():
		_step = "D_DECREE_PICK"
		return
	_cur = str(_debate_queue[_debate_idx])
	if Parliament.available_debaters(state, _cur).is_empty():
		_debate_idx += 1
		return
	var opts: Array = []
	for opp in state.FACTION_IDS:
		if opp == _cur:
			continue
		for area in _candidate_areas(_cur):
			if state.influence_in(str(area), str(opp)) > 0:
				opts.append({
					"label": "挑战 %s（议题：%s）" % [_fname(str(opp)), _aname(str(area))],
					"value": {"opp": str(opp), "area": str(area)},
					"type": "debate",
					"area": str(area),
				})
	opts.append({"label": "放弃本次辩论挑战", "value": {"skip": true}, "type": "skip"})
	_set_pending("debate", _cur, "%s：议会辩论挑战权（票少者优先发难）" % _fname(_cur), opts)

func _step_d_pick_debater() -> void:
	var challenger := str(_cur_debate.get("challenger", ""))
	var avail := Parliament.available_debaters(state, challenger)
	if avail.size() <= 1:
		_cur_debate["c_token"] = str(avail[0]) if avail.size() == 1 else ""
		_step = "D_REFUSE"
		return
	var opts: Array = []
	for pid in avail:
		var info: Dictionary = Factions.token_info(challenger, str(pid))
		opts.append({
			"label": "派【%s】登台（辩才 %d）" % [str(info.get("name", pid)), int(info.get("eloquence", 0))],
			"value": {"token": str(pid)},
			"type": "pick_debater",
		})
	opts.append({"label": "← 返回重选辩论目标", "value": {"back": true}, "type": "back"})
	_set_pending("pick_debater", challenger, "%s：选择登台主辩的历史人物" % _fname(challenger), opts)

func _step_d_refuse() -> void:
	var defender := str(_cur_debate.get("defender", ""))
	var challenger := str(_cur_debate.get("challenger", ""))
	var area := str(_cur_debate.get("area", ""))
	var avail := Parliament.available_debaters(state, defender)
	var opts: Array = []
	for pid in avail:
		var info: Dictionary = Factions.token_info(defender, str(pid))
		opts.append({
			"label": "应战：派【%s】迎辩（辩才 %d）" % [str(info.get("name", pid)), int(info.get("eloquence", 0))],
			"value": {"refuse": false, "token": str(pid)},
			"type": "accept",
		})
	opts.append({"label": "拒绝应战（避战，令 %s +1 民心）" % _fname(challenger), "value": {"refuse": true}, "type": "refuse"})
	_set_pending("refuse", defender, "%s 就【%s】向你发起议会辩论，如何应对？" % [_fname(challenger), _aname(area)], opts)

func _step_d_decree_pick() -> void:
	_decree_candidates = DeckManager.peek_decrees(state, rng, 2)
	if _decree_candidates.is_empty():
		_add_log("法令堆已空，本轮无法令表决", "")
		state.phase = "E"
		_step = "E"
		return
	if _decree_candidates.size() == 1:
		_chosen_decree = str(_decree_candidates[0])
		_begin_decree_vote()
		return
	var opts: Array = []
	for cid in _decree_candidates:
		var card: Dictionary = CardData.all_cards().get(str(cid), {})
		opts.append({
			"label": "提案【%s】：%s" % [str(card.get("name", cid)), str(card.get("text", ""))],
			"value": {"decree": str(cid)},
			"type": "decree_pick",
			"card": str(cid),
		})
	_set_pending("decree_pick", state.ruling, "%s（当权派）：抽 2 选 1，选择提交国民议会表决的法令" % _fname(state.ruling), opts)

func _begin_decree_vote() -> void:
	var card: Dictionary = CardData.all_cards().get(_chosen_decree, {})
	_add_log("%s 提案法令：【%s】（%s）" % [_fname(state.ruling), str(card.get("name", _chosen_decree)), str(card.get("text", ""))], state.ruling)
	_vote_queue = state.FACTION_IDS.duplicate()
	_votes = {}
	_step = "D_VOTE"

func _step_d_vote() -> void:
	if _vote_queue.is_empty():
		chronicle.begin(state, _chosen_decree, state.ruling, "法令表决")
		var res: Dictionary = Parliament.run_decree_vote(state, _seats, rng, _votes, _chosen_decree)
		var card: Dictionary = CardData.all_cards().get(_chosen_decree, {})
		var txt := "法令【%s】表决：赞成 %d 票 / 反对 %d 票 → " % [
			str(card.get("name", _chosen_decree)), int(res.get("yes_seats", 0)), int(res.get("no_seats", 0))
		]
		if res.get("vetoed", false):
			txt += "被【王室否决权】作废！（干涉 +1，王党 +%d VP）" % int(res.get("royal_vp", 0))
		elif res.get("passed", false):
			txt += "通过！（%s）" % str(res.get("log", ""))
		else:
			txt += "否决！（当权派 -1 民心，王党 +%d VP）" % int(res.get("royal_vp", 0))
		_add_log(txt, "")
		_enforce_hand_limits()
		var verdict := "王室否决" if res.get("vetoed", false) else ("通过" if res.get("passed", false) else "未通过")
		chronicle.finish(state, "%s　赞成 %d 票 / 反对 %d 票" % [verdict, res.get("yes_seats", 0), res.get("no_seats", 0)])
		state.phase = "E"
		_step = "E"
		return
	_cur = str(_vote_queue[0])
	var card2: Dictionary = CardData.all_cards().get(_chosen_decree, {})
	var my_votes := int(_seats.get(_cur, 0))
	_set_pending("decree_vote", _cur, "%s（握有 %d 票）：对法令【%s】投赞成还是反对？" % [
		_fname(_cur), my_votes, str(card2.get("name", _chosen_decree))
	], [
		{"label": "赞成（投入 %d 票）" % my_votes, "value": {"yes": true}, "type": "yes"},
		{"label": "反对（投入 %d 票）" % my_votes, "value": {"yes": false}, "type": "no"},
	], "法令效果：" + str(card2.get("text", "")))

# =====================================================================
# E 战争阶段（含主动宣战 + 资敌民心校验 + 王党复辟政变）
# =====================================================================
func _step_e() -> void:
	if not state.war.get("at_war", false):
		if state.round < 3:
			_add_log("外交阴云（1789–91）：反法同盟尚在酝酿（当前干涉 %d/8，第 3 回合 1792 年起进入开战判定）" % state.interference, "")
			_begin_phase_f()
			return
		if War.can_declare_war_actively(state):
			var th := War._war_threshold(state)
			_set_pending("war_declare", state.ruling, "%s（当权派）：是否主动向反法同盟宣战？" % _fname(state.ruling), [
				{"label": "进行例行开战判定（掷 2d6 ≤ 阈值 %d 则开战）" % th, "value": {"declare": false}, "type": "routine"},
				{"label": "⚔ 主动宣战！（立即开战并任国防领袖%s）" % ("，吉伦特获 +2 VP" if state.ruling == "girondin" else ""), "value": {"declare": true}, "type": "declare"},
			], "当前法国有效国力：%d ｜ 首波普鲁士军强度：%d" % [War.national_strength(state), War.wave_strength(state, 0)])
			return
		_run_routine_war_check()
		return
	_begin_war_support()

func _run_routine_war_check() -> void:
	chronicle.begin(state, "declaration", state.ruling, "开战判定")
	var det: Dictionary = War.determine_war_start(state, rng)
	if det.get("started", false):
		chronicle.finish(state)
	else:
		chronicle.cancel()
	if det.get("roll", null) != null:
		_add_log("开战判定：2d6=%d vs 阈值 %d → %s" % [int(det.get("roll", 0)), int(det.get("threshold", 0)), "战争爆发！" if det.get("started", false) else "暂未开战"], "")
	else:
		_add_log(str(det.get("log", "")), "")
	if not det.get("started", false):
		_begin_phase_f()
		return
	_begin_war_support()

func _begin_war_support() -> void:
	_supports = {}
	_sabotages = {}
	_no_resistance = false
	_support_queue = state.FACTION_IDS.duplicate()
	_step = "E_SUPPORT"

func _step_e_support() -> void:
	if _support_queue.is_empty():
		chronicle.begin(state, "battle", state.defense_leader, "前线战报")
		var res: Dictionary = War.resolve_wave(state, rng, _supports, _sabotages, _no_resistance)
		_add_log("战争第 %d 波：法军 %d vs 反法同盟 %d → %s" % [
			int(res.get("wave", 0)) + 1,
			int(res.get("france_total", 0)),
			int(res.get("enemy_total", 0)),
			str(res.get("log", "")),
		], "")
		var report := "宣布不抵抗，法军战败" if _no_resistance else "法军 %d　联军 %d" % [res.get("france_total", 0), res.get("enemy_total", 0)]
		if not _no_resistance:
			report += "　法国获胜" if int(res.get("france_total",0)) >= int(res.get("enemy_total",0)) else "法国战败"
		chronicle.finish(state, report)
		if str(res.get("victory", "")) != "":
			winner = str(res.get("winner", ""))
			victory_info = {"winner": winner, "reason": str(res.get("victory", "")), "scores": Victory.final_scores(state)}
			over = true
			return
		if bool(res.get("can_restoration_coup", false)):
			_step = "E_RESTORATION"
			return
		_begin_phase_f()
		return

	_cur = str(_support_queue[0])
	var wave_idx := clampi(int(state.war.get("fought", 0)), 0, 2)
	var free_note := "（沙普旗语电报已自动提供 +1 免费支援）" if Factions.query_modifiers(state, "free_support", _cur) > 0 else ""
	var monge_bonus := 2 if Factions.query_modifiers(state, "support_cap", _cur) > 0 else 0
	var opts: Array = [{"label": "不出牌参与本波%s" % free_note, "value": {"none": true}, "type": "none"}]
	var hand: Array = state.hands.get(_cur, [])
	var can_sabotage: bool = (_cur == "royalist") or (int(state.get_popularity(_cur)) >= 1)

	for cid in hand:
		var card: Dictionary = CardData.all_cards().get(str(cid), {})
		var ap := int(card.get("ap", 0))
		var m_txt := (" + 蒙日%d" % monge_bonus) if monge_bonus > 0 else ""
		opts.append({
			"label": "支援法国：弃【%s】（法军 +%d%s）" % [str(card.get("name", cid)), ap, m_txt],
			"value": {"support": str(cid), "value": ap},
			"type": "support",
			"card": str(cid),
		})
		if can_sabotage:
			var pen_txt := "" if _cur == "royalist" else "，通敌代价：民心 -1"
			opts.append({
				"label": "暗中资敌：弃【%s】（联军 +%d%s）" % [str(card.get("name", cid)), ap, pen_txt],
				"value": {"sabotage": str(cid), "value": ap},
				"type": "sabotage",
				"card": str(cid),
			})
	if _cur == state.defense_leader:
		opts.append({
			"label": "宣布【不抵抗】（直接判负下台，推进轨 +1、自身民心 -1）",
			"value": {"no_resistance": true},
			"type": "no_resistance",
		})
	var eff_enemy := War.wave_strength(state, wave_idx)
	var escal_note := ""
	if int(state.war.get("current_wave", 0)) >= 2:
		eff_enemy += 5
		escal_note = "（含联军决战合围 +5）"
	_set_pending("war_support", _cur, "%s：第 %d 波决战（当前国力 %d vs 联军基础 %d%s），是否投入手牌？" % [
		_fname(_cur), wave_idx + 1, War.national_strength(state, _supports), eff_enemy, escal_note
	], opts)

func _step_e_restoration() -> void:
	var mod := Factions.query_modifiers(state, "royalist_restoration", "royalist")
	_set_pending("restoration_coup", "royalist", "王党：联军已推进至巴黎城下（2/3）！是否发动【波旁复辟政变】？", [
		{"label": "👑 立即发动复辟政变！（掷 2d6 + %d ≥ 11 即刻获胜！）" % (2 + mod), "value": {"coup": true}, "type": "coup"},
		{"label": "暂隐待机（不发动）", "value": {"coup": false}, "type": "skip"},
	])

# =====================================================================
# F 回合末阶段（隔夜留 1 牌 + 记分 + 声望压倒即胜）
# =====================================================================
func _begin_phase_f() -> void:
	state.phase = "F"
	_keep_queue = []
	if state.round < 6:
		for f in state.FACTION_IDS:
			var h: Array = state.hands.get(f, [])
			if h.size() > 1:
				if _is_human_turn(f):
					_keep_queue.append(f)
				else:
					DeckManager.trim_overnight_hand(state, f)
	_step = "F_KEEP" if not _keep_queue.is_empty() else "F_END"

func _step_f_keep() -> void:
	if _keep_queue.is_empty():
		_step = "F_END"
		return
	_cur = str(_keep_queue[0])
	var hand: Array = state.hands.get(_cur, [])
	if hand.size() <= 1:
		_keep_queue.pop_front()
		return
	var opts: Array = []
	for cid in hand:
		var card: Dictionary = CardData.all_cards().get(str(cid), {})
		opts.append({
			"label": "保留【%s】（%d AP · %s）" % [str(card.get("name", cid)), int(card.get("ap", 0)), str(card.get("text", ""))],
			"value": {"keep": str(cid)},
			"type": "keep",
			"card": str(cid),
		})
	_set_pending("keep_card", _cur, "%s：回合结束，请选择保留 1 张手牌跨回合蓄谋（其余弃入牌堆）" % _fname(_cur), opts)

func _step_f_end() -> void:
	for f in state.FACTION_IDS:
		if state.round < 6:
			DeckManager.trim_overnight_hand(state, f)
	if Factions.query_modifiers(state, "decree_pop_ruling") > 0 and state.ruling != "":
		var cap := Factions.popularity_cap(state, state.ruling)
		state.popularity[state.ruling] = clampi(state.get_popularity(state.ruling) + 1, 0, cap)
	if state.round >= 2:
		state.interference = clampi(state.interference + 1, 0, 8)
	if state.round == 2 or state.round == 4 or state.round == 6:
		TurnEngine._score(state)
		var parts := []
		for f in state.FACTION_IDS:
			parts.append("%s %d" % [_fname(f), state.get_vp(f)])
		_add_log("★ 第 %d 回合记分结算：%s" % [state.round, " / ".join(parts)], "")
		if state.round == 2 or state.round == 4:
			var land := Victory.prestige_landslide_winner(state)
			if str(land.get("winner", "")) != "":
				winner = str(land.get("winner", ""))
				victory_info = land
				over = true
				_add_log("游戏结束：%s 达成【声望压倒性胜利】（%d VP）！" % [_fname(winner), int(land.get("score", 0))], winner)
				return
	TurnEngine._clear_turn_modifiers(state)
	state.reset_turn_flags()
	state.round += 1
	_step = "ROUND_START"

func _finish() -> void:
	var info: Dictionary = Victory.endgame_summary(state, rng)
	victory_info = info
	winner = str(info.get("winner", ""))
	over = true
	_add_log("游戏结束：%s 获胜（%s）" % [_fname(winner), str(info.get("reason", ""))], winner)

# =====================================================================
# 决策提交（_apply）
# =====================================================================
func _apply(p: Dictionary, opt: Dictionary) -> void:
	var kind := str(p.get("kind", ""))
	var v: Dictionary = opt.get("value", {})
	match kind:
		"pick_card":
			if v.has("pass"):
				_passed[_cur] = true
				_advance_order()
				_step = "C_PICK"
			else:
				_cur_card = str(v.get("card", ""))
				_step = "C_USE"

		"pick_use":
			var owner := CardExecutor.ap_event_owner(state, _cur, _cur_card)
			if v.has("back"):
				_cur_card = ""
				_step = "C_PICK"
			elif v.use == CardUse.AP and _is_human_turn(_cur) and owner != "":
				_choose_event_order(owner)
			else:
				_play_card(int(v.get("use", CardUse.AP)), str(v.get("scholar", "")))

		"event_order":
			_play_card(CardUse.AP, "", v.defer)

		"action":
			_do_action(v)

		"choose_target":
			_resolve_target_choice(v)

		"thermidor_vote":
			_thermidor_votes[_cur] = bool(v.get("yes", true))
			_thermidor_queue.pop_front()
			_step = "D_THERMIDOR"

		"debate":
			if v.has("skip"):
				_debate_idx += 1
				_step = "D_DEBATE"
			else:
				_cur_debate = {"challenger": _cur, "defender": str(v.get("opp", "")), "area": str(v.get("area", ""))}
				_step = "D_PICK_DEBATER"

		"pick_debater":
			if v.has("back"):
				_cur_debate = {}
				_step = "D_DEBATE"
			else:
				_cur_debate["c_token"] = str(v.get("token", ""))
				_step = "D_REFUSE"

		"refuse":
			var challenger := str(_cur_debate.get("challenger", ""))
			chronicle.begin(state, "debate", challenger, "议会辩论")
			var defender := str(_cur_debate.get("defender", ""))
			var area := str(_cur_debate.get("area", ""))
			var c_tok := str(_cur_debate.get("c_token", ""))
			var d_tok := str(v.get("token", ""))
			if bool(v.get("refuse", false)):
				chronicle.describe(_fname(defender) + " 拒绝应战")
				Parliament._add_popularity(state, challenger, 1)
				_add_log("议会辩论：%s 避战，%s +1 民心" % [_fname(defender), _fname(challenger)], challenger)
				_debate_idx += 1
				_step = "D_DEBATE"
			else:
				var human_win_choice := false
				var res: Dictionary = Parliament._resolve_debate(state, challenger, defender, area, _seats, rng, true, c_tok, d_tok, true)
				if res.get("ok", false):
					var w := str(res.get("winner", ""))
					chronicle.describe("%s %d 对 %s %d　%s" % [_fname(challenger), res.get("c_total",0), _fname(defender), res.get("d_total",0), _fname(w) + "胜" if w != "" else "平局"])
					var vp_note := ("，%s获 +%d VP" % [_fname(w), int(res.get("vp_gained", 0))]) if int(res.get("vp_gained", 0)) > 0 else ""
					_add_log("议会辩论 %s vs %s @%s：%d vs %d → %s%s" % [
						_fname(challenger), _fname(defender), _aname(area),
						int(res.get("c_total", 0)), int(res.get("d_total", 0)),
						("胜者 " + _fname(w)) if w != "" else "平局无果",
						vp_note,
					], w if w != "" else challenger)
					if w != "":
						if _is_human_turn(w):
							human_win_choice = true
							_target_queue.append({
								"type": "pick_area_place",
								"faction": w,
								"areas": CardEffects._all_areas(state),
								"n": 1,
								"prompt": "辩论获胜！请选择在任意区域放置 +1 影响",
							})
						else:
							var best_a := CardEffects._pick_best_place_area(state, w, CardEffects._all_areas(state))
							Parliament._place_influence_ignore_cap(state, best_a, w)
				else:
					_add_log("辩论取消：%s" % str(res.get("log", "")), challenger)
				_debate_idx += 1
				if human_win_choice:
					_resume_step = "D_DEBATE"
					_step = "CHOOSE_TARGET"
				else:
					_step = "D_DEBATE"

		"decree_pick":
			_chosen_decree = str(v.get("decree", ""))
			for cid in _decree_candidates:
				if str(cid) != _chosen_decree:
					state.decree_discard.append(str(cid))
			_begin_decree_vote()

		"decree_vote":
			_votes[_cur] = bool(v.get("yes", true))
			_vote_queue.pop_front()
			_step = "D_VOTE"

		"war_declare":
			if bool(v.get("declare", false)):
				chronicle.begin(state, "declaration", state.ruling, "主动宣战")
				var dres := War.declare_war_actively(state)
				_add_log(str(dres.get("log", "")), state.ruling)
				_begin_war_support()
			else:
				_run_routine_war_check()

		"war_support":
			if v.has("no_resistance"):
				_no_resistance = true
				_add_log("%s 宣布不抵抗！" % _fname(_cur), _cur)
			elif v.has("support"):
				_supports[_cur] = int(v.get("value", 0))
				DeckManager.discard_hand_card(state, _cur, str(v.support))
			elif v.has("sabotage"):
				_sabotages[_cur] = int(v.get("value", 0))
				DeckManager.discard_hand_card(state, _cur, str(v.sabotage))
				if _cur != "royalist":
					state.popularity[_cur] = maxi(0, state.get_popularity(_cur) - 1)
			_support_queue.pop_front()
			_step = "E_SUPPORT"

		"restoration_coup":
			if bool(v.get("coup", false)):
				chronicle.begin(state, "restoration", "royalist", "复辟政变")
				var rc := War.restoration_coup(state, rng)
				chronicle.finish(state, str(rc.get("log", "")))
				_add_log(str(rc.get("log", "")), "royalist")
				if str(rc.get("victory", "")) != "":
					winner = "royalist"
					victory_info = {"winner": "royalist", "reason": "bourbon_restoration", "scores": Victory.final_scores(state)}
					over = true
					return
			_begin_phase_f()

		"keep_card":
			var keep_id := str(v.get("keep", ""))
			DeckManager.trim_overnight_hand(state, _cur, keep_id)
			_keep_queue.pop_front()
			_step = "F_KEEP" if not _keep_queue.is_empty() else "F_END"

# =====================================================================
# 行动与交互目标执行细节
# =====================================================================
func _play_card(use: int, scholar_id := "", defer_event := false) -> void:
	_plays[_cur] = int(_plays.get(_cur, 0)) + 1
	var owner := CardExecutor.ap_event_owner(state, _cur, _cur_card)
	var executor := CardExecutor.event_executor(state, _cur, _cur_card)
	var interactive := _is_human_turn(executor)
	match use:
		CardUse.AP:
			_deferred_event = defer_event and owner != ""
			if owner != "" and not _deferred_event:
				chronicle.begin(state, _cur_card, _cur, "行动点触发")
			var res: Dictionary = CardExecutor.play_for_ap(state, _cur, _cur_card, rng, interactive, _deferred_event)
			_cur_ap = int(res.get("ap", 0))
			chronicle.describe("%s获得 %d AP，触发他派事件" % [_fname(_cur), _cur_ap])
			_add_log(str(res.get("log", "")), _cur)
			_apply_decisions(res.get("decisions", []), executor, "C_ACTION")
			if _target_queue.is_empty():
				_step = "C_ACTION"
		CardUse.EVENT:
			chronicle.begin(state, _cur_card, _cur, "本命事件" if CardData.is_home(_cur_card) else "历史事件")
			var res2: Dictionary = CardExecutor.play_event(state, _cur, _cur_card, rng, interactive)
			_add_log("%s 发动【%s】：%s" % [_fname(_cur), str(CardData.all_cards().get(_cur_card, {}).get("name", _cur_card)), str(res2.get("log", ""))], _cur)
			_step = "C_FINISH"
			_apply_decisions(res2.get("decisions", []), executor, "C_FINISH")
		CardUse.PLOT:
			if not _usage.has("plot"):
				_usage["plot"] = {}
			_usage["plot"][_cur] = 1
			var res3: Dictionary = CardExecutor.play_plot(state, _cur, _cur_card, false)
			_cur_ap = int(res3.get("ap", 2))
			_add_log(str(res3.get("log", "")), _cur)
			_step = "C_ACTION"
		CardUse.PLOT_RESEARCH:
			if not _usage.has("plot"):
				_usage["plot"] = {}
			_usage["plot"][_cur] = 1
			var res4: Dictionary = CardExecutor.play_plot(state, _cur, _cur_card, true)
			_cur_ap = int(res4.get("ap", 1))
			_add_log(str(res4.get("log", "")), _cur)
			if scholar_id != "":
				chronicle.begin(state, scholar_id, _cur, "研究完成")
				var rres: Dictionary = Academy.research(state, _cur, scholar_id, _usage, rng, false, true)
				chronicle.research(state, scholar_id, rres)
				_add_log("［密谋资助］" + str(rres.get("log", "")), _cur)
			_step = "C_ACTION"

func _do_action(v: Dictionary) -> void:
	if v.has("end"):
		_cur_ap = 0
		_step = "C_ACTION"
		return
	if v.has("faction_skill"):
		var sk := str(v.get("faction_skill", ""))
		chronicle.begin(state, sk, _cur, "派系行动")
		var sres := {}
		if sk == "beg_aid":
			var hand: Array = state.hands.get(_cur, [])
			var cid := str(hand[0]) if not hand.is_empty() else ""
			sres = ActionExecutor.beg_foreign_aid(state, cid, _usage)
		elif sk == "street_agitate":
			sres = ActionExecutor.street_agitate(state, str(v.get("area", "")), _usage)
		_add_log(str(sres.get("log", "")), _cur)
		_step = "C_ACTION"
		return
	if v.has("ability"):
		var pid := str(v.get("ability", ""))
		chronicle.begin(state, pid, _cur, "人物行动")
		var res: Dictionary = Persons.use(state, _cur, pid, rng, _is_human_turn(_cur))
		_add_log(str(res.get("log", "")), _cur)
		_apply_decisions(res.get("decisions", []), _cur, "C_ACTION")
		if _target_queue.is_empty():
			_step = "C_ACTION"
		return

	var o: Dictionary = v.get("action", {})
	var t := str(o.get("type", ""))
	var act: Dictionary = {}
	match t:
		"place":
			act = ActionExecutor.place_influence(state, _cur, str(o.get("area", "")), str(o.get("kind", "")), _usage)
		"remove":
			act = ActionExecutor.remove_opponent_influence(state, _cur, str(o.get("area", "")), _usage)
		"coup":
			act = ActionExecutor.coup(state, _cur, str(o.get("area", "")), _usage, rng)
		"propaganda":
			act = ActionExecutor.propaganda(state, _cur, str(o.get("area", "")), _usage, rng)
		"research":
			chronicle.begin(state, str(o.get("scholar", "")), _cur, "研究完成")
			act = ActionExecutor.research(state, _cur, str(o.get("scholar", "")), _usage, rng)
			chronicle.research(state, str(o.get("scholar", "")), act)
		"recruit":
			act = ActionExecutor.recruit(state, _cur, _usage, str(o.get("scholar", "")))
		_:
			act = {"ok": false, "log": "未知行动"}
	if act.get("ok", false):
		var cost := int(act.get("cost", o.get("cost", 1)))
		_cur_ap -= cost
		_add_log(str(act.get("log", "")), _cur)
	else:
		_add_log("行动中止：%s" % str(act.get("log", "")), _cur)
		_cur_ap = 0
	_step = "C_ACTION"

func _resolve_target_choice(v: Dictionary) -> void:
	if _target_queue.is_empty():
		_step = _resume_step
		return
	var req: Dictionary = _target_queue.pop_front()
	var actor := str(req.get("faction", _cur))
	var rtype := str(req.get("type", ""))

	match rtype:
		"pick_area_place":
			var area := str(v.get("target_area", ""))
			var n := int(req.get("n", 1))
			CardEffects._place_influence(state, area, actor, n)
			var dg := str(req.get("distinct_group", ""))
			if dg != "":
				for qitem in _target_queue:
					if str(qitem.get("distinct_group", "")) == dg:
						var arr: Array = (qitem.get("areas", []) as Array).duplicate()
						arr.erase(area)
						qitem["areas"] = arr
			var extra_pop_txt := ""
			if req.has("pop_if_regions_ge") and AreaControl.controlled_regions(state, actor).size() >= int(req.get("pop_if_regions_ge", 99)):
				CardEffects._add_pop(state, actor, 1)
				extra_pop_txt = "，控外省达标 +1 民心"
			_add_log("→ %s 选择在 %s +%d 影响%s" % [_fname(actor), _aname(area), n, extra_pop_txt], actor)
		"pick_area_shield":
			var area2 := str(v.get("target_area", ""))
			var n2 := int(req.get("n", 1))
			CardEffects._place_influence(state, area2, actor, n2)
			state.paris_shield = area2
			_add_log("→ %s 在 %s 部署【秩序护盾】（+%d 影响，免疫本回合暴动与宣传）" % [_fname(actor), _aname(area2), n2], actor)
		"pick_area_commissar":
			var area3 := str(v.get("target_area", ""))
			CardEffects._hit_strongest_opponent(state, area3, actor)
			CardEffects._place_influence(state, area3, actor, 1)
			_add_log("→ 特派员接管 %s（清除对手 1 点并 +1 雅各宾）" % _aname(area3), actor)
		"pick_area_convert":
			var area4 := str(v.get("target_area", ""))
			var hit := CardEffects._hit_strongest_opponent(state, area4, actor)
			var place_n := int(req.get("place_n", 1))
			var empty_n := int(req.get("empty_bonus", place_n))
			CardEffects._place_influence(state, area4, actor, empty_n if hit.is_empty() else place_n)
			if bool(req.get("pop_on_control", false)) and AreaControl.control_of(state, area4) == actor:
				CardEffects._add_pop(state, actor, 1)
				if bool(req.get("vp_on_control", false)):
					state.award_milestone_vp(actor, 1)
			_add_log("→ %s 在 %s 完成街头动员" % [_fname(actor), _aname(area4)], actor)
		"pick_area_journee":
			var area5 := str(v.get("target_area", ""))
			CardEffects._place_influence(state, area5, actor, 1)
			var jres := CardEffects.resolve_hebertist_journee_after_place(state, area5)
			_add_log("→ " + str(jres.get("log", "")), actor)
		"pick_opponent_purge":
			var victim := str(v.get("target_faction", ""))
			if bool(req.get("flip_token", false)):
				for pid in state.FACTION_PERSONS.get(victim, []):
					if Factions.token_in_play(state, victim, pid) and not Factions.token_flipped(state, victim, pid):
						Factions.set_person_flipped(state, victim, pid, true)
						break
			var rem := CardEffects._remove_spread(state, victim, int(req.get("n", 2)))
			_add_log("→ %s 遭到清洗，失去 %d 点影响" % [_fname(victim), rem], actor)
		"pick_opponent_discard":
			var victim2 := str(v.get("target_faction", ""))
			for i in range(int(req.get("n", 1))):
				var th: Array = state.hands.get(victim2, [])
				if not th.is_empty():
					DeckManager.discard_hand_card(state, victim2, str(th[0]))
			_add_log("→ %s 被迫弃置手牌" % _fname(victim2), actor)
		"pick_faction_deal":
			var partner := str(v.get("target_faction", ""))
			CardEffects._add_pop(state, partner, 1)
			_add_log("→ 立宪平原派与 %s 达成政治妥协（双方受益）" % _fname(partner), actor)
		"pick_branch":
			var br: Dictionary = v.get("branch", {})
			var bkind := str(br.get("kind", ""))
			if bkind == "place":
				var ba := str(br.get("area", "west"))
				var bn := int(br.get("n", 1))
				CardEffects._place_influence(state, ba, actor, bn)
				_add_log("→ %s 选择在 %s +%d 影响" % [_fname(actor), _aname(ba), bn], actor)
			elif bkind == "draw":
				for i in range(int(br.get("n", 1))):
					DeckManager.draw_one(state, actor, rng)
				_enforce_hand_limits()
				_add_log("→ %s 选择抽取手牌" % _fname(actor), actor)

	_step = "CHOOSE_TARGET" if not _target_queue.is_empty() else _resume_step

func _action_option(o: Dictionary) -> Dictionary:
	var t := str(o.get("type", ""))
	var label := t
	var area := str(o.get("area", ""))
	match t:
		"place":
			label = "铺设影响 · %s（%d AP）" % [_aname(area), int(o.get("cost", 1))]
		"propaganda":
			label = "宣传攻势·转化 · %s（1 AP 掷骰）" % _aname(area)
		"remove":
			label = "宣传攻势·瓦解 · %s（2 AP 稳拆）" % _aname(area)
		"coup":
			label = "煽动暴动 · %s（3 AP 掀桌）" % _aname(area)
		"research":
			var sid := str(o.get("scholar", ""))
			var cur := int(state.scholar_research.get(sid, 0))
			var trk := ScholarData.track_length(sid)
			label = "资助研究 · %s [%d/%d]（1 AP）" % [ScholarData.name_of(sid), cur, trk]
		"recruit":
			var rsid := str(o.get("scholar", ""))
			var rinfo := ScholarData.info(rsid)
			label = "延揽学者 · %s（%s · %d AP）" % [ScholarData.name_of(rsid), str(rinfo.get("field", "")), int(o.get("cost", 2))]
	return {
		"label": label,
		"value": {"action": o},
		"type": "action",
		"action_type": t,
		"cost": int(o.get("cost", 0)),
		"area": area,
	}

func _after_card() -> void:
	if _is_done(_cur):
		_passed[_cur] = true

func _is_done(f: String) -> bool:
	var has_home := bool(state.home_ready.get(f, false))
	var has_era := not (state.hands.get(f, []) as Array).is_empty()
	if not has_home and not has_era:
		return true
	return int(_plays.get(f, 0)) >= PLAY_CAP

func _advance_order() -> void:
	if _order.is_empty():
		return
	_order_idx = (_order_idx + 1) % _order.size()
	for i in range(_order.size()):
		var idx := (_order_idx + i) % _order.size()
		var f: String = str(_order[idx])
		if _is_done(f):
			_passed[f] = true
	for i in range(_order.size()):
		var idx := (_order_idx + i) % _order.size()
		var f: String = str(_order[idx])
		if not _passed.get(f, false):
			_order_idx = idx
			return

func _current_active() -> String:
	if _order.is_empty():
		return ""
	for i in range(_order.size()):
		var idx := (_order_idx + i) % _order.size()
		var f: String = str(_order[idx])
		if _passed.get(f, false):
			continue
		if _is_done(f):
			_passed[f] = true
			continue
		_order_idx = idx
		return f
	return ""

func _all_passed() -> bool:
	for f in state.FACTION_IDS:
		if not _passed.get(f, false):
			if _is_done(f):
				_passed[f] = true
				continue
			return false
	return true

# =====================================================================
# 辅助与决策派发
# =====================================================================
func _set_pending(kind: String, faction: String, prompt: String, options: Array, detail := "") -> void:
	pending = {
		"kind": kind,
		"faction": faction,
		"prompt": prompt,
		"detail": detail,
		"options": options,
	}

func _add_log(text: String, faction: String) -> void:
	if text == "":
		return
	log_lines.append({
		"round": int(state.round) if state != null else 0,
		"text": text,
		"faction": faction,
	})

func _fname(f: String) -> String:
	if state == null or f == "":
		return "-"
	return str(state.FACTION_NAMES.get(f, f))

func _aname(area: String) -> String:
	if state == null:
		return area
	if state.REGIONS.has(area):
		return str(state.REGIONS[area]["name"])
	if state.DISTRICTS.has(area):
		return str(state.DISTRICTS[area]["name"])
	return area

func _candidate_areas(faction: String) -> Array:
	var out: Array = []
	for r in state.REGIONS.keys():
		if state.influence_in(str(r), faction) > 0:
			out.append(str(r))
	for d in state.DISTRICTS.keys():
		if state.influence_in(str(d), faction) > 0:
			out.append(str(d))
	return out

func _enforce_hand_limits() -> void:
	for f in state.FACTION_IDS:
		var hand: Array = state.hands.get(f, [])
		while hand.size() > HAND_LIMIT:
			var worst := ""
			var worst_ap := 999
			for cid in hand:
				var ap := int(CardData.all_cards().get(str(cid), {}).get("ap", 0))
				if ap < worst_ap:
					worst_ap = ap
					worst = str(cid)
			DeckManager.discard_hand_card(state, f, worst)
			hand = state.hands.get(f, [])

func _apply_decisions(decisions: Array, faction: String, next_step_after_targets := "C_PICK") -> void:
	var queued_any := false
	for d in decisions:
		var dtype := str(d.get("type", ""))
		match dtype:
			"draw":
				var f := str(d.get("faction", faction))
				for i in range(int(d.get("n", 0))):
					DeckManager.draw_one(state, f, rng)
				_enforce_hand_limits()
			"discard":
				var f2 := str(d.get("faction", faction))
				for i in range(int(d.get("n", 0))):
					var hand: Array = state.hands.get(f2, [])
					if hand.is_empty():
						break
					DeckManager.discard_hand_card(state, f2, str(hand[0]))
			"self_remove_influence":
				var f3 := str(d.get("faction", faction))
				CardEffects._remove_spread(state, f3, int(d.get("n", 0)))
			"pick_area_place", "pick_area_shield", "pick_area_commissar", "pick_area_convert", "pick_area_journee", "pick_opponent_purge", "pick_opponent_discard", "pick_faction_deal", "pick_branch":
				_target_queue.append(d)
				queued_any = true
	if queued_any:
		_resume_step = next_step_after_targets
		_step = "CHOOSE_TARGET"

## UI 辅助：当前派系可用卡牌（若本命卡未用，排在第 0 张；随后是时代手牌）
func hand_cards(faction: String) -> Array:
	var out: Array = []
	var all: Dictionary = CardData.all_cards()
	if bool(state.home_ready.get(faction, false)):
		var hid := CardData.home_card_id(faction, bool(state.home_evolved.get(faction, false)))
		var hcard: Dictionary = all.get(hid, {})
		if not hcard.is_empty():
			out.append(hcard)
	for cid in state.hands.get(faction, []):
		var card: Dictionary = all.get(str(cid), {})
		if not card.is_empty():
			out.append(card)
	return out
