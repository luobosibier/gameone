extends CanvasLayer
## 文明 6 风格游戏内「革命百科」（Encyclopédie de la Révolution）
## 覆盖：五派势力、15 位历史人物、95 张卡牌/法令/时事、8 位科学家与核心机制词条，支持搜索、图文展示与词条交叉跳转。

const State := preload("res://core/game_state.gd")
const Factions := preload("res://core/factions.gd")
const CardData := preload("res://core/cards/card_data.gd")
const ScholarData := preload("res://core/academy/scholar_data.gd")
const ChronicleTexts := preload("res://scenes/chronicle_text.gd")
const ChronicleArt := preload("res://scenes/chronicle_art.gd")

const BG := Color("#0d1a23f8")
const PANEL := Color("#152530")
const CARD_BG := Color("#1b2e3b")
const PARCHMENT := Color("#232018")
const GOLD := Color("#e4bf74")
const TEXT := Color("#eef0ee")
const DIM := Color("#9fb0b8")
const BORDER := Color("#8a7349")

const FACTION_COLORS := {
	"royalist": Color("#c2b5a2"),
	"constitutionalist": Color("#6198f2"),
	"girondin": Color("#57c987"),
	"jacobin": Color("#f26a57"),
	"hebertist": Color("#f2b445"),
	"neutral": Color("#a9b8be"),
}

const CATEGORIES := [
	{"id": "all", "label": "全部"},
	{"id": "people", "label": "派系与人物"},
	{"id": "events", "label": "历史事件"},
	{"id": "decrees", "label": "法令与时事"},
	{"id": "scholars", "label": "科学院"},
	{"id": "concepts", "label": "机制词条"},
]

const FACTION_INTROS := {
	"royalist": {
		"title": "王党 · 保王派（Les Royalistes）",
		"plate": "louis",
		"rules": "核心机制：前期凭【杜伊勒里宫廷否决】与路易十六阻击议会法令，后期转为【旺代与舒昂圣战】割据西部并牵制法国国力（每控 1 外省令国力 -2）。西部和中部铺设费用 −1 AP，宣传转化与暴动检定 +1。第 4 回合起辩论 −1。法军每败一波，王党获里程碑 +1 VP。\n主动技：【乞求外援】（0 AP，每回合限 1 次，弃 1 牌令干涉 +1）。\n获胜路线：① 联军推进至 3 攻陷巴黎或推进 2 时发动【复辟政变】直接达成【波旁复辟】；② 稳控西部且干涉 ≥4 吃阶段计分 +2 VP 与反革命里程碑。",
		"story": "围绕波旁王室、流亡贵族与拒宣誓教士集结的保守阵营。1789 年后，他们先试图借 1791 年宪法的国王搁置否决权阻挡激进立法；在 1792 年 8 月 10 日王宫陷落与共和国成立后，转向西部旺代起义、舒昂党游击以及科布伦茨流亡军团的外国武装干涉。",
		"related": ["louis16", "marie_antoinette", "mirabeau", "home_royalist_front", "home_royalist_back", "concept_royal_veto", "concept_interference"],
	},
	"constitutionalist": {
		"title": "立宪派 · 斐扬与平原派（Constitutionnels）",
		"plate": "lafayette",
		"rules": "核心机制：天生自带 +2 固定议会票；议会辩论平局有优先权，胜场获里程碑 +1 VP。恐怖轨 ≤2 时通过法令获 +1 VP，《宪法颁布》不重复奖励；第 6 回合热月政变表决中票效翻倍。\n铺设折扣：王宫区与圣日耳曼区 -1 AP，巴黎宣传转化检定 +1；本命卡提供【国民自卫军护盾】与【平原派造王斡旋】。\n阶段奖励：计分回合民心 ≥2 额外 +3 VP。",
		"story": "1789 年制宪议会的缔造者，涵盖拉法耶特、巴伊、西哀士与后来的斐扬派、国民公会平原派（沼泽派）。他们主张立宪限权、保护公民自由与私有财产，在激进风暴中凭借议会关键少数左右政局，最终在热月九日促成恐怖统治终结。",
		"related": ["la_fayette", "bailly", "sieyes", "home_constitutionalist_front", "home_constitutionalist_back", "concept_shield", "concept_thermidor", "concept_popularity"],
	},
	"girondin": {
		"title": "吉伦特派 · 布里索派（Les Girondins）",
		"plate": "brissot",
		"rules": "核心机制：外省新建据点费用 -1 AP；在西南/东南宣传与暴动 +1；执政时开战阈值 +2，主动宣战获 +2 VP，任国防领袖赢下战争波次获里程碑 +2 VP。\n初始本命每次增加 1 民心。第 3 回合起若未开战，本回合开战阈值 +2 并立即判定。仅此次开战时额外获 1 VP。\n进化本命保护吉伦特控制的外省。放置前控制至少 3 个外省时，另获 1 VP。\n获胜路线：掌控高价值外省票仓，借对外战争冲【祖国救星】或终局高分。",
		"story": "以波尔多（吉伦特省）、马赛、里昂等商业港口与外省议员为骨干的共和派。1792 年春由布里索力主对奥宣战以输出革命；1793 年春夏因反对巴黎公社主导全国政治、被山岳派清洗后，在外省掀起短暂的联邦党起义。",
		"related": ["brissot", "madame_roland", "condorcet", "home_girondin_front", "home_girondin_back", "concept_federalism", "concept_national_strength"],
	},
	"jacobin": {
		"title": "雅各宾派 · 山岳派（Les Jacobins）",
		"plate": "robes",
		"rules": "核心机制：全派辩论自带 +1（俱乐部网络），第 3 回合起或击败当权派辩论胜获 +1 VP，执政通过法令 +1 VP；北部、东部及已有影响的巴黎区铺设 -1 AP；外省宣传转化 +1。\n罗伯斯庇尔在场时开战判定 -2；进化本命【救国委员会特派员】可强拆对手、加国力并拿高额 VP，但推高恐怖轨。担任国防领袖每胜一波获里程碑 +2 VP。\n阶段奖励：同时控外省与巴黎区（或第 4/6 回合控 ≥2 区）额外 +3 VP。",
		"story": "依托遍布全国的雅各宾俱乐部通讯网与国民公会左侧“山岳”席位崛起的激进共和派。在 1793–1794 年共和国濒临外敌入侵与内乱肢解的危局中，他们借救国委员会实施全面动员与恐怖统治，挽救了共和国疆土，却也在热月危机中分崩离析。",
		"related": ["robespierre", "danton", "marat", "home_jacobin_front", "home_jacobin_back", "concept_terror", "concept_thermidor", "concept_national_strength"],
	},
	"hebertist": {
		"title": "埃贝尔派 · 无套裤汉与公社（Les Hébertistes）",
		"plate": "hebert",
		"rules": "核心机制：巴黎四区铺设费用 -1 AP（恒为 1 AP），巴黎宣传/暴动 +1；巴黎暴动成功获 +2 VP。\n主动技：【街头骚动】（0 AP，每回合限 1 次，弃 2 牌驱逐巴黎对手 1 点并 +1 己方）。\n进化本命：【无套裤汉武装围困】放置后若持巴黎多数，民心 +1、里程碑 +2 VP、本回合 +5【街头刺刀票】。其他派别执政时，该派民心 −1。\n阶段奖励：持巴黎多数在基础 +3 VP 外再获 +2 VP（可与八月十日、肖梅特叠加）。",
		"story": "扎根巴黎公社、圣安托万工人区与《杜歇老爹报》的激进街头力量。他们代表巴黎无套裤汉对面包限价、严惩囤积与彻底去基督教化的呼声，多次以武装请愿改写国民公会议程，最终在 1794 年春遭救国委员会镇压。",
		"related": ["hebert", "chaumette", "ronsin", "home_hebertist_front", "home_hebertist_back", "concept_paris_majority", "concept_bayonet_votes"],
	},
}

