extends PanelContainer

## 模块：联机对局右侧面板。
## 显示玩家名单、连接状态、聊天记录与输入框；不参与规则或网络连接管理。
## 所有 UI 节点都在 board3d.tscn 的 UI/OnlinePanel 下。

const Record = preload("res://script/core/record.gd")

var _server_lost: bool = false

@onready var _players_label: RichTextLabel = $Content/Players
@onready var _chat_log: RichTextLabel = $Content/ChatLog
@onready var _chat_input: LineEdit = $Content/InputRow/ChatInput
@onready var _send_button: Button = $Content/InputRow/Send
@onready var _status_label: Label = $Content/Status
@onready var net_game: FourColorNetGame = get_node("/root/NetGame") as FourColorNetGame


func _ready() -> void:
	_chat_input.text_submitted.connect(_on_chat_submitted)
	_send_button.pressed.connect(_on_send_pressed)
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
		Record.mode_text(net_game.mode),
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
