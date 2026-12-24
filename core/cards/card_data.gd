extends RefCounted
## 阶段 4 / v3.0：精炼卡牌数据与卡库。
## 结构：
##   * 5 张双面进化【本命卡】（共 10 面，ERA_HOME）
##   * 63 张道尔《牛津法国大革命史》核心历史事件卡（早 21 / 中 21 / 晚 21；带 "once" 标签者作为事件触发后移出本局）
##   * 10 张真正的 A 阶段中立时事卡（ERA_NEUTRAL）
##   * 12 张议会法令卡（ERA_DECREE）

const ERA_EARLY := "early"
const ERA_MID := "mid"
const ERA_LATE := "late"
const ERA_NEUTRAL := "neutral"
const ERA_DECREE := "decree"
const ERA_HOME := "home"

const FACTION_NEUTRAL := "neutral"

static var _era_cache: Dictionary = {}
static var _home_cache: Dictionary = {}
static var _neutral_cache: Dictionary = {}
static var _decree_cache: Dictionary = {}
static var _all_cache: Dictionary = {}

static func make_card(id: String, name: String, era: String, ap: int, faction: String, text: String, effect_id: String = "", effect_params: Dictionary = {}, tags: Array = []) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"era": era,
		"ap": ap,
		"faction": faction,
		"text": text,
		"effect_id": effect_id,
		"effect_params": effect_params.duplicate(true),
		"tags": tags.duplicate(),
	}

static func is_once(card_id: String) -> bool:
	var c: Dictionary = all_cards().get(card_id, {})
	return "once" in (c.get("tags", []) as Array)

static func is_home(card_id: String) -> bool:
	var c: Dictionary = all_cards().get(card_id, {})
	return str(c.get("era", "")) == ERA_HOME

static func home_card_id(faction: String, evolved: bool) -> String:
	return "home_%s_%s" % [faction, "back" if evolved else "front"]

static func home_cards() -> Dictionary:
	if not _home_cache.is_empty():
		return _home_cache
	var out := {}
	var cards := [
		make_card("home_royalist_front", "【本命】杜伊勒里宫廷否决", ERA_HOME, 2, "royalist",
			"选定西部或王宫区 +1；本回合获【王室否决权】（自动作废通过法令并令干涉+1、王党里程碑+2 VP）",
			"home_royalist_front", {}, ["home"]),
		make_card("home_royalist_back", "【本命·进化】旺代与舒昂圣战", ERA_HOME, 2, "royalist",
			"干涉轨 +1，选一外省放置 2 点王党影响。放置前已控制西部则获里程碑 +1 VP。",
			"home_royalist_back", {}, ["home", "evolved"]),
		make_card("home_constitutionalist_front", "【本命】一七九一年宪政护盾", ERA_HOME, 2, "constitutionalist",
			"选定巴黎区 +1 并立起本回合【国民自卫军护盾】（免疫对手暴动与宣传），立宪 +1 民心、里程碑 +2 VP",
			"home_constitutionalist_front", {}, ["home"]),
		make_card("home_constitutionalist_back", "【本命·进化】平原派的造王斡旋", ERA_HOME, 2, "constitutionalist",
			"本回合虚拟议会票 +4；与选定他派达成政治妥协：立宪获里程碑 +3 VP、+1 民心，对方 +1 民心",
			"home_constitutionalist_back", {}, ["home", "evolved"]),
		make_card("home_girondin_front", "【本命】布里索的革命十字军", ERA_HOME, 2, "girondin",
			"吉伦特民心 +1、干涉轨 +1，选一外省 +1。第 3 回合起若未开战，本回合开战阈值 +2 并立即判定。此次开战另获里程碑 +1 VP。",
			"home_girondin_front", {}, ["home"]),
		make_card("home_girondin_back", "【本命·进化】外省联邦自治宣言", ERA_HOME, 2, "girondin",
			"在西南/东南/西/中部选一处 +1 并开启本回合【联邦自治】（吉伦特外省免疫宣传/瓦解且暂停向敌对中央供国力；打出前控 ≥3 外省获 +1 VP）",
			"home_girondin_back", {}, ["home", "evolved"]),
		make_card("home_jacobin_front", "【本命】全国雅各宾通讯网", ERA_HOME, 2, "jacobin",
			"选定外省 +1 并在巴黎任一区 +1；本回合雅各宾辩论 +1、+1 民心、里程碑 +1 VP（打出前已同时控外省与巴黎则 +2 VP）",
			"home_jacobin_front", {}, ["home"]),
		make_card("home_jacobin_back", "【本命·进化】救国委员会特派员", ERA_HOME, 2, "jacobin",
			"选定区域移除对手 1 影响并 +1 雅各宾，国力 +1、雅各宾获里程碑 +3 VP；恐怖轨 +1",
			"home_jacobin_back", {}, ["home", "evolved"]),
		make_card("home_hebertist_front", "【本命】杜歇老爹的街头怒火", ERA_HOME, 2, "hebertist",
			"选一个巴黎区，将最强对手的 1 点影响转为己方。无对手则己方 +2。有对手且受护盾保护的区不可选。结算后控区获民心 +1、里程碑 +1 VP。",
			"home_hebertist_front", {}, ["home"]),
		make_card("home_hebertist_back", "【本命·进化】无套裤汉武装围困", ERA_HOME, 2, "hebertist",
			"选一巴黎区 +1。放置后持巴黎多数则埃贝尔民心 +1、里程碑 +2 VP、本回合 +5 街头刺刀票。若由他派执政，该派民心 −1。",
			"home_hebertist_back", {}, ["home", "evolved"]),
	]
	for c in cards:
		out[c["id"]] = c
	_home_cache = out
	return _home_cache