const CONCEPTS := [
	{
		"id": "concept_event_order",
		"title": "他派事件与出牌顺序",
		"subtitle": "谁决定先后，谁选择目标",
		"plate": "bast",
		"rules": "• 用他派时代牌换行动点，必须触发该事件。出牌人选择先结算事件或先用 AP。悬停在台词上可查看顺序和效果。AI 出牌默认先结算事件。\n• 先行动时，用完 AP 或主动结束后，按当时的局势结算事件。已打出的牌不能再弃。\n• 事件的选区、选对手和分支由归属派决定，直接发动事件时也一样。多目标要全部选完才发布纪事。\n• 自派牌、中立牌和本命卡换 AP 不触发事件。密谋、战争支援和资敌也不会触发牌上事件。",
		"example": "立宪派把《科布伦茨流亡军团集结》换成 2 AP。立宪派决定先后，王党决定增援西部、增援东部或抽两张牌。",
		"related": ["mid_coblenz_exiles", "early_bastille", "neutral_total_mobilization", "concept_plot", "concept_news"],
	},
	{
		"id": "concept_news",
		"title": "时事与中立事件",
		"subtitle": "开局时事、各派选区与当权派选区",
		"plate": "fete",
		"rules": "• 每回合开始翻开两张时事。上一张全部结算后才翻下一张，随后补手牌。\n• 《外省丰收》由五派依次选区。每派只能选西部、中部或西南，不同派可以选同一地。\n• 中立时代牌可以当事件打出。《卡诺全面动员令》由当权派选区，即使由别派或 AI 打出也是如此。",
		"example": "王党和吉伦特都选西部时，双方各放置 1 点。等第五派选完，所有玩家都能查看完整结果。",
		"related": ["news_good_harvest", "news_grain_price", "neutral_total_mobilization", "concept_event_order"],
	},
	{
		"id": "concept_decrees",
		"title": "法令表决与持续法令",
		"subtitle": "通过、否决、替换和到期",
		"plate": "par",
		"rules": "• 当权派从两张法令中选择一张提案。赞成票多于反对票才通过。普通否决使当权派民心 −1，王党获里程碑 +1 VP。王室否决另算。\n• 通过后若恐怖轨 ≤2，立宪获里程碑 +1 VP。《宪法颁布》已有专属奖励，不重复发放。若雅各宾当权，另获里程碑 +1 VP。\n• 最多同时生效两条持续法令。第三条通过时，最早一条失效。即时给予的影响、民心和分数不会收回。\n• 《嫌疑犯法令》从通过当次开始检查。若被新法令顶替，当次就不再弃牌。手牌并列最多时按王党、立宪、吉伦特、雅各宾、埃贝尔的顺序取首个非当权派。",
		"example": "依次通过《征兵三十万》《全面最高限价令》和《祖国在危急中》，第一条的国力 +2 随即消失。征兵时王党在西部增加的影响仍然保留。",
		"related": ["decree_conscription", "decree_suspects", "decree_constitution", "concept_royal_veto", "concept_bayonet_votes"],
	},
	{
		"id": "concept_popularity",
		"title": "民心（Popularity）",
		"subtitle": "核心资源 · 上限 5（拉马克可提至 6）",
		"plate": "fete",
		"rules": "民心代表派系在法国公众与舆论中的声望资本，有 4 项直接作用：\n1. 【议会辩论自动重掷】：辩论点数落后且无免费重掷时，若民心 ≥ 2，自动消耗 1 民心重掷 1d6 取新值。\n2. 【战争暗中资敌门槛】：除王党免费外，其他四派暗中资敌必须至少有 1 民心，且每次资敌消耗 1 民心。\n3. 【立宪派阶段计分奖】：第 2、4、6 回合计分时，立宪派只要民心 ≥ 2 即额外 +3 VP。\n4. 【终局 1:1 折算 VP】：第 6 回合结束时，各派剩余每 1 点民心直接计入 +1 VP。",
		"story": "在巴黎街头、报馆沙龙与外省乡村之间，民意既是盾牌也是武器。失去民心的当权者不仅在议会讲坛上孤立无援，在动荡的 1793–1794 年更可能在一夜间被对手与街头群众联手推翻。",
		"related": ["concept_vp", "concept_debate", "lamarck", "faction_constitutionalist"],
	},
	{
		"id": "concept_vp",
		"title": "声望 VP 与里程碑上限",
		"subtitle": "胜负核心 · 34 VP 且领先 ≥6 即时胜",
		"plate": "jeu",
		"rules": "VP（胜利分）决定常规终局胜负：\n• 阶段计分（第 2、4、6 回合末）：按控制外省价值、巴黎区（每区 1 分）、巴黎多数奖（基础 +3）与五派战略加分结算。\n• 里程碑 VP：事件、本命、辩论、法令与战争胜仗给出的即时里程碑 VP，每派每回合上限为 3 VP。\n• 不占里程碑上限的得分：阶段地图计分、科学家研究完成奖励（2–3 VP）、热月政变增减、第 6 回合民心折算与遇难学者残稿（+1 VP）。\n• 【声望压倒】：第 2 或第 4 回合计分后累计 ≥34 VP 且领先次名 ≥6 VP 立即获胜。",
		"story": "革命并非单靠某一场胜利就能定鼎，从制宪会议到热月前夜，能在连续剧变中稳住声望与地盘的派系，才能成为笑到最后的“热月幸存者”。",
		"related": ["concept_popularity", "concept_paris_majority", "concept_academy", "concept_thermidor"],
	},
	{
		"id": "concept_terror",
		"title": "恐怖轨与高恐怖状态",
		"subtitle": "全局轨道 0–5 · ≥3 进入高恐怖",
		"plate": "robes",
		"rules": "恐怖轨范围为 0–5：\n• 当恐怖轨 ≥ 3（或处于第 5 回合，无论恐怖值）时，进入【高恐怖】状态：\n  1. 煽动暴动检定 -1；\n  2. 科学院资助研究掷骰 -1，且触发事故时遇难区间由 1–2 扩大为 1–3。\n• 第 6 回合进入议会阶段时，若恐怖轨 ≥ 3，触发【热月政变表决】，对现任当权派发起倒阁清算。",
		"story": "1793 年秋至 1794 年夏，共和国以“恐怖”作为战时紧急统治手段。革命法庭与嫌疑犯法令震慑了叛乱与通敌者，却也让猜忌吞噬了科学家、温和议员乃至革命者自己。",
		"related": ["concept_thermidor", "faction_jacobin", "robespierre", "late_terror", "late_prairial_law", "decree_amnesty"],
	},
	{
		"id": "concept_thermidor",
		"title": "热月九日政变表决",
		"subtitle": "第 6 回合议会 · 恐怖轨 ≥3 触发",
		"plate": "par",
		"rules": "触发条件：第 6 回合进入 D 议会阶段且恐怖轨 ≥ 3。\n• 弹劾对象：进入第 6 回合议会时正在执政的现任当权派。\n• 投票规则：其余四派依次表决是否推翻；参与推翻的【立宪派】票数翻倍（沼泽平原派倒戈）。反抗总票严格大于当权派执政票即政变成功。\n• 成功后果：原当权派首位在场人物退场、VP -3、民心 -1，恐怖清零；倒戈各派各 +1 VP（立宪另 +1 民心），倒戈中票最多者接掌政权。\n• 失败后果：当权派稳固政权，获 +2 VP。",
		"story": "共和二年热月九日（1794 年 7 月 27 日），感到人人自危的国民公会各派与平原派联合发难，在讲坛上打断罗伯斯庇尔发言并下令将其逮捕，结束了大恐怖时代。",
		"related": ["concept_terror", "faction_constitutionalist", "faction_jacobin", "late_plain_turns", "late_thermidor_connection"],
	},
	{
		"id": "concept_paris_majority",
		"title": "巴黎多数与巴黎四区",
		"subtitle": "首都控制 · 阶段计分核心",
		"plate": "paris",
		"rules": "巴黎分为王宫区、市政区、圣安托万区、圣日耳曼区（各值 1 票、安定 2）。\n• 【巴黎多数】判定：控制至少 2 个巴黎区，且控制区数严格多于其他任何一派（2:2 不算）。\n• 计分收益：第 2/4/6 回合计分时，握有巴黎多数者额外得 +3 VP。触发《八月十日》后，每次只给当次多数派额外 +1 VP。若多数派是埃贝尔，另有 +2 VP，肖梅特还可再加 1 VP。\n• 终局平分时，持有巴黎多数者优先破平，否则再比较议会票数。",
		"story": "1790 年巴黎被划为 48 个选区。谁能控制杜伊勒里宫、市政厅、圣安托万工匠区与左岸圣日耳曼，谁就能在首都街头直接左右国民议会的命运。",
		"related": ["faction_hebertist", "concept_bayonet_votes", "concept_shield", "mid_august_tenth", "chaumette"],
	},
	{
		"id": "concept_bayonet_votes",
		"title": "街头刺刀票与虚拟议会票",
		"subtitle": "议会临时票池",
		"plate": "paris",
		"rules": "• 议会票 = 所控外省价值总和 + 所控巴黎区数 + 立宪固定 2 票 + 本回合虚拟票。\n• 【街头刺刀票】：埃贝尔进化本命《无套裤汉武装围困》在巴黎加点后若持巴黎多数，给予本回合 +5 虚拟票。\n• 虚拟票参与当权争夺、辩论票数加成（每 4 票 +1）、法令投票、热月表决与国防领袖战力（每 5 票 +1），但不影响地图计分与审判路易十六表决。临时虚拟票在回合末清零。《宪法颁布》的票持续到该法令失效。\n• 审判只计外省价值、巴黎区和立宪固定 2 票。死刑票达到反对票即通过。否决时王党民心 +1、里程碑 +1 VP。",
		"story": "1793 年 6 月 2 日，巴黎国民自卫军与无套裤汉携大炮包围国民公会，用刺刀迫使议会交出吉伦特派议员——这就是“街头刺刀票”的历史原型。",
		"related": ["home_hebertist_back", "concept_paris_majority", "faction_hebertist", "home_constitutionalist_back", "mid_louis_trial", "decree_constitution"],
	},
	{
		"id": "concept_national_strength",
		"title": "法国有效国力与对外战争",
		"subtitle": "内战牵制版国力公式",
		"plate": "valmy",
		"rules": "国力公式：基础动员 2 + 非王党控制外省价值总和 − 王党控制外省数 × 2 + 永久/临时修正（最低 1）。巴黎区不提供国力。\n• 若吉伦特开启【联邦自治】且未当权/非国防领袖/未出牌支援，吉伦特所控外省暂不计入国力。\n• 第 3 回合（1792 年）起可开战；联军三波基础强度 10 / 12 / 14（若法军已连胜 2 波，第 3 波联军决战合围额外 +5，变为 19）。\n• 法军战力为 1d6、国力、国防领袖每满 5 票得 1 点、支援及其他修正之和。联军战力为 1d6、波次强度及资敌点数之和。平局法军胜。\n• 胜利时国防领袖获里程碑 +1 VP，吉伦特或雅各宾改得 +2 VP。战败时王党获里程碑 +1 VP，推进轨 +1。巴黎未陷落时原领袖失去至多 2 点影响，并由其他派中议会票最多者接任。\n• 法军三波全胜，国防领袖达成【祖国救星】直胜；联军推进达 3 则王党达成【波旁复辟】直胜。",
		"story": "面对普奥英反法同盟，法国一边动员全国青年与军工生产，一边还要在西部旺代和南方城市平定内乱。后方是否稳固，直接决定了前线军团的胜败。",
		"related": ["concept_interference", "concept_federalism", "mid_valmy", "neutral_total_mobilization", "carnot", "lavoisier"],
	},
	{
		"id": "concept_interference",
		"title": "外国干涉轨与复辟政变",
		"subtitle": "全局轨道 0–8 · 开战与王党线",
		"plate": "louis",
		"rules": "• 范围 0–8，第 2 回合起每回合末自动 +1。\n• 第 3 回合起和平期例行开战判定：2d6 ≤ 干涉 + 修正（吉伦特当权 +2，罗伯斯庇尔在场 -2）即开战；王党当权时例行判定改为干涉 -2 且不开战。\n• 第 3 回合起，立宪、吉伦特和埃贝尔执政时干涉 ≥3 可主动宣战。雅各宾需干涉 ≥5 或罗伯斯庇尔已退场。王党不能主动宣战。\n• 联军正常交战推进至 2 时，王党可发动【复辟政变】：2d6 + 2 + 修正 ≥ 11 直接获胜。",
		"story": "阿尔图瓦伯爵率贵族流亡海外，在科布伦茨与维也纳不断游说欧洲君主武装干涉。从皮尔尼茨宣言到布伦瑞克宣言，外部压力越重，巴黎内部的危机就越尖锐。",
		"related": ["faction_royalist", "concept_national_strength", "late_louis17_royalists", "marie_antoinette"],
	},
	{
		"id": "concept_royal_veto",
		"title": "王室否决权",
		"subtitle": "议会法令拦截 · 王权存续期间有效",
		"plate": "louis",
		"rules": "• 王党持有本回合【王室否决权】时，议会中原本票数通过的法令会自动作废，且干涉轨 +1、王党获里程碑 +2 VP。\n• 历史制约：一旦触发《八月十日攻占杜伊勒里宫》、《废除王权·共和国宣告》或处决路易十六，王党本命卡立即进化，《国王行使搁置否决权》不再赋予王室否决权，改为干涉 +1、西部 +1。该牌在结算时判断王权状态。此前已取得的本回合否决权仍有效，不会叠加多次奖励。",
		"story": "1791 年宪法赋予路易十六搁置否决权，他借此挡下了针对流亡贵族和拒宣誓教士的法令，被愤怒的巴黎人讽刺为“否决先生”。1792 年 8 月 10 日起义与 9 月 21 日建国彻底终结了这一特权。",
		"related": ["home_royalist_front", "early_royal_veto", "louis16", "mid_august_tenth", "mid_republic_declared", "mid_louis_trial"],
	},
	{
		"id": "concept_federalism",
		"title": "外省联邦自治",
		"subtitle": "吉伦特专属态势 · 本回合有效",
		"plate": "france",
		"rules": "• 开启本回合【联邦自治】后，吉伦特派控制的外省免疫他派 1 AP 宣传转化、2 AP 宣传瓦解及事件针对性清除（不防 3 AP 煽动暴动）。\n• 若吉伦特既不当权也非国防领袖，且本波战争未出牌支援法国，其所控外省暂不计入法国有效国力。\n• 回合末自动清除。",
		"story": "1793 年夏，波尔多、马赛、里昂等外省城市抗议巴黎街头逮捕吉伦特议员，宣布拒绝服从山岳派主导的国民公会，史称“联邦党起义”。",
		"related": ["home_girondin_back", "mid_federalist_rebellion", "late_provincial_resistance", "faction_girondin", "concept_national_strength"],
	},
	{
		"id": "concept_shield",
		"title": "国民自卫军护盾（秩序护盾）",
		"subtitle": "立宪专属态势 · 保护单个巴黎区",
		"plate": "lafayette",
		"rules": "• 由立宪本命《一七九一年宪政护盾》或晚期卡《温和资产阶级自卫军重整》部署在选定巴黎区。\n• 本回合内该区免疫其他派系的煽动暴动、宣传转化、宣传瓦解与埃贝尔【街头骚动】。\n• 受保护区内有对手时，埃贝尔的《杜歇老爹的街头怒火》不能选该区。护盾也能阻挡针对最强对手的移除，但不能阻挡直接点名清空影响的事件。\n• 全图同一时间仅存在一个护盾区，回合末自动清除。",
		"story": "巴士底狱陷落后组建的巴黎国民自卫军由有产市民构成，拉法耶特希望依靠这支武装在王权与激进街头之间维系立宪秩序。",
		"related": ["home_constitutionalist_front", "late_national_guard_remnant", "la_fayette", "concept_paris_majority"],
	},
	{
		"id": "concept_plot",
		"title": "密谋与秘密资助",
		"subtitle": "每派每回合限 1 次 · 规避他派事件",
		"plate": "assignat",
		"rules": "打出手里的时代牌时，每派每回合可使用 1 次密谋，彻底绕过该牌事件（包括对手的 ★ 唯一强牌）：\n1. 【政治周转】：获 2 AP；\n2. 【秘密资助】：获 1 AP，并立即对名下一名在场学者免费研究 1 次（不占每名学者每回合 2 次常规名额）。\n• 《杜伊勒里宫廷密信》使王党本回合两种密谋都多得 1 AP。《全国结盟节庆》只奖励首张当行动点打出的牌，不奖励密谋。\n• 本命卡不可用于密谋；密谋牌面朝下进入密谋堆，牌库重洗时回到主牌堆。",
		"story": "在派系倾轧的革命政治里，把对手精心准备的议题压进抽屉、暗中调拨经费支持己方人马与学者，是避免替敌人做嫁衣的关键手腕。",
		"related": ["concept_academy", "early_counterrev_letters"],
	},
	{
		"id": "concept_academy",
		"title": "法兰西科学院与学者系统",
		"subtitle": "双学者槽 · 科研成果与遇难风险",
		"plate": "science",
		"rules": "• 开局每派随机分得 1 名学者，展示区另有 3 名可花 2 AP 延揽（每派上限 2 槽，遇难才空出名额）。\n• 1 AP 资助研究（每名学者每回合最多常规研究 2 次）：掷 1d6（高恐怖 -1），6 进 2 格、4–5 进 1 格、2–3 不动、≤1 触发迫害事故（掷 1d6：1–2 遇难［高恐怖 1–3］民心 -2，已有 ≥2 格则终局残稿 +1 VP；平时 3–4、高恐怖时仅 4 流亡，民心 -1，待大赦回归。5–6 无事）。\n• 完成进度立即拿 2–3 VP（不占里程碑上限）、1–2 民心与永久专属增益；溢出格数转为民心。",
		"story": "大革命动荡与启蒙理性并行：拉瓦锡、拉格朗日、拉普拉斯、蒙日、卡诺、德朗布尔与梅尚、拉马克、沙普在革命烽火中奠定了现代化学、度量衡、光学电报与军事工程的基础。",
		"related": ["lavoisier", "lagrange", "laplace", "monge", "carnot", "delambre", "lamarck", "chappe", "concept_plot"],
	},
	{
		"id": "concept_debate",
		"title": "议会辩论与人物辩才",
		"subtitle": "D 议会阶段 · 票少两派先发难",
		"plate": "par",
		"rules": "• 议会票最少的两派依次获得挑战权，可向同区有影响的对手发难；每名在场人物每回合最多辩论 1 次（发动过主动技翻面的人物仍可辩论，只有退场才不能）。\n• 比较：1d6 + 人物辩才 + 每满 4 议会票 +1 + 修正（雅各宾 +1，王党第 4 回合起 -1）。\n• 落后时优先触发免费重掷（拉格朗日/拉普拉斯/丹东），否则民心 ≥2 自动烧 1 民心重掷。\n• 拒绝应战时挑战者民心 +1。战平时，立宪和已发动孔多塞的吉伦特享有优先权，双方都有优先权则挑战者胜，均无则无人获胜。\n• 胜者获得任意区 +1 影响、+1 民心（击败当权派再 +1 民心）；立宪胜或雅各宾（第 3 回合起/击败当权）胜另获里程碑 +1 VP。",
		"story": "从马术厅到杜伊勒里剧院，大革命的命运无数次在讲坛的慷慨陈词与嘘声中发生逆转。罗伯斯庇尔、丹东、米拉波与布里索的演说就是他们的武器。",
		"related": ["concept_popularity", "robespierre", "danton", "mirabeau", "condorcet", "lagrange"],
	},
	{
		"id": "concept_war",
		"title": "宣传攻势、瓦解与煽动暴动",
		"subtitle": "地图三大对抗动作",
		"plate": "bast",
		"rules": "• 【铺设影响】（1–2 AP）：外省新建 2 AP / 增援 1 AP，巴黎 2 AP，受各派主场折扣减 1（最低 1 AP）。\n• 【宣传攻势·转化】（1 AP）：须己方在场且对手控制。1d6 + 己方影响 + 修正 ≥ 控制方影响 + 安定 + 1，则对手 -1、己方 +1。\n• 【宣传攻势·瓦解】（2 AP）：须己方在场，稳定移除当地最强对手 1 点（不掷骰）。\n• 【煽动暴动】（3 AP，每回合限 1 次）：目标为对手控制区。1d6 + 己方影响 + 修正（高恐怖 -1）> 安定 × 2 即成功。超出门槛多少就移除至多多少点守方影响。清空后每剩 2 点差值可进驻 1 点，最多等于移除数。失败时当地己方影响 −1，最低为 0。巴黎暴动必令干涉 +1，王党成功另加 1。",
		"story": "俱乐部宣传、街头小册子、纠察队与武装起义，共同构成了大革命时期争夺巴黎街区与外省城镇控制权的主要手段。",
		"related": ["concept_shield", "concept_federalism", "concept_terror", "laplace"],
	},
]

