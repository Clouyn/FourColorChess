class_name FourColorNetGame
extends Node

## 模块：局域网联机房间。
## 负责 WebSocket 连接、玩家名单/颜色、聊天，以及房主权威的局面同步。
## 规则判定仍由 GameController 负责；本模块只传状态，不决定胜负。
## 支持双人（2 人）、四人（4 人）和大乱斗（4 人）三种模式。

signal players_changed
signal chat_received(sender: String, color: String, text: String)
signal connected_ok
signal connection_failed
signal server_lost
signal action_requested(action: Dictionary, sender_id: int)
signal state_received(state: Dictionary)

const Rules = preload("res://script/core/rules.gd")

const CAPACITY := {"pair": 2, "four": 4, "brawl": 4}
const FOUR_COLORS := ["#c0392b", "#2e8b57", "#2f5fa8", "#b8860b"]
const COLORS := {
	"pair": ["#c0392b", "#2f5fa8"],
	"four": FOUR_COLORS,
	"brawl": FOUR_COLORS,
}

var peer: WebSocketMultiplayerPeer = null
var is_online: bool = false
var is_server: bool = false
var mode: String = "pair"
var players: Array = []
var local_index: int = -1
var local_name: String = "玩家"
var game_running: bool = false
var last_state: Dictionary = {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _exit_tree() -> void:
	_close_peer()


# ---------------------------------------------------------------- 查询

func capacity() -> int:
	return int(CAPACITY.get(Rules.normalize_mode(mode), CAPACITY["pair"]))


func color_for_index(index: int) -> String:
	var colors: Array = COLORS.get(Rules.normalize_mode(mode), COLORS["pair"])
	if index < 0 or index >= colors.size():
		return "#8b5a2b"
	return str(colors[index])


func player_by_id(id: int) -> Dictionary:
	for p in players:
		if int(p.get("id", -1)) == id:
			return p
	return {}


func player_by_index(index: int) -> Dictionary:
	for p in players:
		if int(p.get("index", -1)) == index:
			return p
	return {}


func player_index_of_peer(id: int) -> int:
	var p := player_by_id(id)
	return int(p.get("index", -1)) if not p.is_empty() else -1


func player_name_for_index(index: int) -> String:
	var p := player_by_index(index)
	return str(p.get("name", "")) if not p.is_empty() else ""


# ---------------------------------------------------------------- 双人阵营

## 某位玩家选择的阵营：0 = 红绿，1 = 蓝黄，-1 = 无。
func camp_of_peer(id: int) -> int:
	var p := player_by_id(id)
	return int(p.get("camp", -1)) if not p.is_empty() else -1


func local_camp() -> int:
	if local_index < 0:
		return -1
	var p := player_by_index(local_index)
	return int(p.get("camp", -1)) if not p.is_empty() else -1


## 规则里的玩家下标：双人按所选阵营，四人/大乱斗按加入顺序。
func local_player_index(game_mode: String) -> int:
	if Rules.normalize_mode(game_mode) == Rules.MODE_PAIR:
		return local_camp()
	return local_index


func player_index_for_peer(id: int, game_mode: String) -> int:
	if Rules.normalize_mode(game_mode) == Rules.MODE_PAIR:
		return camp_of_peer(id)
	return player_index_of_peer(id)


func player_name_for_player(player_index: int, game_mode: String) -> String:
	if Rules.normalize_mode(game_mode) == Rules.MODE_PAIR:
		for p in players:
			if int(p.get("camp", -1)) == player_index:
				return str(p.get("name", ""))
		return ""
	return player_name_for_index(player_index)


## 双人模式必须红绿、蓝黄各一人才能开局；“无”只是等待分配的状态。
func camps_ready() -> bool:
	if Rules.normalize_mode(mode) != Rules.MODE_PAIR:
		return true
	var red_green := 0
	var blue_yellow := 0
	for p in players:
		if not bool(p.get("online", false)):
			continue
		var c := int(p.get("camp", -1))
		if c == 0:
			red_green += 1
		elif c == 1:
			blue_yellow += 1
	return red_green == 1 and blue_yellow == 1


func online_count() -> int:
	var n := 0
	for p in players:
		if bool(p.get("online", false)):
			n += 1
	return n


func _next_free_index() -> int:
	var used := {}
	for p in players:
		used[int(p.get("index", -1))] = true
	for i in range(capacity()):
		if not used.has(i):
			return i
	return -1


# ---------------------------------------------------------------- 房间

func host_game(game_mode: String, player_name: String, port: int) -> int:
	_close_peer()
	mode = Rules.normalize_mode(game_mode)
	local_name = player_name.strip_edges()
	if local_name.is_empty():
		local_name = "房主"
	peer = WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		peer = null
		return err
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_server = true
	local_index = 0
	players = [{
		"id": multiplayer.get_unique_id(),
		"index": 0,
		"name": local_name,
		"camp": -1,
		"color": color_for_index(0),
		"online": true,
	}]
	_refresh_player_colors()
	players_changed.emit()
	return OK


func join_game(ip: String, port: int, player_name: String) -> int:
	_close_peer()
	# 加入前不知道房主模式，先用双人；连接后由 sync_players 覆盖。
	mode = Rules.MODE_PAIR
	local_name = player_name.strip_edges()
	if local_name.is_empty():
		local_name = "玩家"
	var host := ip.strip_edges()
	if host.is_empty():
		host = "127.0.0.1"
	if not host.begins_with("ws://") and not host.begins_with("wss://"):
		host = "ws://" + host
	peer = WebSocketMultiplayerPeer.new()
	var err := peer.create_client("%s:%d" % [host, port])
	if err != OK:
		peer = null
		return err
	multiplayer.multiplayer_peer = peer
	is_online = true
	is_server = false
	players = []
	local_index = -1
	return OK


## 玩家在开局前选择自己的阵营（-1 = 无），由房主统一同步。
func request_camp(value: int) -> void:
	if not is_online or game_running:
		return
	if Rules.normalize_mode(mode) != Rules.MODE_PAIR:
		return
	var next := int(value)
	if next != 0 and next != 1:
		next = -1
	if is_server:
		_assign_camp(multiplayer.get_unique_id(), next)
	else:
		request_camp_rpc.rpc_id(1, next)


@rpc("any_peer")
func request_camp_rpc(value: int) -> void:
	if not is_server or game_running:
		return
	if Rules.normalize_mode(mode) != Rules.MODE_PAIR:
		return
	var next := int(value)
	if next != 0 and next != 1:
		next = -1
	_assign_camp(multiplayer.get_remote_sender_id(), next)


func _assign_camp(id: int, value: int) -> void:
	var p := player_by_id(id)
	if p.is_empty():
		return
	p["camp"] = value
	_refresh_player_colors()
	_sync_players()


func leave() -> void:
	if peer == null and not is_online:
		return
	_close_peer()
	players_changed.emit()


func _close_peer() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	if peer != null:
		peer.close()
		peer = null
	is_online = false
	is_server = false
	players = []
	local_index = -1
	game_running = false
	last_state = {}


# ---------------------------------------------------------------- 连接回调

func _on_peer_connected(id: int) -> void:
	if not is_server:
		return
	if online_count() >= capacity():
		peer.disconnect_peer(id, true)
		return
	var idx := _next_free_index()
	if idx < 0:
		peer.disconnect_peer(id, true)
		return
	players.append({
		"id": id,
		"index": idx,
		"name": "玩家%d" % (idx + 1),
		"camp": -1,
		"color": color_for_index(idx),
		"online": true,
	})
	_sync_players()


func _on_peer_disconnected(id: int) -> void:
	if not is_server:
		return
	var p := player_by_id(id)
	if p.is_empty():
		return
	if game_running:
		p["online"] = false
		_sync_players()
		_broadcast_chat("系统", "#8b5a2b", "%s 已掉线" % str(p["name"]))
	else:
		for i in range(players.size()):
			if int(players[i].get("id", -1)) == id:
				players.remove_at(i)
				break
		_sync_players()


func _on_connected_to_server() -> void:
	connected_ok.emit()
	register_player.rpc_id(1, local_name)


@rpc("any_peer")
func register_player(new_name: String) -> void:
	if not is_server:
		return
	var p := player_by_id(multiplayer.get_remote_sender_id())
	if p.is_empty():
		return
	var nm := new_name.strip_edges()
	if not nm.is_empty():
		p["name"] = nm
	_sync_players()


func _on_connection_failed() -> void:
	_close_peer()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	_close_peer()
	server_lost.emit()


# ---------------------------------------------------------------- 名单同步

@rpc("authority")
func sync_players(new_mode: String, data: Array) -> void:
	mode = Rules.normalize_mode(new_mode)
	players = data
	_refresh_local_index()
	players_changed.emit()


func _refresh_player_colors() -> void:
	var pair := Rules.normalize_mode(mode) == Rules.MODE_PAIR
	for p in players:
		if pair:
			var c := int(p.get("camp", -1))
			if c == 0:
				p["color"] = str(COLORS["pair"][0])
			elif c == 1:
				p["color"] = str(COLORS["pair"][1])
			else:
				p["color"] = "#8b5a2b"
		else:
			p["color"] = color_for_index(int(p.get("index", -1)))


func _sync_players() -> void:
	_refresh_player_colors()
	var data: Array = players.duplicate(true)
	sync_players.rpc(mode, data)
	sync_players(mode, data)


func _refresh_local_index() -> void:
	local_index = -1
	var my_id := multiplayer.get_unique_id()
	for p in players:
		if int(p.get("id", -1)) == my_id:
			local_index = int(p.get("index", -1))
			break


# ---------------------------------------------------------------- 开局 / 局面

func start_game() -> void:
	if not is_server:
		return
	if online_count() < capacity():
		return
	if not camps_ready():
		return
	game_running = true
	_begin_game()
	start_game_rpc.rpc(mode)


@rpc("authority")
func start_game_rpc(new_mode: String) -> void:
	mode = Rules.normalize_mode(new_mode)
	_begin_game()


func _begin_game() -> void:
	game_running = true
	is_online = true
	last_state = {}
	Global.game_mode = mode
	Global.is_ai_open = false
	Global.replay_record = {}
	Global.endgame_start = {}
	Global.tutorial_mode = false
	get_tree().change_scene_to_file("res://scene/board3d.tscn")


## 客户端把本地走子请求发给房主（房主统一校验、执行并广播局面）。
func submit_action(action: Dictionary) -> void:
	if not is_online or is_server:
		return
	request_action.rpc_id(1, action)


@rpc("any_peer")
func request_action(action: Dictionary) -> void:
	if not is_server:
		return
	action_requested.emit(action, multiplayer.get_remote_sender_id())


func broadcast_state(rules, action: Dictionary) -> void:
	if not is_server:
		return
	var state := {
		"board": rules.board.duplicate(),
		"current_player": rules.current_player,
		"move_count": rules.move_count,
		"turns_without_capture": rules.turns_without_capture,
		# 大乱斗按吃子数决胜，客户端必须同步这份计数。
		"captures_by_player": rules.captures_by_player.duplicate(),
		"action": action.duplicate(true) if not action.is_empty() else {},
	}
	apply_state.rpc(state)


@rpc("authority")
func apply_state(state: Dictionary) -> void:
	last_state = state.duplicate(true)
	state_received.emit(state)


# ---------------------------------------------------------------- 聊天

func send_chat(text: String) -> void:
	var t := text.strip_edges()
	if t.is_empty() or not is_online:
		return
	if is_server:
		_broadcast_chat(local_name, color_for_index(local_index), t)
	else:
		request_chat.rpc_id(1, t)


@rpc("any_peer")
func request_chat(text: String) -> void:
	if not is_server:
		return
	var p := player_by_id(multiplayer.get_remote_sender_id())
	if p.is_empty():
		return
	_broadcast_chat(str(p["name"]), str(p["color"]), text)


@rpc("authority")
func receive_chat(sender: String, color: String, text: String) -> void:
	chat_received.emit(sender, color, text)


func _broadcast_chat(sender: String, color: String, text: String) -> void:
	receive_chat.rpc(sender, color, text)
	chat_received.emit(sender, color, text)
