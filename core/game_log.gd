extends RefCounted
## 简易游戏日志（阶段 0 地基）。
## 每步记录 (回合/阶段/动作/骰值/结果)，既是调试工具，也是"规则是否按书走"的审计。

var entries: Array[String] = []

func add(text: String) -> void:
	entries.append(text)

func clear() -> void:
	entries.clear()

func size() -> int:
	return entries.size()

func last() -> String:
	if entries.is_empty():
		return ""
	return entries[entries.size() - 1]

func to_text() -> String:
	return "\n".join(entries)