const KEYWORD_LINKS := [
	["虚拟票", "concept_bayonet_votes"],
	["虚拟议会票", "concept_bayonet_votes"],
	["法令", "concept_decrees"],
	["护盾", "concept_shield"],
	["开战阈值", "concept_interference"],
	["街头刺刀票", "concept_bayonet_votes"],
	["巴黎多数", "concept_paris_majority"],
	["王室否决", "concept_royal_veto"],
	["联邦自治", "concept_federalism"],
	["国民自卫军护盾", "concept_shield"],
	["秩序护盾", "concept_shield"],
	["热月", "concept_thermidor"],
	["恐怖轨", "concept_terror"],
	["干涉轨", "concept_interference"],
	["国力", "concept_national_strength"],
	["民心", "concept_popularity"],
	["里程碑", "concept_vp"],
	["密谋", "concept_plot"],
	["学者", "concept_academy"],
	["辩论", "concept_debate"],
	["暴动", "concept_war"],
	["路易十六", "louis16"],
	["玛丽·安托瓦内特", "marie_antoinette"],
	["米拉波", "mirabeau"],
	["拉法耶特", "la_fayette"],
	["巴伊", "bailly"],
	["西哀士", "sieyes"],
	["布里索", "brissot"],
	["罗兰夫人", "madame_roland"],
	["孔多塞", "condorcet"],
	["罗伯斯庇尔", "robespierre"],
	["丹东", "danton"],
	["马拉", "marat"],
	["肖梅特", "chaumette"],
	["隆桑", "ronsin"],
	["拉瓦锡", "lavoisier"],
	["拉格朗日", "lagrange"],
	["拉普拉斯", "laplace"],
	["蒙日", "monge"],
	["卡诺", "carnot"],
	["德朗布尔", "delambre"],
	["拉马克", "lamarck"],
	["沙普", "chappe"],
]

