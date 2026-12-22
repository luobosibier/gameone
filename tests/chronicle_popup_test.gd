extends SceneTree
## godot --headless --path . --script res://tests/chronicle_popup_test.gd
const ChroniclePopup := preload("res://scenes/chronicle_popup.gd")
const Cards := preload("res://core/cards/card_data.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var popup := ChroniclePopup.new()
	root.add_child(popup)
	var cards := Cards.all_cards()
	var effect := "法国国力永久 +1\n雅各宾派　VP +3、民心 +2"
	var entry := {"id":"", "actor":"jacobin", "round":1, "kind":"历史事件", "title":"", "effect":effect}
	for id in ChroniclePopup.Texts.STORIES:
		entry.id = id
		entry.title = cards.get(id,{}).get("name",id).replace("【本命·进化】","").replace("【本命】","")
		popup.present(entry,0,0)
		await process_frame
		var page := popup._page.get_global_rect()
		var button := popup._accept.get_global_rect()
		check(page.encloses(button) and button.position.x > page.get_center().x - 80, "按钮越界 " + id)
		check(page.encloses(popup._title.get_global_rect()), "标题越界 " + id)
		check(popup._body.get_global_rect().end.y < page.end.y - 221, "正文与插图重叠 " + id)
		check(popup._actions.get_child_count() == 1, "出现多余选项 " + id)
	for content in [effect, "立宪派　民心 -1、VP +2\n".repeat(15).strip_edges(), "干涉 -1"]:
		entry.effect = content
		popup.present(entry,1,0)
		await process_frame
		check(not popup._tip.visible, "翻页后残留结算")
		popup._accept.mouse_entered.emit()
		await process_frame
		await process_frame
		var tip := popup._tip.get_global_rect()
		var button := popup._accept.get_global_rect()
		check(popup._tip.visible and popup._body.visible and popup._title.visible, "悬停时缺少正文或提示")
		check(popup._effect.get_parsed_text() == content, "提示内容有误")
		check(root.get_visible_rect().encloses(tip) and not tip.intersects(button), "提示越界或遮住按钮")
		if content == effect:
			check(tip.position.x > button.get_center().x and tip.position.y > button.end.y, "提示应在按钮右下方")
		popup._accept.mouse_exited.emit()
		check(not popup._tip.visible and popup._hint.visible, "离开按钮后未收起提示")
	popup._accept.pressed.emit()
	check(not popup.visible, "确认后未关闭")
	popup.queue_free()
	await process_frame
	print("chronicle popup ", ChroniclePopup.Texts.STORIES.size(), " stories, failures = ", failures)
	quit(1 if failures else 0)