static func decree_cards() -> Dictionary:
	if not _decree_cache.is_empty():
		return _decree_cache
	var out := {}
	var cards := [
		make_card("decree_conscription", "征兵三十万", ERA_DECREE, 0, FACTION_NEUTRAL,
			"法令有效期间法国国力 +2，法令失效时撤销。王党立即在西部 +1 影响，这点影响保留。", "decree_conscription_v3", {}, ["persistent"]),
		make_card("decree_price_cap", "全面最高限价令", ERA_DECREE, 0, FACTION_NEUTRAL,
			"法令有效期间，每回合末当权派民心 +1。通过时埃贝尔立即在市政区 +1 影响。", "decree_price_cap", {}, ["persistent"]),
		make_card("decree_suspects", "嫌疑犯法令", ERA_DECREE, 0, FACTION_NEUTRAL,
			"恐怖轨 +1。法令有效时，每次有法令通过（含本次），手牌最多的非当权派自动弃 1 牌。", "decree_suspects", {}, ["persistent"]),
		make_card("decree_press_freedom", "新闻出版自由", ERA_DECREE, 0, FACTION_NEUTRAL,
			"每派抽 1 牌；立宪 +1 民心", "decree_press_freedom", {}),
		make_card("decree_confiscate_emigre", "没收流亡贵族财产", ERA_DECREE, 0, FACTION_NEUTRAL,
			"国力 +1；王党 -1 民心", "decree_confiscate_emigre", {}),
		make_card("decree_church_property", "教会财产国有化", ERA_DECREE, 0, FACTION_NEUTRAL,
			"国力 +1；王党在西部 -1", "decree_church_property", {}),
		make_card("decree_constitution", "宪法颁布", ERA_DECREE, 0, FACTION_NEUTRAL,
			"立宪民心 +2、里程碑 +1 VP。仅在通过时检查，若立宪执政，则立宪虚拟票 +2，直至法令失效。", "decree_constitution", {}, ["persistent"]),
		make_card("decree_suppress_rebellion", "平定外省叛乱", ERA_DECREE, 0, FACTION_NEUTRAL,
			"王党 -2 影响（若旺代叛乱已发生则 -3）", "decree_suppress_rebellion", {}),
		make_card("decree_relief_poor", "万托斯救济穷人法令", ERA_DECREE, 0, FACTION_NEUTRAL,
			"埃贝尔与雅各宾各 +1 民心；当权派 +1 民心", "decree_relief_poor", {}),
		make_card("decree_war_emergency", "祖国在危急中", ERA_DECREE, 0, FACTION_NEUTRAL,
			"法令有效期间，所有派别辩论 −1。仅在战争期间法国国力 +2。", "decree_war_emergency", {}, ["persistent"]),
		make_card("decree_amnesty", "大赦与和解", ERA_DECREE, 0, FACTION_NEUTRAL,
			"所有派 +1 民心；恐怖轨 -1；所有流亡学者回归原资助派", "decree_amnesty", {}),
		make_card("decree_protect_property", "保护私有财产与自由贸易", ERA_DECREE, 0, FACTION_NEUTRAL,
			"吉伦特与立宪各 +1 民心；埃贝尔 -1 民心", "decree_protect_property", {}),
	]
	for c in cards:
		out[c["id"]] = c
	_decree_cache = out
	return _decree_cache

