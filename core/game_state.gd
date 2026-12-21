extends RefCounted
## 阶段 1 / v3.0：游戏状态纯数据模型（不含任何规则判定/胜负判断）。
## 目标：可序列化（JSON）、可快照/恢复；后续所有规则模块只读写本模型。
## 对齐规则：热月前夜 v3.0（双面本命卡、恐怖轨、双学者槽、渐进混洗牌堆、专属里程碑限额）。

# ---------- 常量 ----------
const RULES_REF := "热月前夜 v3.0"

const FACTION_IDS := ["royalist", "constitutionalist", "girondin", "jacobin", "hebertist"]
const FACTION_NAMES := {
	"royalist": "王党", "constitutionalist": "立宪派", "girondin": "吉伦特派",
	"jacobin": "雅各宾派", "hebertist": "埃贝尔派",
}

# 六大外省：value=控制价值/议会票数/记分价值，stable=安定值（夺控行动用）
const REGIONS := {
	"north": {"name": "北部", "value": 3, "stable": 3},
	"east": {"name": "东部", "value": 3, "stable": 3},
	"west": {"name": "西部", "value": 3, "stable": 3},
	"southwest": {"name": "西南", "value": 2, "stable": 2},
	"southeast": {"name": "东南", "value": 3, "stable": 3},
	"center": {"name": "中部", "value": 2, "stable": 2},
}

# 巴黎四区（安定值 2，记分与议会票数每区 +1）
const DISTRICTS := {
	"paris_tuileries": {"name": "王宫区", "stable": 2},
	"paris_commune": {"name": "市政区", "stable": 2},
	"paris_saint_antoine": {"name": "圣安托万区", "stable": 2},
	"paris_saint_germain": {"name": "圣日耳曼区", "stable": 2},
}

const ERA_IDS := ["early", "mid", "late"]
const MILESTONE_TURN_CAP := 3

# Per-faction person token ids (names/eloquence/abilities live in core/factions.gd)
const FACTION_PERSONS := {
	"royalist": ["louis16", "marie_antoinette", "mirabeau"],
	"constitutionalist": ["la_fayette", "bailly", "sieyes"],
	"girondin": ["brissot", "madame_roland", "condorcet"],
	"jacobin": ["robespierre", "danton", "marat"],
	"hebertist": ["hebert", "chaumette", "ronsin"],
}

# ---------- 字段 ----------
var version := "3.0.0"
var rules_ref := RULES_REF
var rng_seed := 20260905
var game_ended := false

func game_over() -> bool:
	return game_ended or round > 6 or enemy_advance >= 3 or (war.get("at_war", false) and int(war.get("current_wave", 0)) >= 3)

