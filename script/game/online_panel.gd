extends PanelContainer

## 联机对局右侧面板：玩家名单（阵营颜色 + 在线/掉线）、聊天记录与输入框。

var _players_label: RichTextLabel
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _send_button: Button
var _status_label: Label
var _server_lost: bool = false

@onready var net_game: FourColorNetGame = get_node("/root/NetGame") as FourColorNetGame


func setup() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -440.0
	offset_right = -24.0
	offset_top = 24.0
	offset_bottom = -24.0
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.96, 0.94, 0.87, 0.96)
	bg.border_color = Color(0.55, 0.45, 0.30)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(14)
	add_theme_stylebox_override("panel", bg)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)

	var title := Label.new()
	title.text = "联机对局"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	box.add_child(title)

	_players_label = RichTextLabel.new()
	_players_label.bbcode_enabled = true
	_players_label.fit_content = true
	_players_label.custom_minimum_size = Vector2(0, 150)
	_players_label.add_theme_font_size_override("normal_font_size", 19)
	_players_label.add_theme_color_override("default_color", Color(0.22, 0.16, 0.1))
	box.add_child(_players_label)

	var separator := HSeparator.new()
	box.add_child(separator)

	var chat_title := Label.new()
	chat_title.text = "聊天"
	chat_title.add_theme_font_size_override("font_size", 22)
	chat_title.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	box.add_child(chat_title)

	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.scroll_active = true
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.add_theme_font_size_override("normal_font_size", 18)
	_chat_log.add_theme_color_override("default_color", Color(0.22, 0.16, 0.1))
	box.add_child(_chat_log)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 8)
	box.add_child(input_row)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "输入聊天内容…"
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.add_theme_font_size_override("font_size", 18)
	_chat_input.text_submitted.connect(_on_chat_submitted)
	input_row.add_child(_chat_input)

	_send_button = Button.new()
	_send_button.text = "发送"
	_send_button.custom_minimum_size = Vector2(96, 44)
	_send_button.add_theme_font_size_override("font_size", 18)
	_send_button.pressed.connect(_on_send_pressed)
	input_row.add_child(_send_button)

	_status_label = Label.new()
	_status_label.text = "联机中"
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", Color(0.32, 0.27, 0.21))
	box.add_child(_status_label)

	net_game.players_changed.connect(_refresh_players)
	net_game.chat_received.connect(_on_chat_received)
	net_game.server_lost.connect(_on_server_lost)
	_refresh_players()


func _refresh_players() -> void:
	var lines: Array = []
	for p in net_game.players:
		var online := bool(p.get("online", false))
		var color := str(p.get("color", "#8b5a2b"))
		var name_text := _escape(str(p.get("name", "玩家")))
		if int(p.get("index", -1)) == net_game.local_index:
			name_text += "（我）"
		var state_text := "[color=#2e8b57]● 在线[/color]" if online \
			else "[color=#c0392b]● 掉线[/color]"
		lines.append("[color=%s]%s[/color]  %s" % [color, name_text, state_text])
	_players_label.text = "\n".join(PackedStringArray(lines))
	var count: int = net_game.online_count()
	_status_label.text = "在线 %d / %d　模式：%s" % [
		count,
		net_game.capacity(),
		"四人" if net_game.mode == "four" else "双人",
	]


func _on_chat_received(sender: String, color: String, text: String) -> void:
	_chat_log.append_text("[color=%s]%s[/color]：%s\n" % [
		color,
		_escape(sender),
		_escape(text),
	])


func _on_send_pressed() -> void:
	_submit_chat()


func _on_chat_submitted(_text: String) -> void:
	_submit_chat()


func _submit_chat() -> void:
	if _server_lost or not net_game.is_online:
		return
	var text := _chat_input.text
	_chat_input.clear()
	net_game.send_chat(text)


func _on_server_lost() -> void:
	_server_lost = true
	_status_label.text = "房主已断开，对局无法继续"
	_status_label.add_theme_color_override("font_color", Color(0.75, 0.15, 0.12))
	_chat_input.editable = false
	_send_button.disabled = true
	_chat_log.append_text("[color=#c0392b]系统：房主已断开连接。[/color]\n")


func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