static func neutral_cards() -> Dictionary:
	if not _neutral_cache.is_empty():
		return _neutral_cache
	var out := {}
	var cards := [
		make_card("news_grain_price", "粮价飞涨与面包荒", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"埃贝尔在至多两个已有影响的巴黎区各 +1，结算后控制任一巴黎区则获里程碑 +1 VP。当权派民心 −1，若原为 0 则改为在巴黎失去 1 点影响。",
			"news_grain_price", {}),
		make_card("news_paris_riot", "巴黎市民骚乱", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"本回合所有派巴黎铺设费用 -1；当权派辩论 -1；若埃贝尔控巴黎区获里程碑 +1 VP",
			"news_paris_riot", {}),
		make_card("news_good_harvest", "外省丰收", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"五派依次在西部、中部或西南选一处，放置 1 点己方影响。",
			"news_good_harvest", {}),
		make_card("news_assignat_inflation", "指券恶性贬值", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"本回合各派补牌上限 -1；国力本回合 -1",
			"news_assignat_inflation", {}),
		make_card("news_border_crisis", "莱茵与比利时边境告急", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"干涉轨 +1；本回合北部与东部铺设费用 -1",
			"news_border_crisis", {}),
		make_card("news_newspaper_boom", "政治报刊狂潮", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"本回合所有辩论双方 +1；立宪与吉伦特各 +1 民心",
			"news_newspaper_boom", {}),
		make_card("news_epidemic", "军营疫病与恐慌", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"每派在巴黎失去 1 影响；若埃贝尔仍持巴黎多数获里程碑 +1 VP",
			"news_epidemic", {}),
		make_card("news_salon_summer", "启蒙沙龙与学院之夏", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"立宪与吉伦特本回合辩论 +1；每位在场未完成学者研究进度免费 +1（至多推进到差 1 格完成）",
			"news_salon_summer", {}),
		make_card("news_emigre_plot", "流亡贵族边境串联", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"干涉轨 +1；王党 +1 民心并抽 1 张牌",
			"news_emigre_plot", {}),
		make_card("news_market_day", "全国结盟节庆", ERA_NEUTRAL, 0, FACTION_NEUTRAL,
			"本回合每派打出的第一张行动点牌额外 +1 AP",
			"news_market_day", {}),
	]
	for c in cards:
		out[c["id"]] = c
	_neutral_cache = out
	return _neutral_cache

static func era_cards() -> Dictionary:
	if not _era_cache.is_empty():
		return _era_cache
	var out := {}
	out.merge(_early_cards())
	out.merge(_mid_cards())
	out.merge(_late_cards())
	_era_cache = out
	return _era_cache