var round := 1
var phase := "SETUP"
var interference := 1          # 干涉轨 0-8
var enemy_advance := 0         # 敌军推进轨 0-3
var national_strength_mod := 0 # 国力修正轨（可为负）
var terror := 0                # v3.0 恐怖轨 0-5（≥3 为恐怖高压，第 6 回合触发热月表决）
var popularity := {}           # faction -> int（民心 0..5，拉马克成果可至 6）
var vp := {}                   # faction -> int（声望轨累计）
var milestone_vp_turn := {}    # faction -> int（本回合已获专属里程碑 VP，上限 3）
var influence := {}            # area_id -> {faction: int}
var hands := {}                # faction -> Array[String]（时代手牌卡 id）
var home_ready := {}           # faction -> bool（本命卡本回合是否可用）
var home_evolved := {}         # faction -> bool（本命卡是否已进化至背面）
var main_draw: Array = []      # v3.0 渐进混洗主抽牌堆
var main_discard: Array = []   # v3.0 主弃牌堆
var removed_cards: Array = []  # v3.0 已触发移出本局的 ★ 唯一历史事件
var era_draw := {}             # era -> Array[String]（待注入的中/晚期牌库）
var era_discard := {}          # era -> Array[String]（兼容字段）
var neutral_draw: Array = []
var neutral_discard: Array = []
var decree_draw: Array = []
var decree_discard: Array = []
var active_decrees: Array = []
var plot_pile: Array = []      # 密谋牌：面朝下，回洗时混入主牌堆
var ruling := "constitutionalist"
var defense_leader := ""
var war := {"at_war": false, "current_wave": 0, "waves": [10, 12, 14]}
var terror_active := false     # 兼容开关（当 terror >= 3 或特定恐怖效果生效时为真）
var scoring_mode := "v2"
var scholars_assigned := {}    # faction -> 首名活跃 scholar_id（兼容旧接口）
var scholars_list := {}        # faction -> Array[String]（v3.0 双学者槽，上限 2）
var scholar_display: Array = []
var scholar_exile: Array = []
var scholar_research := {}     # scholar_id -> 研究进度 int
var scholar_completed := {}
var scholar_owner := {}
var scholar_removed := {}
var modifiers: Array = []
var person_states := {}        # faction -> {token_id: {flipped, removed, debated}}
var player_assignments := {}
var hebertist_proxy := ""
var paris_shield := ""         # v3.0 立宪派本回合秩序护盾保护的巴黎区
var federalist_autonomy := false # v3.0 吉伦特派本回合是否开启外省联邦自治
var thermidor_done := false    # v3.0 第 6 回合热月政变表决是否已执行

# ---------- 构造 ----------
static func create_default():
	var script := load("res://core/game_state.gd")
	var s = script.new()
	s.configure_default()
	return s

func configure_default() -> void:
	version = "3.0.0"
	rules_ref = RULES_REF
	rng_seed = 20260905
	game_ended = false
	round = 1
	phase = "SETUP"
	interference = 1
	enemy_advance = 0
	national_strength_mod = 0
	terror = 0
	ruling = "constitutionalist"
	defense_leader = ""
	war = {"at_war": false, "current_wave": 0, "waves": [10, 12, 14]}
	terror_active = false
	scoring_mode = "v2"
	paris_shield = ""
	federalist_autonomy = false
	thermidor_done = false
	popularity = {}
	vp = {}
	milestone_vp_turn = {}
	hands = {}
	home_ready = {}
	home_evolved = {}
	scholars_assigned = {}
	scholars_list = {}
	for f in FACTION_IDS:
		popularity[f] = 1
		vp[f] = 0
		milestone_vp_turn[f] = 0
		hands[f] = []
		home_ready[f] = true
		home_evolved[f] = false
		scholars_assigned[f] = ""
		scholars_list[f] = []
	influence = {}
	for area in REGIONS.keys():
		influence[area] = _zero_influence()
	for d in DISTRICTS.keys():
		influence[d] = _zero_influence()
	main_draw = []
	main_discard = []
	removed_cards = []
	era_draw = {}
	era_discard = {}
	for era in ERA_IDS:
		era_draw[era] = []
		era_discard[era] = []
	neutral_draw = []
	neutral_discard = []
	decree_draw = []
	decree_discard = []
	active_decrees = []
	plot_pile = []
	scholar_display = []
	scholar_exile = []
	scholar_research = {}
	scholar_completed = {}
	scholar_owner = {}
	scholar_removed = {}
	player_assignments = {}
	hebertist_proxy = ""
	modifiers = []
	person_states = {}
	for f in FACTION_IDS:
		person_states[f] = {}
		for pid in FACTION_PERSONS[f]:
			person_states[f][pid] = {"flipped": false, "removed": false, "debated": false}
	# 初始影响力（v3.0 设置表）
	_add_influence("west", "royalist", 2)
	_add_influence("paris_tuileries", "constitutionalist", 2)
	_add_influence("north", "constitutionalist", 1)
	_add_influence("southwest", "girondin", 2)
	_add_influence("southeast", "girondin", 1)
	_add_influence("paris_commune", "jacobin", 1)
	_add_influence("east", "jacobin", 1)
	_add_influence("north", "jacobin", 1)
	_add_influence("paris_saint_antoine", "hebertist", 2)
	_add_influence("paris_commune", "hebertist", 1)

