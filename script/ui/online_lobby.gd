extends "res://script/ui/ui_animation.gd"

## 模块：局域网联机大厅。
## 负责创建/加入房间、选择双人 / 四人 / 大乱斗模式，并展示同房玩家。
## 模式与容量由 NetGame 统一维护；本脚本只做界面选择和显示。

const Rules = preload("res://script/core/rules.gd")
const Record = preload("res://script/core/record.gd")

var _mode: String = Rules.MODE_PAIR
var _mode_group: ButtonGroup

@onready var _window: Panel = $Window
@onready var _mode_title: RichTextLabel = $Window/ModeTitle
@onready var _camp_button: Button = $Window/Camp
@onready var _players_label: RichTextLabel = $Window/PlayersList
@onready var _status_label: Label = $Window/Status
@onready var _local_ip_label: Label = $Window/LocalIP
@onready var _name_edit: LineEdit = $Window/NameEdit
@onready var _ip_edit: LineEdit = $Window/IPEdit
@onready var _port_edit: LineEdit = $Window/PortEdit
@onready var _host_button: Button = $Window/CreateServer
@onready var _join_button: Button = $Window/JoinServer
@onready var _start_button: Button = $Window/StartGame
@onready var _pair_button: Button = $Window/PairMode
@onready var _four_button: Button = $Window/FourPersonMode
@onready var _brawl_button: Button = $Window/BrawlMode
@onready var net_game: FourColorNetGame = get_node("/root/NetGame") as FourColorNetGame


func _ready() -> void:
	if net_game.is_online:
		net_game.leave()

	# 与开始菜单/设置菜单使用同一套入场动画。
	var viewport_size := get_viewport_rect().size
	initial()
	ready_animation(_window, _window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, _window)

	_mode_group = ButtonGroup.new()
	for button in [_pair_button, _four_button, _brawl_button]:
		button.toggle_mode = true
		button.button_group = _mode_group

	net_game.players_changed.connect(_refresh)
	net_game.connected_ok.connect(_on_connected)
	net_game.connection_failed.connect(_on_connect_failed)
	net_game.server_lost.connect(_on_server_lost)
	_refresh()


# ---------------------------------------------------------------- 操作

func _on_pair_mode() -> void:
	_set_mode("pair")


func _on_four_mode() -> void:
	_set_mode("four")


func _on_brawl_mode() -> void:
	_set_mode("brawl")


func _set_mode(new_mode: String) -> void:
	if net_game.is_online:
		return
	_mode = Rules.normalize_mode(new_mode)
	_sync_mode_buttons()
	_mode_title.text = _mode_text()
	_refresh_camp_ui()


## 每位玩家选择自己的阵营：无 -> 红绿 -> 蓝黄 -> 无。
func _on_camp() -> void:
	if not net_game.is_online or net_game.game_running:
		return
	var next := net_game.local_camp() + 1
	if next > 1:
		next = -1
	net_game.request_camp(next)


func _refresh_camp_ui() -> void:
	var pair := Rules.normalize_mode(_mode) == Rules.MODE_PAIR
	_camp_button.visible = pair and net_game.is_online
	_camp_button.disabled = not net_game.is_online or net_game.game_running
	_camp_button.text = "我的阵营：" + _camp_text(net_game.local_camp())


func _camp_text(camp: int) -> String:
	if camp == 0:
		return "红绿"
	if camp == 1:
		return "蓝黄"
	return "无"


func _camp_name(index: int) -> String:
	if Rules.normalize_mode(_mode) != Rules.MODE_PAIR:
		return ""
	var p := net_game.player_by_index(index)
	return _camp_text(int(p.get("camp", -1)) if not p.is_empty() else -1)


## 三个模式按钮共用同一个 ButtonGroup，刷新按下状态。
func _sync_mode_buttons() -> void:
	_pair_button.button_pressed = _mode == Rules.MODE_PAIR
	_four_button.button_pressed = _mode == Rules.MODE_FOUR
	_brawl_button.button_pressed = _mode == Rules.MODE_BRAWL


func _mode_text() -> String:
	var count := 2 if _mode == Rules.MODE_PAIR else 4
	return "游戏模式：%s（%d 人）" % [Record.mode_text(_mode), count]