# ---------------- EARLY (21 张) ----------------
static func _early_cards() -> Dictionary:
	var out := {}
	var cards := [
		# 立宪 (4)
		make_card("early_tennis_court", "★网球场宣誓", ERA_EARLY, 3, "constitutionalist",
			"立宪 +2 民心并获里程碑 +1 VP；若非当权，本回合议会虚拟票 +2", "early_tennis_court", {}, ["once"]),
		make_card("early_human_rights", "★人权与公民权宣言", ERA_EARLY, 2, "constitutionalist",
			"立宪 +1 民心、在选定巴黎区 +1；本回合所有辩论 +1", "early_human_rights", {}, ["once"]),
		make_card("early_national_guard_oath", "★拉法耶特组建国民自卫军", ERA_EARLY, 2, "constitutionalist",
			"立宪在王宫区 +1 并 +1 民心；若拉法耶特在场，选定巴黎区再 +1", "early_national_guard_oath", {}, ["once"]),
		make_card("early_constituent_closes", "★制宪议会自抑法令", ERA_EARLY, 2, "constitutionalist",
			"立宪 +2 民心；若立宪当权，选定区域 +1 并获里程碑 +1 VP", "early_constituent_closes", {}, ["once"]),
		# 王党 (4)
		make_card("early_royal_veto", "国王行使搁置否决权", ERA_EARLY, 2, "royalist",
			"本回合王室否决权使通过的法令作废，干涉 +1、王党 +2 VP。结算时若王权已废除或路易十六已退场，改为干涉 +1、王党西部 +1。已获否决权保留。", "early_royal_veto", {}),
		make_card("early_royal_priest", "拒宣誓教士乡村布道", ERA_EARLY, 2, "royalist",
			"王党在西部与中部各 +1；若任一由王党控制，+1 民心", "early_royal_priest", {}),
		make_card("early_counterrev_letters", "杜伊勒里宫廷密信", ERA_EARLY, 2, "royalist",
			"干涉轨 +1；王党抽 1 牌，本回合密谋额外 +1 AP", "early_secret_correspondence", {}),
		make_card("early_noble_luggage", "阿尔图瓦伯爵率贵族流亡", ERA_EARLY, 2, "royalist",
			"王党在西部 +1；干涉轨 +1", "early_noble_luggage", {}),
		# 吉伦特 (4)
		make_card("early_bordeaux_ships", "波尔多与南特大西洋商船", ERA_EARLY, 2, "girondin",
			"吉伦特在西南 +2 并 +1 民心", "place_influence_and_pop",
			{"places": [{"area": "southwest", "faction": "girondin", "n": 2}], "pop": [{"faction": "girondin", "n": 1}]}),
		make_card("early_abolish_internal_taxes", "★废除国内关税壁垒", ERA_EARLY, 3, "girondin",
			"吉伦特在西南与东南各 +1，并在选定外省再 +1；+1 民心", "early_abolish_internal_taxes", {}, ["once"]),
		make_card("early_provincial_papers", "布里索爱国者报刊网", ERA_EARLY, 2, "girondin",
			"吉伦特在选定两个外省各 +1", "place_influence_multi",
			{"faction": "girondin", "area_options": "any_region", "n": 1, "count": 2}),
		make_card("early_brissot_salon", "罗兰夫人的政治沙龙", ERA_EARLY, 2, "girondin",
			"吉伦特 +1 民心、抽 1 牌，本回合辩论 +1", "early_brissot_salon_v3", {}),
		# 雅各宾 (4)
		make_card("early_jacobin_club", "★宪法之友雅各宾俱乐部", ERA_EARLY, 2, "jacobin",
			"雅各宾在选定外省免费建立据点（+2 影响）", "place_influence_free",
			{"faction": "jacobin", "area_options": "any_region", "n": 2}, ["once"]),
		make_card("early_mountain_emerges", "议会左侧山岳派集结", ERA_EARLY, 3, "jacobin",
			"雅各宾在选定两处巴黎区各 +1；本回合雅各宾辩论 +1、虚拟票 +2", "early_mountain_emerges", {}),
		make_card("early_robespierre_first_speech", "不可腐蚀者的普选演说", ERA_EARLY, 2, "jacobin",
			"若罗伯斯庇尔在场：雅各宾 +2 民心并在选定区 +1；否则巴黎 +2", "early_robespierre_first_speech", {}),
		make_card("early_cafe_jacobin", "全国支部通讯网络", ERA_EARLY, 2, "jacobin",
			"雅各宾在选定巴黎区 +1，并在选定外省 +1", "early_cafe_jacobin", {}),
		# 埃贝尔 (3)
		make_card("early_bastille", "★七月十四日攻占巴士底狱", ERA_EARLY, 3, "hebertist",
			"王宫区清除所有王党影响，埃贝尔在圣安托万区 +1。埃贝尔另选一巴黎区，由出牌派放置 1 点影响。", "early_bastille", {}, ["once"]),
		make_card("early_women_march", "★十月妇女进军凡尔赛", ERA_EARLY, 3, "hebertist",
			"王宫区所有影响迁入市政区；埃贝尔在市政区 +2 并获里程碑 +1 VP", "early_women_march", {}, ["once"]),
		make_card("early_cordeliers", "★科德利埃与战神广场请愿", ERA_EARLY, 2, "hebertist",
			"选定巴黎区移除对手 1 影响并 +2 埃贝尔影响", "early_petition_sans_culottes", {}, ["once"]),
		# 中立重大史实 (2)
		make_card("early_august_fourth", "★八月四日之夜废除封建制", ERA_EARLY, 2, FACTION_NEUTRAL,
			"各派自动在已有己方影响的一地 +1。全图无影响时可落在任一区域。当权派民心 +1、里程碑 +1 VP。", "early_august_fourth", {}, ["once"]),
		make_card("neutral_clergy_civil", "★教士公民组织法大撕裂", ERA_EARLY, 2, FACTION_NEUTRAL,
			"王党在西部 +2；立宪 +1 民心；干涉轨 +1", "early_clergy_civil_v3", {}, ["once"]),
	]
	for c in cards:
		out[c["id"]] = c
	return out