func _zero_influence() -> Dictionary:
	var d := {}
	for f in FACTION_IDS:
		d[f] = 0
	return d

func _add_influence(area_id: String, faction: String, n: int) -> void:
	if not influence.has(area_id):
		influence[area_id] = _zero_influence()
	var d: Dictionary = influence[area_id]
	d[faction] = int(d.get(faction, 0)) + n

# ---------- 只读/写入助手 ----------
func influence_in(area_id: String, faction: String) -> int:
	var d: Dictionary = influence.get(area_id, {})
	return int(d.get(faction, 0))

func set_influence(area_id: String, faction: String, n: int) -> void:
	if not influence.has(area_id):
		influence[area_id] = _zero_influence()
	var d: Dictionary = influence[area_id]
	d[faction] = maxi(0, n)

func area_value(area_id: String) -> int:
	if REGIONS.has(area_id):
		return int(REGIONS[area_id]["value"])
	if DISTRICTS.has(area_id):
		return 1
	return 0

func area_stable(area_id: String) -> int:
	if REGIONS.has(area_id):
		return int(REGIONS[area_id]["stable"])
	if DISTRICTS.has(area_id):
		return int(DISTRICTS[area_id]["stable"])
	return 0

func get_popularity(faction: String) -> int:
	return int(popularity.get(faction, 1))

func set_popularity(faction: String, n: int) -> void:
	popularity[faction] = n

func get_vp(faction: String) -> int:
	return int(vp.get(faction, 0))

func set_vp(faction: String, n: int) -> void:
	vp[faction] = n

func add_terror(delta: int) -> int:
	terror = clampi(terror + delta, 0, 5)
	terror_active = (terror >= 3)
	return terror

func is_high_terror() -> bool:
	return round == 5 or terror >= 3 or terror_active

## 发放派系专属历史里程碑 VP（受每回合 3 VP 上限保护），返回实际增加的 VP
func award_milestone_vp(faction: String, amount: int) -> int:
	if amount <= 0 or not (faction in FACTION_IDS):
		return 0
	if scoring_mode == "v1":
		return 0
	var used: int = int(milestone_vp_turn.get(faction, 0))
	var room: int = maxi(0, MILESTONE_TURN_CAP - used)
	var actual: int = mini(amount, room)
	if actual > 0:
		milestone_vp_turn[faction] = used + actual
		vp[faction] = get_vp(faction) + actual
	return actual

func reset_turn_flags() -> void:
	paris_shield = ""
	federalist_autonomy = false
	for f in FACTION_IDS:
		milestone_vp_turn[f] = 0

# ---------- 序列化 / 快照（严格三处同步） ----------
func snapshot() -> Dictionary:
	return to_dict()

func restore(snap: Dictionary) -> void:
	load_dict(snap)

