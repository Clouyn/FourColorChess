extends "res://code/ui_animation.gd"

@onready var status: RichTextLabel = $Status
@onready var ai_clever: HSlider = $Single/Ai/AiClever
@onready var ai_about: RichTextLabel = $Single/Ai/AiAbout
@onready var ai_progress: RichTextLabel = $Single/Ai/AiProgress


func create_chess(chess_x: int, chess_y: int) -> void:
	# 获取棋子颜色
	var chess_color: String = Global.chess_board[chess_y][chess_x]
	# 判断是否为合法棋子
	if chess_color != "0" and chess_color != "X":
		# 实例化棋子
		var chess: TextureButton = preload("res://scene/chess.tscn").instantiate()
		# 生成棋子
		$ChessBoard.add_child(chess)
		# 设置棋子的纹理，位置
		chess.texture_normal = load("res://assets/" + chess_color + ".png")
		chess.position = Vector2((chess_x - 1) * 149.5 + 13, (chess_y - 1) * 149.9 + 13)
		# 连接棋子被按下的信号
		chess.button_down.connect(_chess_press.bind(chess_x, chess_y))


func _chess_press(x: int, y: int) -> void:
	if Global.chess_board[y][x] == "T":
		# 记录棋谱
		# Global.record_chess_score(x, y)
		# 如果为可移动的位置棋子
		Global.is_selected = false
		# 恢复棋盘，并将棋子移动到指定的位置
		Global.chess_board = Global.temp_chess_board.duplicate(true)
		falling_chess(Global.chess_x, Global.chess_y, x, y)
		# 下一个回合
		next_turn()
	elif Global.chess_board[y][x] in Global.rotate_list[Global.current_round]:
		# 如果为本回合的棋子
		if Global.is_selected == false:
			# 如果棋盘没有棋子没被选中
			if !Global.is_game_online or Global.chess_board[y][x] in Global.rotate_list[Global.my_current]:
				# 如果当前游戏模式不等于online或者是网络游戏中本方的棋子
				Global.is_selected = true
				# 当棋子被按下时 x为行 y为列
				Global.temp_chess_board = Global.chess_board.duplicate(true)
				for movable in Global.get_movable_location(Global.chess_board, x, y, Global.rotate_list[Global.current_round]):
					Global.chess_board[movable.y][movable.x] = "T"
				# 刷新棋盘
				print_chess()
		elif Global.chess_x == x and Global.chess_y == y:
			# 如果本棋子被选中，那么取消选中
			Global.is_selected = false
			Global.chess_board = Global.temp_chess_board
			# 刷新棋盘
			print_chess()


func print_chess() -> void:
	# 遍历 ChessBoard 的所有子节点并删除
	for child in $ChessBoard.get_children():
		child.queue_free()  # 安全删除节点
	for i in range(1, 8):
		for j in range(1, 8):
			create_chess(i, j)


func print_value() -> void:
	var winner: String = Global.check_end(Global.chess_board, Global.rotate_list)
	if winner != "":
		status.text = winner + "获胜"
	else:
		status.text = "当前回合：\n" + Global.rotate_list[Global.current_round]

func _ready() -> void:
	# 棋盘初始化
	Global.initial()
	
	var viewport_size = get_viewport_rect().size
	initial()
	
	# 判断游戏模式开启对应功能
	if Global.game_mode == "four_person":
		Global.rotate_list = ["R", "G", "B", "Y"]
	elif Global.game_mode == "pair":
		Global.rotate_list = ["RG", "BY"]
	
	if Global.is_game_online:
		$Single.hide()
		$Online.show()
		nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Online)
	else:
		$Single.show()
		$Online.hide()
		nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Single)
		
		if Global.is_ai_open:
			$Single/Ai.show()
		else:
			$Single/Ai.hide()
	
	ready_animation($Back, $Back.position, 0.8, 0.04)
	ready_animation($Status, Vector2(0, viewport_size.y / 2), 0.8, 0.06)
	ready_animation($ChessBoard, Vector2(0, viewport_size.y / 2), 0.8, 0.08)
	print_value()
	print_chess()


@rpc("any_peer")
func my_turn(chess_board) -> void:
	# 下一个回合
	# 回合数加1，如果超出就归零
	Global.current_round += 1
	if Global.current_round >= Global.rotate_list.size():
		Global.current_round = 0
	Global.chess_board = chess_board.duplicate(true)
	print_value()
	print_chess()
	

func next_turn() -> void:
	# 下一个回合
	# 回合数加1，如果超出就归零
	Global.current_round += 1
	if Global.current_round >= Global.rotate_list.size():
		Global.current_round = 0
	print_value()
	
	if Global.is_game_online:
		my_turn.rpc(Global.chess_board)


func falling_chess(old_x: int, old_y: int, new_x: int, new_y: int) -> void:
	# 进行落子操作
	Global.chess_board[new_y][new_x] = Global.chess_board[old_y][old_x]
	Global.chess_board[old_y][old_x] = "0"
	# 刷新棋盘
	print_chess()


func _restore() -> void:
	# 恢复初始状态
	Global.chess_board = Global.initial_board.duplicate(true)
	Global.is_selected = false
	Global.current_round = 0
	print_chess()
	print_value()


func _use_ai() -> void:
	# 使用Ai进行下棋
	ai_progress.text = "Ai正在运行"
	var start_time: int = Time.get_ticks_msec()
	var action: Dictionary = await Ai.get_action(Global.chess_board)
	var end_time: int = Time.get_ticks_msec()
	ai_progress.text = "Ai未在运行\n本次耗时：" + str((end_time - start_time) / 1000.0) + "s"
	falling_chess(action.old_x, action.old_y, action.new_x, action.new_y)
	next_turn()
	print("Ai:", action, "\nTime:", (end_time - start_time) / 1000.0, "s")


func _ai_clever_value_changed(value: float) -> void:
	Ai.max_depth = int(ai_clever.value)
	ai_about.text = "Ai 智商：" + str(Ai.max_depth)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")
