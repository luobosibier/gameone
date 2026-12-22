extends CanvasLayer
signal home_requested
var in_game := false
var online := false
var _home := Button.new()
var _back := Button.new()
var _confirm_home := false
## 设置独立于对局和交接浮层，暂停期间仍可试听及切换曲目。
const SONGS := [
	["马赛曲     La Marseillaise", preload("res://assets/music/marseillaise.ogg"), -6.4, "美国海军军乐团  ·  公有领域"],
	["出征歌     Le Chant du départ", preload("res://assets/music/depart.ogg"), 0.0, "Archduke of Columbia  ·  CC BY 4.0"],
	["一切都会好     Ah ! ça ira", preload("res://assets/music/ca_ira.ogg"), -5.4, "Actormusicus  ·  CC BY-SA 4.0"]
]
const FILE := "user://preferences.cfg"
var _config := ConfigFile.new()
var _audio := AudioStreamPlayer.new()
var _track := OptionButton.new()
var _credit := Label.new()
var _volume := HSlider.new()
var bell_volume := HSlider.new()
var _music := CheckButton.new()
var _fullscreen := CheckButton.new()
var _previous_mode := Window.MODE_WINDOWED
var _saved_pause := false
var _headless := false

func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_headless = DisplayServer.get_name() == "headless"
	if FileAccess.file_exists(FILE):
		_config.load(FILE)
	var shade := ColorRect.new()
	shade.color = Color("#070f19c9")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 496
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#162530")
	style.set_border_width_all(1)
	style.border_color = Color("#c8a56b")
	style.set_content_margin_all(30)
	style.shadow_size = 16
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var title := Label.new()
	title.text = "游戏设置"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#e8c184"))
	v.add_child(title)
	v.add_child(HSeparator.new())
	_fullscreen.text = "全屏模式　 F11"
	_fullscreen.disabled = Engine.is_embedded_in_editor()
	_fullscreen.toggled.connect(_set_fullscreen)
	v.add_child(_fullscreen)
	_music.text = "背景音乐"
	_music.button_pressed = bool(_config.get_value("music", "enabled", true))
	_music.toggled.connect(_enable_music)
	v.add_child(_music)
	var row := HBoxContainer.new()
	v.add_child(row)
	for song in SONGS:
		_track.add_item(song[0])
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track.item_selected.connect(_play)
	row.add_child(_track)
	var next := Button.new()
	next.text = " 下一首 "
	next.pressed.connect(_next)
	row.add_child(next)
	_credit.add_theme_font_size_override("font_size", 13)
	_credit.modulate = Color("#b9c4c9")
	v.add_child(_credit)
	var volume_row := HBoxContainer.new()
	v.add_child(volume_row)
	var volume_title := Label.new()
	volume_title.text = "音乐音量　"
	volume_row.add_child(volume_title)
	_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume.value = clampf(float(_config.get_value("music", "volume", 28)), 0, 100)
	_volume.value_changed.connect(_set_volume)
	volume_row.add_child(_volume)
	var bells := HBoxContainer.new()
	v.add_child(bells)
	var bell_title := Label.new()
	bell_title.text = "事件钟声　"
	bells.add_child(bell_title)
	bell_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bell_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bell_volume.value = clampf(float(_config.get_value("effects", "bell", 35)), 0, 100)
	bell_volume.value_changed.connect(func(value): _config.set_value("effects", "bell", value))
	bells.add_child(bell_volume)
	v.add_child(HSeparator.new())
	_back.custom_minimum_size.y = 44
	_back.pressed.connect(toggle)
	v.add_child(_back)
	_home.custom_minimum_size.y = 42
	_home.pressed.connect(_request_home)
	v.add_child(_home)
	add_child(_audio)
	_audio.finished.connect(_next)
	if not _headless:
		if bool(_config.get_value("video", "fullscreen", false)):
			_set_fullscreen(true)
		_play(clampi(int(_config.get_value("music", "track", 0)), 0, SONGS.size() - 1))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				toggle()
			KEY_F11:
				_set_fullscreen(not _is_fullscreen())
			_:
				return
		get_viewport().set_input_as_handled()

func _request_home() -> void:
	if not _confirm_home:
		_confirm_home = true
		_home.text = "确认离开房间，交由 AI 接管" if online else "确认结束本局并返回首页"
		return
	toggle()
	home_requested.emit()

func toggle() -> void:
	if visible:
		hide()
		get_tree().paused = _saved_pause
		_config.save(FILE)
	else:
		_confirm_home = false
		_home.visible = in_game
		_home.text = "返回首页"
		_back.text = "返回游戏　 Esc" if in_game else "关闭设置　 Esc"
		_saved_pause = get_tree().paused
		get_tree().paused = true
		_fullscreen.set_pressed_no_signal(_is_fullscreen())
		show()

func _is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

func _set_fullscreen(on: bool) -> void:
	# 嵌入时由编辑器控制窗口，保留独立启动时的偏好。
	if Engine.is_embedded_in_editor():
		return
	if on and not _is_fullscreen():
		_previous_mode = get_window().mode
	get_window().mode = Window.MODE_FULLSCREEN if on else _previous_mode
	_fullscreen.set_pressed_no_signal(_is_fullscreen())
	_config.set_value("video", "fullscreen", _is_fullscreen())
	_config.save(FILE)

func _enable_music(on: bool) -> void:
	_audio.stream_paused = not on
	_config.set_value("music", "enabled", on)

func _set_volume(value: float) -> void:
	_audio.volume_db = linear_to_db(maxf(value / 100, 0.00001)) + SONGS[_track.selected][2]
	_config.set_value("music", "volume", value)

func _next() -> void:
	_play((_track.selected + 1) % SONGS.size())

func _play(index: int) -> void:
	_track.select(index)
	_config.set_value("music", "track", index)
	_credit.text = SONGS[index][3]
	_audio.stream = SONGS[index][1]
	_set_volume(_volume.value)
	_audio.play()
	_audio.stream_paused = not _music.button_pressed