func _on_host() -> void:
	if net_game.is_online:
		return
	var port := _read_port()
	if port <= 0:
		_status_label.text = "端口无效，请输入 1024~65535 的整数。"
		return
	var err: int = net_game.host_game(_mode, _name_edit.text, port)
	if err != OK:
		_status_label.text = "创建房间失败（错误码 %d），端口可能被占用。" % err
		return
	_refresh()


func _on_join() -> void:
	if net_game.is_online:
		return
	var port := _read_port()
	if port <= 0:
		_status_label.text = "端口无效，请输入 1024~65535 的整数。"
		return
	var err: int = net_game.join_game(_ip_edit.text, port, _name_edit.text)
	if err != OK:
		_status_label.text = "加入房间失败（错误码 %d）。" % err
		return
	_refresh()
	_status_label.text = "正在连接房主…"


func _on_start() -> void:
	net_game.start_game()


func _on_back() -> void:
	net_game.leave()
	get_tree().change_scene_to_file("res://scene/start_menu.tscn")


func _read_port() -> int:
	var text := _port_edit.text.strip_edges()
	if not text.is_valid_int():
		return 0
	var port := int(text)
	if port < 1024 or port > 65535:
		return 0
	return port


# ---------------------------------------------------------------- 网络回调

func _on_connected() -> void:
	_refresh()
	_status_label.text = "已连接，等待房主开始…"


func _on_connect_failed() -> void:
	_refresh()
	_status_label.text = "连接失败：请检查 IP、端口，以及房主防火墙是否放行。"


func _on_server_lost() -> void:
	_refresh()
	_status_label.text = "房主已断开连接。"


func _refresh() -> void:
	var online: bool = net_game.is_online
	var server: bool = net_game.is_server
	var full: bool = net_game.online_count() >= net_game.capacity()
	if online:
		_mode = Rules.normalize_mode(net_game.mode)
	_mode_title.text = _mode_text()
	_refresh_camp_ui()

	# 未联机时三个模式按钮都可点击，仅用按下状态表示当前选择。
	_pair_button.disabled = online
	_four_button.disabled = online
	_brawl_button.disabled = online
	_sync_mode_buttons()
	_name_edit.editable = not online
	_ip_edit.editable = not online
	_port_edit.editable = not online
	_host_button.disabled = online
	_join_button.disabled = online
	var camps_ok: bool = net_game.camps_ready()
	_start_button.visible = server
	_start_button.disabled = not full or not camps_ok
	if not full:
		_start_button.text = "等待玩家（%d/%d）" % [
			net_game.online_count(), net_game.capacity()]
	elif not camps_ok:
		_start_button.text = "等待分配阵营"
	else:
		_start_button.text = "开始游戏"

	var lines: Array = []
	for p in net_game.players:
		var is_online := bool(p.get("online", false))
		var color := str(p.get("color", "#8b5a2b"))
		var player_name := str(p.get("name", "玩家")).replace("[", "[lb]")
		var camp_label := _camp_name(int(p.get("index", -1)))
		if not camp_label.is_empty():
			player_name += "（%s）" % camp_label
		if int(p.get("index", -1)) == net_game.local_index:
			player_name += "（我）"
		var state := "[color=#2e8b57]● 在线[/color]" if is_online \
			else "[color=#c0392b]● 掉线[/color]"
		lines.append("[color=%s]%s[/color]   %s" % [color, player_name, state])
	_players_label.text = "\n\n".join(PackedStringArray(lines)) if not lines.is_empty() \
		else "等待玩家加入…"

	var ips: Array = []
	for address in IP.get_local_addresses():
		if ":" in address or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		ips.append(address)
	_local_ip_label.text = "本机局域网地址：%s（其他玩家在 IP 栏填这个地址）" % (
		", ".join(PackedStringArray(ips)) if not ips.is_empty() else "未检测到")

	if not online:
		_status_label.text = "输入名字与地址，创建房间或加入房间。"
	elif server:
		if not full:
			_status_label.text = "房间已创建。等待玩家 %d/%d…" % [
				net_game.online_count(), net_game.capacity()]
		elif not camps_ok:
			_status_label.text = "玩家已到齐，请选择阵营：红绿 / 蓝黄各一人。"
		else:
			_status_label.text = "已就绪，可以开始游戏。"
	elif Rules.normalize_mode(_mode) == Rules.MODE_PAIR:
		_status_label.text = "已连接，请选择你的阵营；等待房主开始…"
	else:
		_status_label.text = "已连接，等待房主开始…"