func to_dict() -> Dictionary:
	var d := {}
	d["meta"] = {"version": version, "rules_ref": rules_ref}
	d["rng_seed"] = rng_seed
	d["round"] = round
	d["phase"] = phase
	d["tracks"] = {
		"interference": interference,
		"enemy_advance": enemy_advance,
		"national_strength_mod": national_strength_mod,
		"terror": terror,
	}
	d["terror_active"] = terror_active
	d["scoring_mode"] = scoring_mode
	d["game_ended"] = game_ended
	d["v3_flags"] = {
		"paris_shield": paris_shield,
		"federalist_autonomy": federalist_autonomy,
		"thermidor_done": thermidor_done,
	}
	var facs := {}
	for f in FACTION_IDS:
		facs[f] = {
			"popularity": int(popularity.get(f, 1)),
			"vp": int(vp.get(f, 0)),
			"milestone_vp_turn": int(milestone_vp_turn.get(f, 0)),
			"home_ready": bool(home_ready.get(f, true)),
			"home_evolved": bool(home_evolved.get(f, false)),
		}
	d["factions"] = facs
	d["influence"] = influence.duplicate(true)
	d["hands"] = hands.duplicate(true)
	d["decks"] = {
		"main_draw": main_draw.duplicate(),
		"main_discard": main_discard.duplicate(),
		"removed_cards": removed_cards.duplicate(),
		"era_draw": era_draw.duplicate(true),
		"era_discard": era_discard.duplicate(true),
		"neutral_draw": neutral_draw.duplicate(),
		"neutral_discard": neutral_discard.duplicate(),
		"decree_draw": decree_draw.duplicate(),
		"decree_discard": decree_discard.duplicate(),
		"active_decrees": active_decrees.duplicate(),
		"plot_pile": plot_pile.duplicate(),
	}
	d["power"] = {"ruling": ruling, "defense_leader": defense_leader}
	d["war"] = war.duplicate(true)
	d["scholars"] = {
		"assigned": scholars_assigned.duplicate(true),
		"list": scholars_list.duplicate(true),
		"display": scholar_display.duplicate(),
		"exile": scholar_exile.duplicate(),
		"research": scholar_research.duplicate(true),
		"completed": scholar_completed.duplicate(true),
		"owner": scholar_owner.duplicate(true),
		"removed": scholar_removed.duplicate(true),
	}
	d["player_assignments"] = player_assignments.duplicate(true)
	d["hebertist_proxy"] = hebertist_proxy
	d["persons"] = person_states.duplicate(true)
	d["modifiers"] = modifiers.duplicate(true)
	return d

static func from_dict(d: Dictionary):
	var script := load("res://core/game_state.gd")
	var s = script.new()
	s.load_dict(d)
	return s