var _entries: Dictionary = {}
var _order: Array[String] = []
var _category := "all"
var _current_id := ""
var _history: Array[String] = []
var _history_idx := -1

var _backdrop: ColorRect
var _panel: PanelContainer
var _cat_buttons: Dictionary = {}
var _search: LineEdit
var _count_label: Label
var _list_box: VBoxContainer
var _list_buttons: Dictionary = {}
var _back_btn: Button
var _fwd_btn: Button

var _detail_title: Label
var _detail_meta: Label
var _art_frame: PanelContainer
var _art_rect: TextureRect
var _art_caption: Label
var _rules_rtl: RichTextLabel
var _story_rtl: RichTextLabel
var _story_heading: Label
var _links_rtl: RichTextLabel
var _detail_scroll: ScrollContainer

func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_database()
	_build_ui()
	_rebuild_list()
	if not _order.is_empty():
		_select_entry(_order[0], false)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_panel()
		get_viewport().set_input_as_handled()

func open_entry(entry_id := "") -> void:
	show()
	if entry_id != "":
		var resolved := _resolve_id(entry_id)
		if resolved != "":
			_set_category("all")
			_search.text = ""
			_rebuild_list()
			_select_entry(resolved, true)
			return
	if _current_id == "" and not _order.is_empty():
		_select_entry(_order[0], true)

