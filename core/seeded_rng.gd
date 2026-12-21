extends RefCounted
## 可复现随机源（阶段 0 地基）。
## 规则书里所有骰子/检定（d6、2d6、暴动、宣传、研究、遇难表）都必须走这里，测试才能固定结果。

var _rng := RandomNumberGenerator.new()

func setup(seed_value: int) -> void:
	_rng.seed = seed_value

func roll_d6() -> int:
	return _rng.randi_range(1, 6)

func roll_2d6() -> int:
	return roll_d6() + roll_d6()

func roll_die(sides: int) -> int:
	return _rng.randi_range(1, sides)

func chance(percent: float) -> bool:
	return _rng.randf() * 100.0 < percent

func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)
