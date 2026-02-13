extends Control

@onready var scroll: ScrollContainer = $ChatPanel/ScrollContainer
@onready var chat_text: RichTextLabel = $ChatPanel/ScrollContainer/ChatText

# 最大玩家限制
var max_players: int = 2
# peer通信
var peer: WebSocketMultiplayerPeer = WebSocketMultiplayerPeer.new()
# 连接玩家列表
var connected_players: Array = []


@rpc("any_peer")
func add_text(new_text: String, color) -> void:
	# 聊天框加入文本
	chat_text.text += "[color=%s]%s[/color]\n" % [color, escape_bbcode(new_text)]


func escape_bbcode(bbcode_text: String) -> String:
	# 字符串去除BBCode
	return bbcode_text.replace("[", "[lb]")


func send_msg(send_text: String) -> void:
	# 发送消息
	add_text("我：" + send_text, "spring_green")
	if Global.is_server:
		add_text.rpc("%s：%s" % [Global.my_name, send_text], "dark_blue")
	else:
		add_text.rpc("%s：%s" % [Global.my_name, send_text], "royal_blue")
	

func _on_send_msg() -> void:
	var text: String = str($ChatPanel/HBoxContainer/MsgText.text)
	send_msg(text)


func _on_msg_submitted(_new_text: String) -> void:
	_on_send_msg()


func _ready() -> void:
	# 如果模式为online那就初始化
	if Global.is_game_online:
		if Global.is_server:
			create_server()
		else:
			join_server()
		
		if Global.game_mode == "pair":
			max_players = 2
		elif Global.game_mode == "four_person":
			max_players = 4
		
		# 如果名字为空并且为服务端那么自动设置名字
		if Global.my_name == "" and Global.is_server:
			Global.my_name = "Server"


func create_server() -> void:
	# 先执行清理
	cleanup_server()
	# 延迟确保端口释放
	await get_tree().process_frame
	
	# 启动服务器并监听端口
	var error: int = peer.create_server(Global.port, Global.ip_address)
	if error != OK:
		add_text("创建服务器失败，错误码" + str(error), "tomato")
		return
	
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	Global.is_server = true
	add_text("服务器已启动！", "tomato")


func join_server() -> void:
	# 加入服务器并监听端口
	var error: int = peer.create_client("ws://" + str(Global.ip_address) + ":" + str(Global.port))
	if error != OK:
		add_text("加入服务器失败，错误码" + str(error), "tomato")
		return
	
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	add_text("正在连接服务器...", "tomato")


func _on_peer_connected(id: int) -> void:
	# 玩家连接回调
	if connected_players.size() >= max_players - 1:  # 扣除服务端自身
		# 立即断开超额玩家
		multiplayer.multiplayer_peer.disconnect_peer(id, true)
		add_text("拒绝连接：房间已满（玩家ID：" + str(id) + "）", "tomato")
		return
	
	connected_players.append(id)
	add_text("玩家连接:" + str(id), "tomato")
	confirm_chess_color.rpc(Global.my_current)


func _on_connected_to_server() -> void:
	# 连接成功回调
	add_text("连接成功！", "tomato")
	send_msg("玩家 %s 加入游戏" % [Global.my_name])
	# 如果名字为空那么设置名字为编号
	if Global.my_name == "":
		Global.my_name = str(multiplayer.get_unique_id())


func cleanup_server() -> void:
	if peer.get_connection_status() != WebSocketMultiplayerPeer.CONNECTION_DISCONNECTED:
		peer.close()  # 显式关闭连接
		await peer.connection_closed  # 等待完全关闭
	
	multiplayer.multiplayer_peer = null
	peer = WebSocketMultiplayerPeer.new()  # 创建新实例
	connected_players.clear()


@rpc("any_peer")
func confirm_chess_color(chess_current) -> void:
	Global.my_current = int(!bool(chess_current))