func close_panel() -> void:
	hide()

func has_entry(entry_id: String) -> bool:
	return _resolve_id(entry_id) != ""

func entry_count() -> int:
	return _entries.size()

func _resolve_id(raw: String) -> String:
	if _entries.has(raw):
		return raw
	if _entries.has("faction_" + raw):
		return "faction_" + raw
	if raw == "thermidor":
		return "concept_thermidor"
	if raw == "battle" or raw == "declaration":
		return "concept_national_strength"
	if raw == "restoration":
		return "concept_interference"
	if raw == "debate":
		return "concept_debate"
	if raw == "beg_aid":
		return "faction_royalist"
	if raw == "street_agitate":
		return "faction_hebertist"
	return ""

func _add_entry(e: Dictionary) -> void:
	var id := str(e.get("id", ""))
	if id == "" or _entries.has(id):
		return
	_entries[id] = e
	_order.append(id)

func _build_database() -> void:
	_entries.clear()
	_order.clear()

	# 1. 五大派系
	for fid in State.FACTION_IDS:
		var fi: Dictionary = FACTION_INTROS[fid]
		_add_entry({
			"id": "faction_" + fid,
			"category": "people",
			"title": fi.title,
			"subtitle": "可扮演派系",
			"faction": fid,
			"plate": fi.plate,
			"rules": fi.rules,
			"story": fi.story,
			"related": fi.related,
		})

	# 2. 15 位历史人物
	var person_plates := {
		"louis16": "louis", "marie_antoinette": "louis", "mirabeau": "jeu",
		"la_fayette": "lafayette", "bailly": "jeu", "sieyes": "jeu",
		"brissot": "brissot", "madame_roland": "par", "condorcet": "par",
		"robespierre": "robes", "danton": "par", "marat": "paris",
		"hebert": "hebert", "chaumette": "paris", "ronsin": "marche",
	}
	for fid in State.FACTION_IDS:
		var fname := str(State.FACTION_NAMES[fid])
		for pid in State.FACTION_PERSONS[fid]:
			var info: Dictionary = Factions.token_info(fid, pid)
			var story_arr: Array = ChronicleTexts.STORIES.get(pid, ["par", "", "暂无史料。", ""])
			var rel: Array = ["faction_" + fid, "concept_debate"]
			_add_entry({
				"id": pid,
				"category": "people",
				"title": str(info.get("name", pid)),
				"subtitle": "%s · 人物算子 · 辩才 %d" % [fname, int(info.get("eloquence", 0))],
				"faction": fid,
				"plate": person_plates.get(pid, story_arr[0]),
				"rules": "归属：%s　｜　辩才：%d\n一次性主动技（0 AP，每局一次，翻面后仍可参加辩论）：\n%s" % [
					fname, int(info.get("eloquence", 0)), str(info.get("ability", ""))
				],
				"story": str(story_arr[2]),
				"related": rel,
			})

	# 3. 10 面本命卡 + 63 张时代历史事件卡
	var all_cards: Dictionary = CardData.all_cards()
	var era_names := {
		"home": "本命卡", "early": "早期时代牌（1789–1791）",
		"mid": "中期时代牌（1792–1793）", "late": "晚期时代牌（1793–1794）",
		"decree": "议会法令", "neutral": "全国时事",
	}
	for cid in all_cards.keys():
		var c: Dictionary = all_cards[cid]
		var era := str(c.get("era", ""))
		var cat := "decrees" if (era == "decree" or era == "neutral") else "events"
		var fid := str(c.get("faction", "neutral"))
		var fname := str(State.FACTION_NAMES.get(fid, "中立"))
		var tags: Array = c.get("tags", [])
		var tag_parts: Array[String] = []
		if "home" in tags:
			tag_parts.append("进化形态" if "evolved" in tags else "初始形态")
			tag_parts.append("每回合回手")
		if "once" in tags:
			tag_parts.append("★ 唯一历史事件（触发后移出本局）")
		if "persistent" in tags:
			tag_parts.append("持续法令（全图最多 2 条）")
		var ap_txt := ("%d AP" % int(c.get("ap", 0))) if int(c.get("ap", 0)) > 0 else "无 AP"
		var sub := "%s · %s · %s" % [era_names.get(era, era), fname, ap_txt]
		var story_arr: Array = ChronicleTexts.STORIES.get(cid, ["par", "", "暂无史料。", ""])
		var rel: Array = []
		if fid in State.FACTION_IDS:
			rel.append("faction_" + fid)
		if era in ["early", "mid", "late"]:
			rel.append("concept_event_order" if fid in State.FACTION_IDS else "concept_news")
		elif era == "decree":
			rel.append("concept_decrees")
		elif era == "neutral":
			rel.append("concept_news")
		var rules_txt := "类型：%s　｜　归属：%s　｜　行动点：%s" % [era_names.get(era, era), fname, ap_txt]
		if not tag_parts.is_empty():
			rules_txt += "\n标签：" + " · ".join(tag_parts)
		rules_txt += "\n\n【实际效果】\n" + str(c.get("text", ""))
		_add_entry({
			"id": cid,
			"category": cat,
			"title": str(c.get("name", cid)),
			"subtitle": sub,
			"faction": fid,
			"plate": str(story_arr[0]),
			"rules": rules_txt,
			"story": str(story_arr[2]),
			"related": rel,
		})

	# 4. 8 位科学家
	var scholar_buff_desc := {
		"lavoisier": "法国国力永久 +1。",
		"lagrange": "每场议会辩论落后时，自动免费重掷一次取新值。",
		"laplace": "研究修正后掷出 2 或更低、宣传转化失败、暴动失败时自动重掷，三者每回合共用一次。辩论落后另有免费重掷。",
		"monge": "出牌支援法国时，该波法军战力额外 +2。",
		"carnot": "法国国力永久 +1；若资助派任国防领袖，每波法军再 +1。",
		"delambre": "法国国力永久 +1。",
		"lamarck": "资助派民心上限从 5 提升至 6。",
		"chappe": "只要本波未资敌，法军自动获得 +1 免费支援。",
	}
	for sid in ScholarData.scholar_ids():
		var si: Dictionary = ScholarData.info(sid)
		var story_arr: Array = ChronicleTexts.STORIES.get(sid, ["science", "", "暂无史料。", ""])
		var rules_txt := "领域：%s　｜　研究进度：%d 格\n完工奖励：%d VP（不占里程碑上限）、+%d 民心\n常驻成果：%s" % [
			str(si.get("field", "")), int(si.get("track", 3)), int(si.get("vp", 2)), int(si.get("pop", 1)),
			str(scholar_buff_desc.get(sid, ""))
		]
		_add_entry({
			"id": sid,
			"category": "scholars",
			"title": str(si.get("name", sid)),
			"subtitle": "科学家 · %s · %d 格" % [str(si.get("field", "")), int(si.get("track", 3))],
			"faction": "neutral",
			"plate": str(story_arr[0]),
			"rules": rules_txt,
			"story": str(story_arr[2]),
			"related": ["concept_academy", "concept_plot"],
		})

	# 5. 核心机制词条
	for c in CONCEPTS:
		_add_entry({
			"id": c.id,
			"category": "concepts",
			"title": c.title,
			"subtitle": c.subtitle,
			"faction": "neutral",
			"plate": c.plate,
			"rules": c.rules,
			"story": c.get("story", c.get("example", "")),
			"is_example": c.has("example"),
			"related": c.related,
		})

	# 6. 自动补全关键词交叉链接（让百科呈现文明 6 式的网状跳转）
	for eid in _order:
		var e: Dictionary = _entries[eid]
		var rel: Array = (e.get("related", []) as Array).duplicate()
		var blob: String = str(e.title) + " " + str(e.rules) + " " + str(e.story)
		for pair in KEYWORD_LINKS:
			var kw: String = pair[0]
			var target: String = pair[1]
			if target != eid and _entries.has(target) and kw in blob and not (target in rel):
				rel.append(target)
		e["related"] = rel