# ---------------- MID (21 张) ----------------
static func _mid_cards() -> Dictionary:
	var out := {}
	var cards := [
		# 王党 (4)
		make_card("mid_vendee_rebellion", "★旺代天主教保王军大起义", ERA_MID, 3, "royalist",
			"王党西部 +3。仅当他派执政时掷 1d6，掷出 5 或 6 则改为 +2。王党本命立即进化，里程碑 +1 VP。", "mid_vendee_rebellion", {}, ["once"]),
		make_card("mid_coblenz_exiles", "科布伦茨流亡军团集结", ERA_MID, 2, "royalist",
			"干涉轨 +1。王党选择在西部 +2 影响、在东部 +2 影响或抽 2 张时代牌。", "mid_coblenz_exiles", {}),
		make_card("mid_queen_trial", "★玛丽王后受审与哈布斯堡震怒", ERA_MID, 2, "royalist",
			"移除玛丽·安托瓦内特；干涉轨 +2；王党 +1 民心并获里程碑 +1 VP", "mid_queen_trial", {}, ["once"]),
		make_card("mid_white_terror_prelude", "外省保王党地下串联", ERA_MID, 2, "royalist",
			"在对手影响更多的西部或中部移除至多 2 点对手影响，王党在西部或中部选一处 +1", "mid_white_terror_prelude", {}),
		# 立宪 (3)
		make_card("mid_constitutional_petition", "斐扬俱乐部护宪请愿", ERA_MID, 2, "constitutionalist",
			"立宪本回合虚拟票 +3；立宪在选定巴黎区 +1 并 +1 民心", "mid_constitutional_petition", {}),
		make_card("mid_moderate_republic_probe", "沼泽平原派的沉默结盟", ERA_MID, 3, "constitutionalist",
			"立宪 +2 民心、选定区域 +1，并获宪政里程碑 +1 VP", "mid_moderate_republic_v3", {}),
		make_card("mid_saint_germain_embers", "圣日耳曼温和报界抗争", ERA_MID, 2, "constitutionalist",
			"立宪在圣日耳曼区 +2；恐怖轨 -1", "mid_saint_germain_v3", {}),
		# 吉伦特 (4)
		make_card("mid_war_on_austria", "★对奥宣战：革命十字军", ERA_MID, 3, "girondin",
			"国力 +1，本回合开战阈值 +3。若尚未开战，立即判定，王党执政也照常掷骰。此次开战则吉伦特获里程碑 +2 VP。", "mid_war_on_austria", {}, ["once"]),
		make_card("mid_federalist_rebellion", "★波尔多与马赛联邦党起义", ERA_MID, 3, "girondin",
			"吉伦特西南与东南各 +2，雅各宾东南 -1；吉伦特本命进化、开启本回合【联邦自治】并获里程碑 +1 VP", "mid_federalist_rebellion", {}, ["once"]),
		make_card("mid_brissot_war_report", "马赛义勇军高唱马赛曲北上", ERA_MID, 2, "girondin",
			"国力 +1；吉伦特在东南或北部 +2（战争中额外令本波法国 +1）", "mid_brissot_war_report", {}),
		make_card("mid_provincial_leagues", "外省商业自治同盟", ERA_MID, 2, "girondin",
			"吉伦特选一外省 +2，放置后控制至少 2 个外省则民心 +1。", "mid_provincial_leagues_v3", {}),
		# 雅各宾 (4)
		make_card("mid_republic_declared", "★废除王权·法兰西共和国宣告", ERA_MID, 3, "jacobin",
			"王党和雅各宾本命均进化。王党永久辩论 −1，雅各宾民心 +1、里程碑 +1 VP。", "mid_republic_declared", {}, ["once"]),
		make_card("mid_louis_trial", "★国民公会审判路易十六", ERA_MID, 3, "jacobin",
			"王党和立宪反对死刑，其余派赞成。计地区票和立宪固定 2 票，不计虚拟票。平票或赞成更多则处决国王，王党 −3 影响、本命进化，干涉 +2，雅各宾 +2 VP。否则王党 +1 民心、+1 VP。", "mid_louis_trial", {}, ["once"]),
		make_card("mid_marat_death", "★科黛刺杀马拉·烈士崇拜", ERA_MID, 2, "jacobin",
			"移除马拉；雅各宾在选定巴黎区 +2、+1 民心并获 +1 VP", "mid_marat_death", {}, ["once"]),
		make_card("mid_public_safety", "★救国委员会与革命政府成立", ERA_MID, 3, "jacobin",
			"雅各宾本回合虚拟票 +3、选定区 +2、国力 +1、里程碑 +1 VP", "mid_public_safety", {}, ["once"]),
		# 埃贝尔 (3)
		make_card("mid_august_tenth", "★八月十日攻占杜伊勒里宫", ERA_MID, 3, "hebertist",
			"清空王宫区的王党与立宪影响，埃贝尔在该区 +2。王党和埃贝尔本命均进化，本局巴黎多数奖永久 +1 VP。", "mid_august_tenth", {}, ["once"]),
		make_card("mid_price_cap_waves", "无套裤汉逼立最高限价令", ERA_MID, 2, "hebertist",
			"埃贝尔 +2 民心并在市政区 +1；当权派 -1 民心", "mid_price_cap_v3", {}),
		make_card("mid_women_petition", "红帽女公民街头纠察", ERA_MID, 2, "hebertist",
			"埃贝尔在选定巴黎区 +2；当权派 -1 民心（无民心则巴黎 -1 影响）", "mid_women_petition", {}),
		# 中立重大史实 (3)
		make_card("mid_varren_flight", "★国王出逃瓦伦被截获", ERA_MID, 3, FACTION_NEUTRAL,
			"王党与立宪各失去 2 影响；吉伦特、雅各宾、埃贝尔在巴黎各 +1", "mid_varren_flight", {}, ["once"]),
		make_card("mid_valmy", "★瓦尔密风车高地大捷", ERA_MID, 2, FACTION_NEUTRAL,
			"若战争中：本波法国战力 +3；否则国力修正 +2", "mid_valmy", {}, ["once"]),
		make_card("mid_september_massacres", "★布伦瑞克宣言与九月屠杀", ERA_MID, 2, FACTION_NEUTRAL,
			"干涉轨 +1、恐怖轨 +1；巴黎非雅各宾/埃贝尔各失去 1 影响", "mid_september_massacres", {}, ["once"]),
	]
	for c in cards:
		out[c["id"]] = c
	return out

