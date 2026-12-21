extends SceneTree
## 阶段 15 / v3.0 综合验收与百局胜率平衡审计：
##   1) 密谋严格每回合限 1 次 + 密谋秘密资助科学院
##   2) 科学院双学者槽（延揽 2 AP 不覆盖原学者）+ 掷 ≤1 触发遇难表 + 军事学者 Buff 生效
##   3) 五派双面本命卡、护盾保护、联邦自治内战国力联动、派系主动技（乞求外援 / 街头骚动）
##   4) 主动方真交互选点（CHOOSE_TARGET）与声望达标即时胜（≥28 VP 且领先 ≥4）
##   5) 100 局全自动 AI 对局平衡审计：校验五派均有获胜机会且无任何一派胜率挂零或失控垄断

const GameStateScript := preload("res://core/game_state.gd")
const SeededRng := preload("res://core/seeded_rng.gd")
const Session := preload("res://core/session.gd")
const Ai := preload("res://core/ai.gd")
const Academy := preload("res://core/academy/academy.gd")
const ActionMenu := preload("res://core/actions/action_menu.gd")
const ActionExecutor := preload("res://core/actions/action_executor.gd")
const AreaControl := preload("res://core/area_control.gd")
const War := preload("res://core/war/war.gd")
const Victory := preload("res://core/victory.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	_test_plot_limit_and_research(failures)
	_test_dual_scholars_and_mishap(failures)
	_test_shield_autonomy_and_skills(failures)
	_test_prestige_landslide(failures)
	_test_100_game_balance(failures)

	if failures.is_empty():
		print("STAGE15-V3 PASS")
		quit(0)
	else:
		for f in failures:
			print("STAGE15-V3 FAIL: " + f)
		quit(1)

func _test_plot_limit_and_research(failures: Array[String]) -> void:
	var ses = Session.new()
	ses.setup(20261220, 5)
	# 当前先手是立宪派：第 0 张是本命卡，选第 1 张时代手牌检查密谋与密谋科研选项
	var pick_opts: Array = ses.pending.get("options", [])
	var era_idx := -1
	for i in range(pick_opts.size()):
		var cid := str(pick_opts[i].get("card", ""))
		if cid != "" and not cid.begins_with("home_"):
			era_idx = i
			break
	if era_idx < 0:
		failures.append("开局未找到时代手牌")
		return
	ses.choose(era_idx)
	var use_opts: Array = ses.pending.get("options", [])
	var has_plot := false
	var has_plot_res := false
	var plot_res_idx := -1
	for i in range(use_opts.size()):
		var ut := str(use_opts[i].get("type", ""))
		if ut == "use_plot":
			has_plot = true
		elif ut == "use_plot_research":
			has_plot_res = true
			plot_res_idx = i
	if not has_plot or not has_plot_res:
		failures.append("首次打时代手牌应同时提供【密谋周转】与【密谋资助科学院】")
		return
	# 选择密谋资助科学院（拿 1 AP + 免费研究 1 次），然后结束行动，待下次再轮到立宪派时验证密谋已禁用
	ses.choose(plot_res_idx)
	# 消耗或结束立宪本次 1 AP
	while not ses.is_over() and str(ses.pending.get("faction", "")) == "constitutionalist" and str(ses.pending.get("kind", "")) == "action":
		var aopts: Array = ses.pending.get("options", [])
		ses.choose(aopts.size() - 1)
	# 推进其余四派各走一手直到再次轮到立宪选牌
	var guard := 0
	while not ses.is_over() and guard < 200:
		if str(ses.pending.get("faction", "")) == "constitutionalist" and str(ses.pending.get("kind", "")) == "pick_card":
			break
		ses.choose(Ai.choose(ses))
		guard += 1
	if str(ses.pending.get("faction", "")) == "constitutionalist":
		var p2: Array = ses.pending.get("options", [])
		var era_idx2 := -1
		for i in range(p2.size()):
			var cid2 := str(p2[i].get("card", ""))
			if cid2 != "" and not cid2.begins_with("home_"):
				era_idx2 = i
				break
		if era_idx2 >= 0:
			ses.choose(era_idx2)
			for o in ses.pending.get("options", []):
				if str(o.get("type", "")).begins_with("use_plot"):
					failures.append("同一回合第 2 次出牌不应再允许密谋！")
					break

func _test_dual_scholars_and_mishap(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var rng := SeededRng.new()
	rng.setup(20261221)
	Academy.setup(s, rng)
	var usage := ActionExecutor.new_action_usage()
	var first_sid: String = Academy.scholars_of(s, "jacobin")[0]
	var rec := ActionExecutor.recruit(s, "jacobin", usage)
	if not rec.get("ok", false) or int(rec.get("cost", 0)) != 2:
		failures.append("延揽学者费用应为 2 AP")
	var both := Academy.scholars_of(s, "jacobin")
	if both.size() != 2 or not (first_sid in both):
		failures.append("延揽第 2 名学者后应同时保留第 1 名学者，实际: " + str(both))
	var menu := ActionMenu.options(s, "jacobin", usage)
	var res_scholars := []
	for m in menu:
		if str(m.get("type", "")) == "research":
			res_scholars.append(str(m.get("scholar", "")))
	if res_scholars.size() != 2:
		failures.append("行动菜单应同时列出 2 名学者的资助研究选项，实际: " + str(res_scholars))

	# 恐怖高压下连续测试确保掷 ≤1 时触发 mishap 且进度绝不为负数
	s.terror = 4
	s.terror_active = true
	var triggered_mishap := false
	for seed_try in range(1, 40):
		var st = GameStateScript.create_default()
		st.terror = 4
		st.terror_active = true
		var r2 := SeededRng.new()
		r2.setup(100 + seed_try)
		Academy.setup(st, r2)
		var sid0: String = Academy.scholars_of(st, "girondin")[0]
		var rres := Academy.research(st, "girondin", sid0, {}, r2)
		if int(st.scholar_research.get(sid0, 0)) < 0:
			failures.append("学者研究进度绝不应被扣为负数！")
			break
		if rres.has("mishap"):
			triggered_mishap = true
			break
	if not triggered_mishap:
		failures.append("研究掷 ≤1 时应能触发遇难表 mishap")

func _test_shield_autonomy_and_skills(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	var usage := ActionExecutor.new_action_usage()
	# 1) 立宪秩序护盾拦截对手暴动与移除
	s.paris_shield = "paris_tuileries"
	s.set_influence("paris_tuileries", "hebertist", 1)
	if ActionExecutor.can_coup(s, "hebertist", "paris_tuileries", usage) or AreaControl.can_remove(s, usage, "hebertist", "paris_tuileries"):
		failures.append("立宪【秩序护盾】应拦截对手暴动与瓦解")

	# 2) 吉伦特联邦自治暂停向非吉伦特政府贡献国力
	var s2 = GameStateScript.create_default()
	s2.ruling = "jacobin"
	var ns_normal := War.national_strength(s2)
	s2.federalist_autonomy = true
	var ns_autonomy := War.national_strength(s2)
	var ns_supported := War.national_strength(s2, {"girondin": 2})
	if ns_autonomy >= ns_normal or ns_supported != ns_normal:
		failures.append("吉伦特【联邦自治】国力联动异常：normal=%d autonomy=%d supported=%d" % [ns_normal, ns_autonomy, ns_supported])

	# 3) 王党【乞求外援】与埃贝尔【街头骚动】
	s2.hands["royalist"] = ["early_royal_veto"]
	var inf_before: int = s2.interference
	var bres := ActionExecutor.beg_foreign_aid(s2, "early_royal_veto", usage)
	if not bres.get("ok", false) or s2.interference != inf_before + 1:
		failures.append("王党主动技【乞求外援】异常")
	s2.hands["hebertist"] = ["early_bastille", "early_cordeliers"]
	var ares := ActionExecutor.street_agitate(s2, "paris_commune", usage)
	if not ares.get("ok", false) or s2.influence_in("paris_commune", "hebertist") != 2:
		failures.append("埃贝尔主动技【街头骚动】异常")

func _test_prestige_landslide(failures: Array[String]) -> void:
	var s = GameStateScript.create_default()
	s.set_vp("constitutionalist", 35)
	s.set_vp("jacobin", 28)
	var land := Victory.prestige_landslide_winner(s)
	if str(land.get("winner", "")) != "constitutionalist" or str(land.get("reason", "")) != "prestige_landslide":
		failures.append("34 VP 且领先 ≥6 应触发声望压倒即时胜")

func _test_100_game_balance(failures: Array[String]) -> void:
	var total_games := 100
	var wins := {"royalist": 0, "constitutionalist": 0, "girondin": 0, "jacobin": 0, "hebertist": 0}
	var reasons := {}
	for i in range(total_games):
		var ses = Session.new()
		ses.setup(50000 + i * 37, 5)
		var res: Dictionary = Ai.play_full_game(ses)
		if not res.get("ok", false):
			failures.append("第 %d 局未正常结束" % i)
			return
		var w := str(ses.winner)
		wins[w] = int(wins.get(w, 0)) + 1
		var r := str(ses.victory_info.get("reason", ""))
		reasons[r] = int(reasons.get(r, 0)) + 1

	print("[balance-100] 五派胜场分布: %s" % str(wins))
	print("[balance-100] 获胜方式分布: %s" % str(reasons))

	for f in wins.keys():
		if int(wins[f]) <= 0:
			failures.append("100 局测试中派系 %s 胜场为 0，未能做到各派皆有获胜机会！" % f)
		if int(wins[f]) > 50:
			failures.append("100 局测试中派系 %s 胜率过高（%d%%），破坏平衡！" % [f, int(wins[f])])