func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = Color("#060e16cc")
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close_panel()
	)
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(1120, 720)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	sb.shadow_size = 18
	sb.shadow_color = Color("#000000aa")
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	_panel.add_child(root_v)

	# 顶栏：标题 + 历史前后跳转 + 关闭
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root_v.add_child(top)
	var title := Label.new()
	title.text = "革命百科  ·  Encyclopédie de la Révolution"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	_back_btn = Button.new()
	_back_btn.text = " ← 上一条 "
	_back_btn.disabled = true
	_back_btn.pressed.connect(_go_back)
	top.add_child(_back_btn)

	_fwd_btn = Button.new()
	_fwd_btn.text = " 下一条 → "
	_fwd_btn.disabled = true
	_fwd_btn.pressed.connect(_go_forward)
	top.add_child(_fwd_btn)

	var close_btn := Button.new()
	close_btn.text = "  关闭  Esc  "
	close_btn.pressed.connect(close_panel)
	top.add_child(close_btn)

	# 分类栏
	var cats := HBoxContainer.new()
	cats.add_theme_constant_override("separation", 6)
	root_v.add_child(cats)
	for cat in CATEGORIES:
		var b := Button.new()
		b.text = "  %s  " % cat.label
		b.toggle_mode = true
		b.add_theme_color_override("font_pressed_color", GOLD)
		b.pressed.connect(_set_category.bind(cat.id))
		cats.add_child(b)
		_cat_buttons[cat.id] = b
	_cat_buttons["all"].set_pressed_no_signal(true)

	root_v.add_child(HSeparator.new())

	# 主体左右分栏
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_v.add_child(body)

	# 左侧目录栏
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 308
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)

	_search = LineEdit.new()
	_search.placeholder_text = "搜索人物、事件、科学家、术语…"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t): _rebuild_list())
	left.add_child(_search)

	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 12)
	_count_label.add_theme_color_override("font_color", DIM)
	left.add_child(_count_label)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(list_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	list_scroll.add_child(_list_box)

	body.add_child(VSeparator.new())

	# 右侧百科正文区
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_detail_scroll)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	_detail_scroll.add_child(right)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 16)
	right.add_child(head_row)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 4)
	head_row.add_child(title_col)

	_detail_title = Label.new()
	_detail_title.add_theme_font_size_override("font_size", 24)
	_detail_title.add_theme_color_override("font_color", GOLD)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_col.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.add_theme_font_size_override("font_size", 13)
	_detail_meta.add_theme_color_override("font_color", DIM)
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_col.add_child(_detail_meta)

	# 右上插画框
	_art_frame = PanelContainer.new()
	var af_sb := StyleBoxFlat.new()
	af_sb.bg_color = Color("#1b2226")
	af_sb.border_color = BORDER
	af_sb.set_border_width_all(1)
	af_sb.set_content_margin_all(6)
	_art_frame.add_theme_stylebox_override("panel", af_sb)
	head_row.add_child(_art_frame)
	var art_v := VBoxContainer.new()
	art_v.add_theme_constant_override("separation", 4)
	_art_frame.add_child(art_v)
	_art_rect = TextureRect.new()
	_art_rect.custom_minimum_size = Vector2(180, 128)
	_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_v.add_child(_art_rect)
	_art_caption = Label.new()
	_art_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_art_caption.add_theme_font_size_override("font_size", 11)
	_art_caption.add_theme_color_override("font_color", DIM)
	art_v.add_child(_art_caption)

	# 规则与效果卡片
	var rules_panel := PanelContainer.new()
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = CARD_BG
	rsb.border_color = GOLD
	rsb.border_width_left = 4
	rsb.set_corner_radius_all(4)
	rsb.set_content_margin_all(14)
	rules_panel.add_theme_stylebox_override("panel", rsb)
	right.add_child(rules_panel)
	var rules_v := VBoxContainer.new()
	rules_v.add_theme_constant_override("separation", 6)
	rules_panel.add_child(rules_v)
	var rh := Label.new()
	rh.text = "游戏规则与机制"
	rh.add_theme_font_size_override("font_size", 14)
	rh.add_theme_color_override("font_color", GOLD)
	rules_v.add_child(rh)
	_rules_rtl = _make_rtl(14, TEXT)
	rules_v.add_child(_rules_rtl)

	# 历史背景卡片
	var story_panel := PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = PARCHMENT
	ssb.border_color = Color("#6e5b3b")
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(4)
	ssb.set_content_margin_all(14)
	story_panel.add_theme_stylebox_override("panel", ssb)
	right.add_child(story_panel)
	var story_v := VBoxContainer.new()
	story_v.add_theme_constant_override("separation", 6)
	story_panel.add_child(story_v)
	_story_heading = Label.new()
	_story_heading.add_theme_font_size_override("font_size", 14)
	_story_heading.add_theme_color_override("font_color", Color("#dfc285"))
	story_v.add_child(_story_heading)
	_story_rtl = _make_rtl(14, Color("#e9dfcb"))
	story_v.add_child(_story_rtl)

	# 相关词条交叉链接
	var link_panel := PanelContainer.new()
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = PANEL
	lsb.border_color = Color("#3a4e5a")
	lsb.set_border_width_all(1)
	lsb.set_corner_radius_all(4)
	lsb.set_content_margin_all(12)
	link_panel.add_theme_stylebox_override("panel", lsb)
	right.add_child(link_panel)
	var link_v := VBoxContainer.new()
	link_v.add_theme_constant_override("separation", 6)
	link_panel.add_child(link_v)
	var lh := Label.new()
	lh.text = "相关条目（点击直接跳转）"
	lh.add_theme_font_size_override("font_size", 13)
	lh.add_theme_color_override("font_color", GOLD)
	link_v.add_child(lh)
	_links_rtl = _make_rtl(14, TEXT)
	link_v.add_child(_links_rtl)