# ---------------- LATE (21 张) ----------------
static func _late_cards() -> Dictionary:
	var out := {}
	var cards := [
		# 王党 (4)
		make_card("late_louis17_royalists", "★路易十七正统与维罗纳宣言", ERA_LATE, 3, "royalist",
			"王党 +2 民心、获里程碑 +1 VP；本局复辟政变判定永久 +2", "late_louis17_royalists", {}, ["once"]),
		make_card("late_emigre_landing", "英国舰队与基伯龙湾登陆", ERA_LATE, 2, "royalist",
			"干涉轨 +1；王党在西部或北部 +2 影响", "add_interference_and_place",
			{"value": 1, "faction": "royalist", "area_options": ["west", "north"], "n": 2}),
		make_card("late_white_terror_list", "外省白色恐怖清算名单", ERA_LATE, 2, "royalist",
			"按西部、中部、东南的顺序移除对手共 2 点影响，不足则转入下一地。王党再从三地中任选一处 +1。", "late_white_terror_list", {}),
		make_card("late_chouan_night_raid", "布列塔尼舒昂党夜袭粮道", ERA_LATE, 2, "royalist",
			"王党西部 +2；国力修正 -1；若王党控西部获里程碑 +1 VP", "late_chouan_v3", {}),
		# 立宪 (4)
		make_card("late_plain_turns", "★沼泽平原派集体倒向反恐怖", ERA_LATE, 3, "constitutionalist",
			"立宪本回合议会虚拟票 +4、+1 民心、获宪政里程碑 +2 VP", "late_plain_turns_v3", {}, ["once"]),
		make_card("late_thermidor_connection", "塔里安与富歇的热月密约", ERA_LATE, 2, "constitutionalist",
			"立宪抽 1 牌，选一巴黎区 +1。结算时的当权派从现在到下回合末辩论 −2。", "late_thermidor_connection", {}),
		make_card("late_national_guard_remnant", "温和资产阶级自卫军重整", ERA_LATE, 2, "constitutionalist",
			"立宪在选定巴黎区 +2 并立起本回合【秩序护盾】", "late_guard_remnant_v3", {}),
		make_card("late_former_deputy_letters", "七十三名抗议议员狱中声望", ERA_LATE, 2, "constitutionalist",
			"立宪 +2 民心并在选定外省 +1", "late_deputy_letters_v3", {}),
		# 吉伦特 (4)
		make_card("late_return_after_thermidor", "★幸存吉伦特议员秘密复归", ERA_LATE, 3, "girondin",
			"吉伦特 +2 民心、选定区域 +2，并获里程碑 +2 VP", "late_girondin_return_v3", {}, ["once"]),
		make_card("late_provincial_resistance", "里昂与马赛反集权暗流", ERA_LATE, 2, "girondin",
			"吉伦特在西南与东南各 +1，并开启本回合【联邦自治】", "late_provincial_resistance_v3", {}),
		make_card("late_roland_last_letter", "★罗兰夫人断头台名言", ERA_LATE, 2, "girondin",
			"吉伦特 +2 民心、抽 1 牌，当权派 -1 民心", "late_roland_v3", {}, ["once"]),
		make_card("late_bordeaux_deputy", "波尔多地下议会联络网", ERA_LATE, 2, "girondin",
			"吉伦特在选定外省 +2 并抽 1 牌", "late_bordeaux_v3", {}),
		# 雅各宾 (4)
		make_card("late_terror", "★将恐怖提上议事日程", ERA_LATE, 3, "jacobin",
			"恐怖轨 +1；移除选定对手 3 点影响，雅各宾获里程碑 +1 VP", "late_terror_v3", {}, ["once"]),
		make_card("late_girondin_purge", "★五卅一至六月二日清洗吉伦特", ERA_LATE, 3, "jacobin",
			"恐怖轨 +1；吉伦特失去 3 影响并弃 1 牌，雅各宾在选定区 +2 并获里程碑 +2 VP", "late_girondin_purge", {}, ["once"]),
		make_card("late_hebertist_arrest", "★逮捕并处决埃贝尔派极左翼", ERA_LATE, 2, "jacobin",
			"恐怖轨 +1；埃贝尔在巴黎失去 2 影响，雅各宾 +1 民心并在市政区 +1", "late_hebertist_arrest", {}, ["once"]),
		make_card("late_prairial_law", "★牧月二十二日大恐怖法令", ERA_LATE, 2, "jacobin",
			"恐怖轨 +2；令选定对手 1 枚未翻面算子失效翻面并移除其 2 影响，雅各宾 +2 VP", "late_prairial_law", {}, ["once"]),
		# 埃贝尔 (3)
		make_card("late_father_duchesne", "《杜歇老爹报》街头怒潮", ERA_LATE, 2, "hebertist",
			"放置前已持巴黎多数则埃贝尔获里程碑 +1 VP。随后在两个不同巴黎区各 +1。", "late_duchesne_v3", {}),
		make_card("late_cult_of_reason", "★巴黎圣母院理性崇拜大典", ERA_LATE, 2, "hebertist",
			"埃贝尔在选定巴黎区 +2 并 +1 民心；雅各宾与王党各 -1 民心", "late_cult_of_reason", {}, ["once"]),
		make_card("late_saint_antoine_last_barricade", "无套裤汉革命军下乡征粮", ERA_LATE, 3, "hebertist",
			"埃贝尔在圣安托万区 +2、北部或中部 +1，并获街头里程碑 +1 VP", "late_rev_army_v3", {}),
		# 中立重大史实 (2)
		make_card("neutral_total_mobilization", "★卡诺全面动员令（全国皆兵）", ERA_LATE, 3, FACTION_NEUTRAL,
			"国力修正 +3，由当权派在北部或东部选一处放置 1 点己方影响。", "late_levee_en_masse_v3", {}, ["once"]),
		make_card("neutral_fleurus", "★弗勒吕斯决战与侦察气球", ERA_LATE, 3, FACTION_NEUTRAL,
			"若战争中：本波法国战力 +3；否则国力 +1 且国防/当权派获 +2 VP", "neutral_fleurus", {}, ["once"]),
	]
	for c in cards:
		out[c["id"]] = c
	return out

static func all_cards() -> Dictionary:
	if not _all_cache.is_empty():
		return _all_cache
	var out := {}
	out.merge(home_cards())
	out.merge(era_cards())
	out.merge(neutral_cards())
	out.merge(decree_cards())
	_all_cache = out
	return _all_cache

static func ids_for_era(era: String) -> Array:
	var out := []
	for id in era_cards().keys():
		if era_cards()[id]["era"] == era:
			out.append(id)
	return out

static func neutral_ids() -> Array:
	return neutral_cards().keys()

static func decree_ids() -> Array:
	return decree_cards().keys()
