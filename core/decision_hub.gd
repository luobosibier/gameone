extends RefCounted
## 决策请求接口（阶段 10 接入 UI）。
## 所有需要玩家做选择的地方都经由此接口：若 UI 挂接了回调则弹出选择；
## 否则使用默认选择，保证 headless / 自动对局不卡死。

signal request_pending(request_id: int, request: Dictionary)
signal request_resolved(request_id: int, choice: Variant)

var _next_id: int = 1
var _pending: Dictionary = {}
var _default_resolver: Callable = Callable()

## 供 UI / AI 设置默认解析器。resolver(owner, prompt, options) -> int/Variant
func set_default_resolver(resolver: Callable) -> void:
	_default_resolver = resolver

func clear_default_resolver() -> void:
	_default_resolver = Callable()

## 同步入口：返回 {owner, prompt, options, choice, resolved}。
## 若有默认解析器则立即解析；否则记录 pending 并返回首个默认选项。
func request(owner_id: String, prompt: String, options: Array) -> Dictionary:
	var req := {
		"id": _next_id,
		"owner": owner_id,
		"prompt": prompt,
		"options": options,
	}
	_next_id += 1
	var choice: Variant = null
	var resolved := false
	if not _default_resolver.is_null() and options.size() > 0:
		choice = _default_resolver.call(owner_id, prompt, options)
		resolved = true
	elif options.size() > 0:
		choice = options[0]
		resolved = false
	else:
		resolved = true
	req["choice"] = choice
	req["resolved"] = resolved
	if not resolved:
		_pending[req["id"]] = req
		request_pending.emit(req["id"], req)
	return req

## UI 选择后调用此函数完成请求。
func resolve(request_id: int, choice: Variant) -> void:
	if _pending.has(request_id):
		var req: Dictionary = _pending[request_id]
		req["choice"] = choice
		req["resolved"] = true
		_pending.erase(request_id)
		request_resolved.emit(request_id, choice)

func get_pending() -> Dictionary:
	return _pending.duplicate(true)

func clear_pending() -> void:
	_pending.clear()