func _make_rtl(px: int, color: Color) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.selection_enabled = true
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", px)
	r.add_theme_color_override("default_color", color)
	r.add_theme_constant_override("line_separation", 4)
	r.meta_clicked.connect(_on_meta_clicked)
	return r

func _set_category(cat_id: String) -> void:
	_category = cat_id
	for k in _cat_buttons.keys():
		(_cat_buttons[k] as Button).set_pressed_no_signal(k == cat_id)
	_rebuild_list()

func _rebuild_list() -> void:
	for c in _list_box.get_children():
		c.queue_free()
	_list_buttons.clear()
	var kw := _search.text.strip_edges().to_lower()
	var shown := 0
	for eid in _order:
		var e: Dictionary = _entries[eid]
		if _category != "all" and str(e.category) != _category:
			continue
		if kw != "":
			var hay := (str(e.title) + " " + str(e.subtitle) + " " + str(e.rules) + " " + str(e.story)).to_lower()
			if not (kw in hay):
				continue
		shown += 1
		var b := Button.new()
		b.text = str(e.title)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 32)
		b.tooltip_text = str(e.subtitle)
		var fcol: Color = FACTION_COLORS.get(str(e.faction), TEXT)
		b.add_theme_color_override("font_color", GOLD if eid == _current_id else fcol.lightened(0.25))
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(_select_entry.bind(eid, true))
		_list_box.add_child(b)
		_list_buttons[eid] = b
	_count_label.text = "共 %d 条条目" % shown

