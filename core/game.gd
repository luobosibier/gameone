extends Node
## 全局单例 Game（autoload）。
## 阶段 3：持有 RNG / 日志 / 决策接口 / 默认 GameState。后续阶段在此挂回合状态机。

const VERSION := "3.0.0"

const SeededRngScript := preload("res://core/seeded_rng.gd")
const GameLogScript := preload("res://core/game_log.gd")
const DecisionHubScript := preload("res://core/decision_hub.gd")
const GameStateScript := preload("res://core/game_state.gd")
const DeckManager := preload("res://core/cards/deck_manager.gd")
const Academy := preload("res://core/academy/academy.gd")
const Variants := preload("res://core/variants.gd")

# 字段在声明时初始化 + _init 预置，保证测试与场景在任何时刻都可安全取用。
var rng = SeededRngScript.new()
var log = GameLogScript.new()
var decisions = DecisionHubScript.new()
var state = null

func _init() -> void:
	rng.setup(20260905)
	state = GameStateScript.create_default()
	log.add("[Game] ready, version=" + VERSION + ", seed=20260905, state=default")

func _ready() -> void:
	print(log.last())

func reset_game(seed_value: int = 20260905, player_count: int = 5) -> void:
	rng.setup(seed_value)
	log.clear()
	decisions.clear_pending()
	state = GameStateScript.create_default()
	log.add("[Game] ready, version=" + VERSION + ", seed=" + str(seed_value) + ", state=default")
	Variants.setup(state, player_count)
	Academy.setup(state, rng)
	DeckManager.initialize_decks(state, rng)

