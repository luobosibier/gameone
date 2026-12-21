extends RefCounted
## 阶段 11：学者卡静态数据。

const SCHOLARS := {
	"lavoisier": {
		"name": "拉瓦锡",
		"field": "化学",
		"track": 3,
		"vp": 2,
		"pop": 2,
		"buff": {"kind": "national_strength_mod", "value": 1},
	},
	"lagrange": {
		"name": "拉格朗日",
		"field": "数学",
		"track": 3,
		"vp": 2,
		"pop": 1,
		"buff": {"kind": "debate_reroll", "value": 1},
	},
	"laplace": {
		"name": "拉普拉斯",
		"field": "概率",
		"track": 3,
		"vp": 2,
		"pop": 1,
		"buff": {"kind": "nonwar_reroll", "value": 1},
	},
	"monge": {
		"name": "蒙日",
		"field": "几何",
		"track": 3,
		"vp": 2,
		"pop": 1,
		"buff": {"kind": "support_cap", "value": 1},
	},
	"carnot": {
		"name": "卡诺",
		"field": "军事工程",
		"track": 4,
		"vp": 3,
		"pop": 2,
		"buff": {"kind": "war_battle_if_leader", "value": 1},
	},
	"delambre": {
		"name": "德朗布尔与梅尚",
		"field": "天文",
		"track": 4,
		"vp": 3,
		"pop": 2,
		"buff": {"kind": "national_strength_mod", "value": 1},
	},
	"lamarck": {
		"name": "拉马克",
		"field": "博物学",
		"track": 3,
		"vp": 2,
		"pop": 1,
		"buff": {"kind": "popularity_cap", "value": 1},
	},
	"chappe": {
		"name": "沙普",
		"field": "工程",
		"track": 3,
		"vp": 2,
		"pop": 1,
		"buff": {"kind": "free_support", "value": 1},
	},
}

static func scholar_ids() -> Array:
	return SCHOLARS.keys()

static func info(scholar_id: String) -> Dictionary:
	return SCHOLARS.get(scholar_id, {})

static func track_length(scholar_id: String) -> int:
	var i := info(scholar_id)
	return int(i.get("track", 3))

static func name_of(scholar_id: String) -> String:
	var i := info(scholar_id)
	return str(i.get("name", scholar_id))