func _select_entry(entry_id: String, record_history: bool) -> void:
	if not _entries.has(entry_id):
		return
	if record_history and entry_id != _current_id:
		if _history_idx < _history.size() - 1:
			_history = _history.slice(0, _history_idx + 1)
		_history.append(entry_id)
		_history_idx = _history.size() - 1
	_current_id = entry_id
	_back_btn.disabled = _history_idx <= 0
	_fwd_btn.disabled = _history_idx < 0 or _history_idx >= _history.size() - 1

	var e: Dictionary = _entries[entry_id]
	_detail_title.text = str(e.title)
	_detail_meta.text = str(e.subtitle)

	var plate := str(e.get("plate", ""))
	if ChronicleArt.PICTURES.has(plate):
		var pic: Array = ChronicleArt.PICTURES[plate]
		_art_rect.texture = pic[0]
		_art_caption.text = str(pic[1])
		_art_frame.show()
	else:
		_art_frame.hide()

	_rules_rtl.text = _escape_bbcode(str(e.rules))
	_story_heading.text = "结算示例" if e.get("is_example", false) else "历史背景"
	_story_rtl.text = _escape_bbcode(str(e.story))

	var link_parts: Array[String] = []
	for raw_rel in e.get("related", []):
		var rid := str(raw_rel)
		if _entries.has(rid):
			var rtitle := _escape_bbcode(str(_entries[rid].title))
			link_parts.append("[url=%s][color=#e4bf74][u]%s[/u][/color][/url]" % [rid, rtitle])
	_links_rtl.text = "　·　".join(link_parts) if not link_parts.is_empty() else "[color=#8899a2]暂无关联条目[/color]"

	for eid in _list_buttons.keys():
		var btn: Button = _list_buttons[eid]
		var fcol: Color = FACTION_COLORS.get(str(_entries[eid].faction), TEXT)
		btn.add_theme_color_override("font_color", GOLD if eid == _current_id else fcol.lightened(0.25))
	_detail_scroll.scroll_vertical = 0

func _on_meta_clicked(meta) -> void:
	var target := _resolve_id(str(meta))
	if target != "":
		_select_entry(target, true)

func _go_back() -> void:
	if _history_idx > 0:
		_history_idx -= 1
		_select_entry(_history[_history_idx], false)

func _go_forward() -> void:
	if _history_idx >= 0 and _history_idx < _history.size() - 1:
		_history_idx += 1
		_select_entry(_history[_history_idx], false)

static func _escape_bbcode(s: String) -> String:
	return s.replace("[", "［").replace("]", "］")