func load_dict(d: Dictionary) -> void:
	var meta: Dictionary = d.get("meta", {})
	version = str(meta.get("version", version))
	rules_ref = str(meta.get("rules_ref", rules_ref))
	rng_seed = int(d.get("rng_seed", rng_seed))
	round = int(d.get("round", round))
	phase = str(d.get("phase", phase))
	var tr: Dictionary = d.get("tracks", {})
	interference = int(tr.get("interference", interference))
	enemy_advance = int(tr.get("enemy_advance", enemy_advance))
	national_strength_mod = int(tr.get("national_strength_mod", national_strength_mod))
	terror = int(tr.get("terror", 0))
	terror_active = bool(d.get("terror_active", terror >= 3))
	scoring_mode = str(d.get("scoring_mode", scoring_mode))
	game_ended = bool(d.get("game_ended", false))
	var vf: Dictionary = d.get("v3_flags", {})
	paris_shield = str(vf.get("paris_shield", ""))
	federalist_autonomy = bool(vf.get("federalist_autonomy", false))
	thermidor_done = bool(vf.get("thermidor_done", false))
	var facs: Dictionary = d.get("factions", {})
	popularity = {}
	vp = {}
	milestone_vp_turn = {}
	home_ready = {}
	home_evolved = {}
	for f in FACTION_IDS:
		var fd: Dictionary = facs.get(f, {})
		popularity[f] = int(fd.get("popularity", 1))
		vp[f] = int(fd.get("vp", 0))
		milestone_vp_turn[f] = int(fd.get("milestone_vp_turn", 0))
		home_ready[f] = bool(fd.get("home_ready", true))
		home_evolved[f] = bool(fd.get("home_evolved", false))
	var inf_parsed: Dictionary = (d.get("influence", {}) as Dictionary).duplicate(true)
	for area_key in inf_parsed.keys():
		var sub: Dictionary = inf_parsed[area_key]
		for fk in sub.keys():
			sub[fk] = int(sub[fk])
	influence = inf_parsed
	hands = (d.get("hands", {}) as Dictionary).duplicate(true)
	var decks: Dictionary = d.get("decks", {})
	main_draw = (decks.get("main_draw", []) as Array).duplicate()
	main_discard = (decks.get("main_discard", []) as Array).duplicate()
	removed_cards = (decks.get("removed_cards", []) as Array).duplicate()
	era_draw = (decks.get("era_draw", {}) as Dictionary).duplicate(true)
	era_discard = (decks.get("era_discard", {}) as Dictionary).duplicate(true)
	for era in ERA_IDS:
		if not era_draw.has(era):
			era_draw[era] = []
		if not era_discard.has(era):
			era_discard[era] = []
	neutral_draw = (decks.get("neutral_draw", []) as Array).duplicate()
	neutral_discard = (decks.get("neutral_discard", []) as Array).duplicate()
	decree_draw = (decks.get("decree_draw", []) as Array).duplicate()
	decree_discard = (decks.get("decree_discard", []) as Array).duplicate()
	active_decrees = (decks.get("active_decrees", []) as Array).duplicate()
	plot_pile = (decks.get("plot_pile", []) as Array).duplicate()
	var pw: Dictionary = d.get("power", {})
	ruling = str(pw.get("ruling", ruling))
	defense_leader = str(pw.get("defense_leader", defense_leader))
	var war_parsed: Dictionary = (d.get("war", war) as Dictionary).duplicate(true)
	if war_parsed.has("current_wave"):
		war_parsed["current_wave"] = int(war_parsed["current_wave"])
	if war_parsed.has("fought"):
		war_parsed["fought"] = int(war_parsed["fought"])
	if war_parsed.has("waves") and war_parsed["waves"] is Array:
		var wl: Array = war_parsed["waves"]
		var wl2: Array = []
		for wv in wl:
			wl2.append(int(wv))
		war_parsed["waves"] = wl2
	war = war_parsed
	var sc: Dictionary = d.get("scholars", {})
	scholars_assigned = (sc.get("assigned", {}) as Dictionary).duplicate(true)
	scholars_list = (sc.get("list", {}) as Dictionary).duplicate(true)
	for f in FACTION_IDS:
		if not scholars_list.has(f):
			var s0 := str(scholars_assigned.get(f, ""))
			scholars_list[f] = [s0] if s0 != "" else []
	scholar_display = (sc.get("display", []) as Array).duplicate()
	scholar_exile = (sc.get("exile", []) as Array).duplicate()
	var res_parsed: Dictionary = (sc.get("research", {}) as Dictionary).duplicate(true)
	for sk in res_parsed.keys():
		if typeof(res_parsed[sk]) == TYPE_BOOL:
			res_parsed[sk] = bool(res_parsed[sk])
		else:
			res_parsed[sk] = int(res_parsed[sk])
	scholar_research = res_parsed
	scholar_completed = (sc.get("completed", {}) as Dictionary).duplicate(true)
	scholar_owner = (sc.get("owner", {}) as Dictionary).duplicate(true)
	scholar_removed = (sc.get("removed", {}) as Dictionary).duplicate(true)
	player_assignments = (d.get("player_assignments", {}) as Dictionary).duplicate(true)
	hebertist_proxy = str(d.get("hebertist_proxy", ""))
	var persons_parsed: Dictionary = (d.get("persons", {}) as Dictionary).duplicate(true)
	for fk in persons_parsed.keys():
		var by_faction: Dictionary = persons_parsed[fk]
		for pid in by_faction.keys():
			var ps: Dictionary = by_faction[pid]
			if not ps.has("debated"):
				ps["debated"] = false
	person_states = persons_parsed
	var mods_in: Array = (d.get("modifiers", []) as Array).duplicate(true)
	for m in mods_in:
		if m is Dictionary and m.has("value"):
			m["value"] = int(m["value"])
	modifiers = mods_in
